import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:album_cap_doi/core/auth/session_identity.dart';
import 'package:album_cap_doi/core/logging/privacy_safe_logger.dart';
import 'package:album_cap_doi/core/permissions/ble_permission_service.dart';
import 'package:album_cap_doi/features/album/data/repositories_impl/sample_album_repository.dart';
import 'package:album_cap_doi/features/book_mode/data/book_transport.dart';
import 'package:album_cap_doi/features/book_mode/data/local_book_session_repository.dart';
import 'package:album_cap_doi/features/book_mode/domain/entities/book_session.dart';
import 'package:album_cap_doi/features/book_mode/domain/entities/book_state.dart';
import 'package:album_cap_doi/features/book_mode/domain/usecases/build_book_manifest.dart';
import 'package:album_cap_doi/features/book_mode/presentation/controllers/book_mode_controller.dart';
import 'package:album_cap_doi/features/book_mode/protocol/book_protocol_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearby_book/nearby_book.dart';

/// In-memory paired transport verifying two full [BookModeController] instances
/// end-to-end (distinct from physical BLE radio testing on 2 Android phones).
class _LoopbackEndpoint implements BookTransport {
  _LoopbackEndpoint({this.dropPacketType});

  _LoopbackEndpoint? peer;
  BookPacketType? dropPacketType;
  final List<String> sentWireStrings = <String>[];
  final StreamController<BookTransportEvent> _controller =
      StreamController<BookTransportEvent>.broadcast();
  bool _connected = false;
  bool _disposed = false;
  int startCalls = 0;

  @override
  Stream<BookTransportEvent> get events => _controller.stream;

  void emitConnected() {
    if (_disposed) return;
    _connected = true;
    _controller.add(
      const TransportConnectionEvent(connected: true, reason: 'loopback_connected'),
    );
  }

  void emitDisconnected() {
    if (_disposed) return;
    _connected = false;
    _controller.add(
      const TransportConnectionEvent(connected: false, reason: 'loopback_drop'),
    );
  }

  @override
  Future<bool> start({required NearbyBookRole role}) async {
    startCalls++;
    return true;
  }

  @override
  Future<bool> connectToPeer(String peerHandle) async => true;

  @override
  Future<bool> sendPacket(BookProtocolPacket packet) async {
    if (!_connected || _disposed) return false;
    final encoded = packet.encode();
    sentWireStrings.add(utf8.decode(encoded));
    if (dropPacketType != null && packet.type == dropPacketType) {
      return true; // Simulates silent packet loss in transit
    }
    final target = peer;
    if (target == null || !target._connected || target._disposed) return false;
    final roundTrip = BookProtocolPacket.decode(encoded);
    if (roundTrip == null) return false;
    scheduleMicrotask(() {
      if (!target._disposed && target._connected) {
        target._controller.add(TransportPacketEvent(roundTrip));
      }
    });
    return true;
  }

  @override
  Future<void> requestRssi() async {}

  @override
  Future<void> stop() async {
    _connected = false;
  }

  @override
  void dispose() {
    _disposed = true;
    _controller.close();
  }
}

class _ReadyPlatformStub implements NearbyBookPlatform {
  _ReadyPlatformStub({
    this.motionAvailable = true,
    this.permissionCompleter,
  });

  final bool motionAvailable;
  final Completer<BleCapabilityStatus>? permissionCompleter;
  final StreamController<MotionSampleEvent> motionController =
      StreamController<MotionSampleEvent>.broadcast();
  int stopAllCalls = 0;

  static const BleCapabilityStatus _grantedStatus = BleCapabilityStatus(
    bluetoothSupported: true,
    bluetoothEnabled: true,
    bleSupported: true,
    canScan: true,
    canAdvertise: true,
    androidSdkInt: 34,
    permissionGranted: true,
    missingPermissions: [],
  );

  @override
  Stream<NearbyBleEvent> get bleEvents => const Stream<NearbyBleEvent>.empty();

  @override
  Stream<MotionSampleEvent> get motionEvents => motionController.stream;

  @override
  Future<BleCapabilityStatus> checkCapabilities() async {
    if (permissionCompleter != null) {
      return const BleCapabilityStatus(
        bluetoothSupported: true,
        bluetoothEnabled: true,
        bleSupported: true,
        canScan: true,
        canAdvertise: true,
        androidSdkInt: 34,
        permissionGranted: false,
        missingPermissions: ['android.permission.BLUETOOTH_SCAN'],
      );
    }
    return _grantedStatus;
  }

  @override
  Future<BleCapabilityStatus> requestBlePermissions() {
    final comp = permissionCompleter;
    if (comp != null) return comp.future;
    return Future<BleCapabilityStatus>.value(_grantedStatus);
  }

  @override
  Future<bool> connectToPeer({
    required String peerHandle,
    required String serviceUuid,
    required String charUuid,
  }) async =>
      true;

  @override
  Future<bool> requestRssi() async => true;

  @override
  Future<bool> sendPacket(Uint8List payload) async => true;

  @override
  Future<bool> startAdvertising({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      true;

  @override
  Future<bool> startMotionSensors({int samplingPeriodUs = 20000}) async =>
      motionAvailable;

  @override
  Future<bool> startScanning({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      true;

  @override
  Future<void> stopAll() async {
    stopAllCalls++;
  }

  @override
  Future<void> stopBle() async {}

  @override
  Future<void> stopMotionSensors() async {}
}

void main() {
  test(
      'Two-device loopback: opaque sessionId (no pairCode on wire), mutual auth, flip, reconnect re-auth & resync',
      () async {
    const repo = SampleAlbumRepository();
    final album = await repo.loadPrimaryAlbum();
    final manifest = const BuildBookManifestUseCase().buildWindow(
      album: album,
      desiredCount: 30,
    );

    final platform = _ReadyPlatformStub();
    final perm = BlePermissionService(platform);
    final logger = PrivacySafeLogger();

    final linkA = _LoopbackEndpoint();
    final linkB = _LoopbackEndpoint();
    linkA.peer = linkB;
    linkB.peer = linkA;

    const secretCode = 'XZ94KM';

    final phoneA = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_a',
        deviceId: 'device_a',
        displayLabel: 'An',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left,
      bleRole: NearbyBookRole.peripheral,
      pairCode: secretCode,
      customTransport: linkA,
    );

    final phoneB = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_b',
        deviceId: 'device_b',
        displayLabel: 'Minh',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.right,
      bleRole: NearbyBookRole.central,
      pairCode: secretCode,
      customTransport: linkB,
    );

    await phoneA.startWithExplicitConsent();
    await phoneB.startWithExplicitConsent();
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(phoneA.snapshot.stage, BookModeStage.calibrating);
    expect(phoneB.snapshot.stage, BookModeStage.calibrating);
    expect(phoneA.snapshot.isLeader != phoneB.snapshot.isLeader, isTrue);

    // P0-02: Verify raw pairCode NEVER appears in sessionId or any encoded GATT wire packet!
    expect(phoneA.snapshot.sessionId.contains(secretCode), isFalse);
    expect(phoneB.snapshot.sessionId.contains(secretCode), isFalse);
    expect(phoneA.snapshot.sessionId, phoneB.snapshot.sessionId);
    for (final raw in [...linkA.sentWireStrings, ...linkB.sentWireStrings]) {
      expect(raw.toUpperCase().contains(secretCode), isFalse);
    }

    // Emit a real motion sample before calibrating (P1-07)
    platform.motionController.add(
      const MotionSampleEvent(
        timestampMs: 1000,
        qx: 0,
        qy: 0,
        qz: 0,
        qw: 1,
        gx: 0,
        gy: 0,
        gz: 0,
        ax: 0,
        ay: 0,
        az: 0,
        hasRotationVector: true,
        hasGyroscope: true,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    await phoneA.calibrateNow();
    await phoneB.calibrateNow();
    expect(phoneA.snapshot.stage, BookModeStage.ready);
    expect(phoneB.snapshot.stage, BookModeStage.ready);
    expect(phoneA.snapshot.isCalibrated, isTrue);
    expect(phoneB.snapshot.isCalibrated, isTrue);

    // Flip triggered on Leader (phoneA)
    await phoneA.triggerManualFlip(PageTurnDirection.next);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(phoneA.snapshot.committedSpreadIndex, 1);
    expect(phoneB.snapshot.committedSpreadIndex, 1);
    expect(phoneA.snapshot.committedSeq, 1);
    expect(phoneB.snapshot.committedSeq, 1);

    await Future<void>.delayed(const Duration(milliseconds: 350));

    // Flip triggered from Follower (phoneB) -> both commit spread 2
    await phoneB.triggerManualFlip(PageTurnDirection.next);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(phoneA.snapshot.committedSpreadIndex, 2);
    expect(phoneB.snapshot.committedSpreadIndex, 2);
    expect(phoneA.snapshot.committedSeq, 2);
    expect(phoneB.snapshot.committedSeq, 2);

    // Disconnect -> both pause cleanly on spread 2
    linkA.emitDisconnected();
    linkB.emitDisconnected();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(phoneA.snapshot.stage, BookModeStage.paused);
    expect(phoneB.snapshot.stage, BookModeStage.paused);

    // Reconnect -> fresh nonce re-authentication + resync restores READY on spread 2
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(phoneA.snapshot.stage, BookModeStage.ready);
    expect(phoneB.snapshot.stage, BookModeStage.ready);
    expect(phoneA.snapshot.committedSpreadIndex, 2);
    expect(phoneB.snapshot.committedSpreadIndex, 2);

    await phoneA.exitSession();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(phoneA.snapshot.stage, BookModeStage.exited);
    expect(phoneB.snapshot.stage, BookModeStage.exited);

    phoneA.dispose();
    phoneB.dispose();
    await platform.motionController.close();
  });

  test('P0-04: rejects mismatched manifest counts (30 vs 5) and same count different order',
      () async {
    const repo = SampleAlbumRepository();
    final album = await repo.loadPrimaryAlbum();
    final m30 = const BuildBookManifestUseCase()
        .buildWindow(album: album, desiredCount: 30);
    final m5 = const BuildBookManifestUseCase()
        .buildWindow(album: album, desiredCount: 5);
    final m5Reversed = BookSessionManifest(
      albumId: m5.albumId,
      albumVersion: m5.albumVersion,
      photos: m5.photos.reversed.toList(growable: false),
      wasTruncatedFromSource: false,
      sourceTotalCount: 5,
    );

    expect(m30.manifestHash, isNot(m5.manifestHash));
    expect(m5.manifestHash, isNot(m5Reversed.manifestHash));

    final platform = _ReadyPlatformStub();
    final perm = BlePermissionService(platform);
    final logger = PrivacySafeLogger();

    final linkA = _LoopbackEndpoint();
    final linkB = _LoopbackEndpoint();
    linkA.peer = linkB;
    linkB.peer = linkA;

    final phoneA = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_a',
        deviceId: 'device_a',
        displayLabel: 'An',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: m30,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left,
      bleRole: NearbyBookRole.peripheral,
      pairCode: 'TEST44',
      customTransport: linkA,
    );
    final phoneB = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_b',
        deviceId: 'device_b',
        displayLabel: 'Minh',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: m5,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.right,
      bleRole: NearbyBookRole.central,
      pairCode: 'TEST44',
      customTransport: linkB,
    );

    await phoneA.startWithExplicitConsent();
    await phoneB.startWithExplicitConsent();
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(phoneA.snapshot.stage, BookModeStage.exited);
    expect(phoneB.snapshot.stage, BookModeStage.exited);
    expect(phoneA.snapshot.errorMessage, contains('danh sách ảnh'));

    phoneA.dispose();
    phoneB.dispose();
    await platform.motionController.close();
  });

  test('P0-04: rejects two devices choosing the same page side (left vs left)',
      () async {
    const repo = SampleAlbumRepository();
    final album = await repo.loadPrimaryAlbum();
    final manifest = const BuildBookManifestUseCase()
        .buildWindow(album: album, desiredCount: 5);

    final platform = _ReadyPlatformStub();
    final perm = BlePermissionService(platform);
    final logger = PrivacySafeLogger();

    final linkA = _LoopbackEndpoint();
    final linkB = _LoopbackEndpoint();
    linkA.peer = linkB;
    linkB.peer = linkA;

    final phoneA = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_a',
        deviceId: 'device_a',
        displayLabel: 'An',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left,
      bleRole: NearbyBookRole.peripheral,
      pairCode: 'SIDE22',
      customTransport: linkA,
    );
    final phoneB = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_b',
        deviceId: 'device_b',
        displayLabel: 'Minh',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left, // Same side!
      bleRole: NearbyBookRole.central,
      pairCode: 'SIDE22',
      customTransport: linkB,
    );

    await phoneA.startWithExplicitConsent();
    await phoneB.startWithExplicitConsent();
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(phoneA.snapshot.stage, BookModeStage.exited);
    expect(phoneB.snapshot.stage, BookModeStage.exited);
    expect(phoneA.snapshot.errorMessage, contains('cùng một phía trang'));

    phoneA.dispose();
    phoneB.dispose();
    await platform.motionController.close();
  });

  test('P0-03: rejects peer substitution on reconnect (intruder device C)',
      () async {
    const repo = SampleAlbumRepository();
    final album = await repo.loadPrimaryAlbum();
    final manifest = const BuildBookManifestUseCase()
        .buildWindow(album: album, desiredCount: 5);

    final platform = _ReadyPlatformStub();
    final perm = BlePermissionService(platform);
    final logger = PrivacySafeLogger();

    final linkA = _LoopbackEndpoint();
    final linkB = _LoopbackEndpoint();
    final linkC = _LoopbackEndpoint();
    linkA.peer = linkB;
    linkB.peer = linkA;

    final phoneA = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_a',
        deviceId: 'device_a',
        displayLabel: 'An',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left,
      bleRole: NearbyBookRole.peripheral,
      pairCode: 'SUB777',
      customTransport: linkA,
    );
    final phoneB = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_b',
        deviceId: 'device_b',
        displayLabel: 'Minh',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.right,
      bleRole: NearbyBookRole.central,
      pairCode: 'SUB777',
      customTransport: linkB,
    );

    await phoneA.startWithExplicitConsent();
    await phoneB.startWithExplicitConsent();
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(phoneA.snapshot.stage, BookModeStage.calibrating);

    // Drop connection, swap linkA's peer to intruder device C
    linkA.emitDisconnected();
    linkB.emitDisconnected();
    await Future<void>.delayed(const Duration(milliseconds: 30));

    linkA.peer = linkC;
    linkC.peer = linkA;

    final phoneC = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_c',
        deviceId: 'device_c',
        displayLabel: 'Intruder',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.right,
      bleRole: NearbyBookRole.central,
      pairCode: 'SUB777',
      customTransport: linkC,
    );

    await phoneC.startWithExplicitConsent();
    linkA.emitConnected();
    linkC.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    // Phone A MUST reject substituted peer C and exit cleanly!
    expect(phoneA.snapshot.stage, BookModeStage.exited);
    expect(phoneA.snapshot.errorMessage, contains('không khớp'));

    phoneA.dispose();
    phoneB.dispose();
    phoneC.dispose();
    await platform.motionController.close();
  });

  test('P0-05: exiting while permission prompt is pending never spawns a ghost session',
      () async {
    const repo = SampleAlbumRepository();
    final album = await repo.loadPrimaryAlbum();
    final manifest = const BuildBookManifestUseCase()
        .buildWindow(album: album, desiredCount: 5);

    final permCompleter = Completer<BleCapabilityStatus>();
    final platform = _ReadyPlatformStub(permissionCompleter: permCompleter);
    final transport = _LoopbackEndpoint();

    final controller = BookModeController(
      platform: platform,
      permissionService: BlePermissionService(platform),
      sessionRepository: LocalBookSessionRepository(),
      logger: PrivacySafeLogger(),
      identity: PocDeviceIdentity(
        userId: 'user_a',
        deviceId: 'device_a',
        displayLabel: 'An',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left,
      bleRole: NearbyBookRole.peripheral,
      pairCode: 'RACE11',
      customTransport: transport,
    );

    final startFuture = controller.startWithExplicitConsent();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.isAwaitingPermissionDialog, isTrue);

    // Transient inactive while OS permission dialog is open must NOT exit!
    await controller.handleAppPausedOrLocked(isTransientInactive: true);
    expect(controller.snapshot.stage, isNot(BookModeStage.exited));

    // User explicitly exits before OS permission resolves
    await controller.exitSession();
    expect(controller.snapshot.stage, BookModeStage.exited);

    // Late permission grant resolves AFTER exit -> must NOT start transport!
    permCompleter.complete(
      const BleCapabilityStatus(
        bluetoothSupported: true,
        bluetoothEnabled: true,
        bleSupported: true,
        canScan: true,
        canAdvertise: true,
        androidSdkInt: 34,
        permissionGranted: true,
        missingPermissions: [],
      ),
    );
    await startFuture;

    expect(controller.snapshot.stage, BookModeStage.exited);
    expect(transport.startCalls, 0);

    controller.dispose();
    await platform.motionController.close();
  });

  test('P1-06 & P1-07: missing sensor falls back honestly to manual; lost ACK triggers timeout pause',
      () async {
    const repo = SampleAlbumRepository();
    final album = await repo.loadPrimaryAlbum();
    final manifest = const BuildBookManifestUseCase()
        .buildWindow(album: album, desiredCount: 5);

    final platform = _ReadyPlatformStub(motionAvailable: false);
    final perm = BlePermissionService(platform);
    final logger = PrivacySafeLogger();

    final linkA = _LoopbackEndpoint();
    final linkB = _LoopbackEndpoint(dropPacketType: BookPacketType.readyAck);
    linkA.peer = linkB;
    linkB.peer = linkA;

    final phoneA = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_a',
        deviceId: 'device_a',
        displayLabel: 'An',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.left,
      bleRole: NearbyBookRole.peripheral,
      pairCode: 'ACK123',
      customTransport: linkA,
      prepareAckTimeout: const Duration(milliseconds: 120),
    );
    final phoneB = BookModeController(
      platform: platform,
      permissionService: perm,
      sessionRepository: LocalBookSessionRepository(),
      logger: logger,
      identity: PocDeviceIdentity(
        userId: 'user_b',
        deviceId: 'device_b',
        displayLabel: 'Minh',
        coupleId: album.coupleId,
        membershipVersion: album.membershipVersion,
      ),
      manifest: manifest,
      mode: BookSessionMode.realBle,
      initialSide: BookPageSide.right,
      bleRole: NearbyBookRole.central,
      pairCode: 'ACK123',
      customTransport: linkB,
    );

    await phoneA.startWithExplicitConsent();
    await phoneB.startWithExplicitConsent();
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 60));

    // P1-07: calibrating when hardware sensor unavailable keeps isCalibrated=false & sensorAvailable=false
    await phoneA.calibrateNow();
    await phoneB.calibrateNow();
    expect(phoneA.snapshot.stage, BookModeStage.ready);
    expect(phoneA.snapshot.sensorAvailable, isFalse);
    expect(phoneA.snapshot.isCalibrated, isFalse);
    expect(phoneA.snapshot.canFlipByGesture, isFalse);
    expect(phoneA.snapshot.canFlipManually, isTrue);

    // P1-06: Leader flips, follower's READY_ACK is dropped -> active ACK timer pauses Leader!
    await phoneA.triggerManualFlip(PageTurnDirection.next);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(phoneA.snapshot.stage, BookModeStage.paused);
    expect(phoneA.snapshot.committedSpreadIndex, 0);

    phoneA.dispose();
    phoneB.dispose();
    await platform.motionController.close();
  });
}
