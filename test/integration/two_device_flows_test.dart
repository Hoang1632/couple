import 'dart:async';
import 'dart:typed_data';

import 'package:album_cap_doi/core/auth/session_identity.dart';
import 'package:album_cap_doi/core/logging/privacy_safe_logger.dart';
import 'package:album_cap_doi/core/permissions/ble_permission_service.dart';
import 'package:album_cap_doi/features/album/data/repositories_impl/sample_album_repository.dart';
import 'package:album_cap_doi/features/book_mode/data/book_transport.dart';
import 'package:album_cap_doi/features/book_mode/data/local_book_session_repository.dart';
import 'package:album_cap_doi/features/book_mode/domain/entities/book_state.dart';
import 'package:album_cap_doi/features/book_mode/domain/usecases/build_book_manifest.dart';
import 'package:album_cap_doi/features/book_mode/presentation/controllers/book_mode_controller.dart';
import 'package:album_cap_doi/features/book_mode/protocol/book_protocol_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearby_book/nearby_book.dart';

/// In-memory paired transport verifying two full [BookModeController] instances
/// end-to-end (distinct from physical BLE radio testing on 2 Android phones).
class _LoopbackEndpoint implements BookTransport {
  _LoopbackEndpoint();

  _LoopbackEndpoint? peer;
  final StreamController<BookTransportEvent> _controller =
      StreamController<BookTransportEvent>.broadcast();
  bool _connected = false;
  bool _disposed = false;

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
  Future<bool> start({required NearbyBookRole role}) async => true;

  @override
  Future<bool> connectToPeer(String peerHandle) async => true;

  @override
  Future<bool> sendPacket(BookProtocolPacket packet) async {
    if (!_connected || _disposed) return false;
    final target = peer;
    if (target == null || !target._connected || target._disposed) return false;
    // Wire-serialize and decode to verify full framing fidelity
    final roundTrip = BookProtocolPacket.decode(packet.encode());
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
  @override
  Stream<NearbyBleEvent> get bleEvents => const Stream<NearbyBleEvent>.empty();

  @override
  Stream<MotionSampleEvent> get motionEvents =>
      const Stream<MotionSampleEvent>.empty();

  @override
  Future<BleCapabilityStatus> checkCapabilities() async =>
      const BleCapabilityStatus(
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
  Future<BleCapabilityStatus> requestBlePermissions() => checkCapabilities();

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
  Future<bool> startMotionSensors({int samplingPeriodUs = 20000}) async => true;

  @override
  Future<bool> startScanning({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      true;

  @override
  Future<void> stopAll() async {}

  @override
  Future<void> stopBle() async {}

  @override
  Future<void> stopMotionSensors() async {}
}

void main() {
  test('Two-device loopback flow: mutual auth, leader/follower flip, disconnect & resync',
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
      pairCode: 'SYNC99',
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
      pairCode: 'SYNC99',
      customTransport: linkB,
    );

    await phoneA.startWithExplicitConsent();
    await phoneB.startWithExplicitConsent();
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(phoneA.snapshot.stage, BookModeStage.calibrating);
    expect(phoneB.snapshot.stage, BookModeStage.calibrating);
    expect(phoneA.snapshot.isLeader != phoneB.snapshot.isLeader, isTrue);

    await phoneA.calibrateNow();
    await phoneB.calibrateNow();
    expect(phoneA.snapshot.stage, BookModeStage.ready);
    expect(phoneB.snapshot.stage, BookModeStage.ready);

    // Flip triggered on Leader (phoneA)
    await phoneA.triggerManualFlip(PageTurnDirection.next);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(phoneA.snapshot.committedSpreadIndex, 1);
    expect(phoneB.snapshot.committedSpreadIndex, 1);
    expect(phoneA.snapshot.committedSeq, 1);
    expect(phoneB.snapshot.committedSeq, 1);

    // Wait past visual commit transition back to READY
    await Future<void>.delayed(const Duration(milliseconds: 320));

    // Flip triggered from Follower (phoneB) forwards intent to Leader -> both commit spread 2
    await phoneB.triggerManualFlip(PageTurnDirection.next);
    await Future<void>.delayed(const Duration(milliseconds: 60));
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
    expect(phoneA.snapshot.committedSpreadIndex, 2);
    expect(phoneB.snapshot.committedSpreadIndex, 2);

    // Reconnect -> resync restores READY on spread 2
    linkA.emitConnected();
    linkB.emitConnected();
    await Future<void>.delayed(const Duration(milliseconds: 60));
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
  });
}
