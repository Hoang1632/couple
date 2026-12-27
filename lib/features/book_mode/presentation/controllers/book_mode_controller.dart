import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nearby_book/nearby_book.dart';

import '../../../../core/auth/session_identity.dart';
import '../../../../core/logging/privacy_safe_logger.dart';
import '../../../../core/permissions/ble_permission_service.dart';
import '../../data/ble_book_transport.dart';
import '../../data/book_transport.dart';
import '../../domain/entities/book_session.dart';
import '../../domain/entities/book_state.dart';
import '../../domain/repositories/book_session_repository.dart';
import '../../gesture/book_gesture_detector.dart';
import '../../protocol/book_consent_validator.dart';
import '../../protocol/book_protocol_messages.dart';
import '../../protocol/book_sync_protocol.dart';
import '../../simulation/simulated_book_transport.dart';

/// Orchestrates Book Mode lifecycle with all P0 & P1 hardening:
/// - P0-02: Random opaque `sessionId` independent of `pairCode`; `pairCode` never sent on wire.
/// - P0-03: Reconnect resets auth, mints fresh nonce, enforces same peer identity, and
///   rejects mismatched/unauthenticated RESYNC cleanly without falsely entering READY.
/// - P0-04: Mutual `manifestHash` + opposite `pageSide` verification during handshake.
/// - P0-05: `_sessionGeneration` + `_exited` guards after every `await`, distinguishing
///   transient OS permission dialogs from true background/exit.
/// - P1-06: Scheduled visual commit using `commitStartAtMs`, checked `sendPacket` result,
///   and active ACK timeout timer.
/// - P1-07: Real BLE never fabricates synthetic sensor samples; falls back honestly to
///   manual arrows when sensor is absent, and coalesces simultaneous dual-phone gesture intents.
class BookModeController extends ChangeNotifier {
  BookModeController({
    required this.platform,
    required this.permissionService,
    required this.sessionRepository,
    required this.logger,
    required this.identity,
    required this.manifest,
    required this.mode,
    required this.initialSide,
    required this.bleRole,
    required this.pairCode,
    BookConsentValidator? consentValidator,
    BookGestureDetector? gestureDetector,
    this.customTransport,
    this.prepareAckTimeout = const Duration(milliseconds: 2500),
    this.gestureCoalesceWindowMs = 600,
  })  : _consentValidator = consentValidator ?? BookConsentValidator(),
        _gestureDetector = gestureDetector ?? BookGestureDetector(),
        _side = initialSide,
        _sessionId = BookConsentValidator.generateRandomSessionId() {
    _snapshot = BookSessionSnapshot(
      mode: mode,
      stage: BookModeStage.idle,
      side: _side,
      sessionId: _sessionId,
      manifest: manifest,
      committedSpreadIndex: 0,
      committedSeq: 0,
      isLeader: mode == BookSessionMode.singleDeviceSimulation ||
          bleRole == NearbyBookRole.central,
      isCalibrated: false,
      peerConnected: false,
      lastRssiDbm: null,
      clockOffsetMs: 0,
      statusMessage: 'Sẵn sàng mở album.',
    );
  }

  final NearbyBookPlatform platform;
  final BlePermissionService permissionService;
  final BookSessionRepository sessionRepository;
  final PrivacySafeLogger logger;
  final PocDeviceIdentity identity;
  final BookSessionManifest manifest;
  final BookSessionMode mode;
  final BookPageSide initialSide;
  final NearbyBookRole bleRole;
  final String pairCode;

  final BookConsentValidator _consentValidator;
  final BookGestureDetector _gestureDetector;
  final BookTransport? customTransport;
  final Duration prepareAckTimeout;
  final int gestureCoalesceWindowMs;

  String _sessionId;
  BookPageSide _side;
  late BookSessionSnapshot _snapshot;

  BookConsentTicket? _localConsent;
  BookTransport? _transport;
  BookSyncProtocol? _protocol;
  StreamSubscription<BookTransportEvent>? _transportSub;
  StreamSubscription<MotionSampleEvent>? _motionSub;
  Timer? _rssiTimer;
  Timer? _commitVisualTimer;
  Timer? _commitScheduleTimer;
  Timer? _prepareAckTimer;

  MotionSampleEvent? _latestMotionSample;
  String? _boundPeerUserId;
  String? _boundPeerDeviceId;
  bool _hasCompletedInitialAuth = false;
  bool _sessionIdAgreed = false;
  bool _helloSent = false;
  bool _peerAuthenticated = false;
  bool _awaitingResyncAfterReconnect = false;
  bool _connectingPeer = false;
  bool _sensorAvailable = true;
  bool _awaitingPermissionDialog = false;
  bool _exited = false;
  bool _disposed = false;
  int _sessionGeneration = 0;
  int _lastGestureFlipAtMs = 0;

  BookSessionSnapshot get snapshot => _snapshot;
  double get currentFoldAngleDeg => _gestureDetector.filteredFoldAngleDeg;
  bool get isSimulated => mode == BookSessionMode.singleDeviceSimulation;
  bool get isAwaitingPermissionDialog => _awaitingPermissionDialog;

  /// Starts the session ONLY after the user actively pressed "Mở album cùng nhau".
  Future<void> startWithExplicitConsent() async {
    if (_disposed || _exited) return;
    final gen = ++_sessionGeneration;

    _localConsent = await sessionRepository.createLocalConsent(
      sessionId: _sessionId,
      coupleId: identity.coupleId,
      albumId: manifest.albumId,
      albumVersion: manifest.albumVersion,
      membershipVersion: identity.membershipVersion,
      userId: identity.userId,
      deviceId: identity.deviceId,
      pairCode: pairCode,
    );
    if (_isStale(gen)) return;

    _updateSnapshot(
      stage: BookModeStage.bothConsent,
      statusMessage: 'Đang chuẩn bị mở cuốn album…',
      errorMessage: null,
    );

    if (mode == BookSessionMode.realBle) {
      _awaitingPermissionDialog = true;
      late final BlePermissionCheckResult perm;
      try {
        perm = await permissionService.requestForBookMode();
      } finally {
        _awaitingPermissionDialog = false;
      }
      if (_isStale(gen)) {
        await _teardownHardware();
        return;
      }
      if (!perm.canProceed) {
        logger.info('book', 'BLE permission or hardware blocked');
        _exited = true;
        _updateSnapshot(
          stage: BookModeStage.exited,
          peerConnected: false,
          statusMessage: 'Chưa thể mở kết nối giữa hai máy.',
          errorMessage: perm.guidanceMessage,
        );
        return;
      }
      if (bleRole == NearbyBookRole.peripheral && !perm.status.canAdvertise) {
        _exited = true;
        _updateSnapshot(
          stage: BookModeStage.exited,
          peerConnected: false,
          statusMessage: 'Máy này chưa hỗ trợ tạo kết nối.',
          errorMessage:
              'Hãy chọn “Tham gia” trên máy này và “Tạo kết nối” trên máy còn lại.',
        );
        return;
      }
    }

    _transport = customTransport ??
        (mode == BookSessionMode.singleDeviceSimulation
            ? SimulatedBookTransport(
                sessionId: _sessionId,
                coupleId: identity.coupleId,
                albumId: manifest.albumId,
                albumVersion: manifest.albumVersion,
                membershipVersion: identity.membershipVersion,
                manifestHash: manifest.manifestHash,
                photoCount: manifest.totalPhotos,
                localSide: _side,
                pairCode: pairCode,
                totalSpreads: manifest.totalSpreads,
              )
            : BleBookTransport(platform));

    _transportSub = _transport!.events.listen(_handleTransportEvent);

    _updateSnapshot(
      stage: BookModeStage.discovering,
      statusMessage: mode == BookSessionMode.singleDeviceSimulation
          ? 'Đang mở chế độ thử trên một máy…'
          : bleRole == NearbyBookRole.peripheral
              ? 'Đang chờ người ấy kết nối…'
              : 'Đang tìm điện thoại ở gần… Hai bạn cùng bấm mở nhé.',
    );

    final started = await _transport!.start(role: bleRole);
    if (_isStale(gen)) {
      await _teardownHardware();
      return;
    }
    if (!started) {
      _exited = true;
      await _teardownHardware();
      _updateSnapshot(
        stage: BookModeStage.exited,
        statusMessage: 'Chưa kết nối được.',
        errorMessage:
            'Chưa kết nối được. Hãy kiểm tra Bluetooth và thử lại, hoặc chọn thử trên một máy.',
      );
    }
  }

  void selectSide(BookPageSide newSide) {
    if (_disposed || _exited) return;
    _side = newSide;
    _updateSnapshot(side: newSide);
  }

  /// Calibrates the device's neutral flat orientation for relative fold detection.
  /// In real BLE mode, never fabricates a synthetic sensor sample if hardware sensors
  /// are absent or have not emitted a real reading yet (P1-07).
  Future<void> calibrateNow() async {
    if (_disposed || _exited) return;
    if (_snapshot.stage != BookModeStage.calibrating &&
        _snapshot.stage != BookModeStage.ready) {
      return;
    }

    if (mode == BookSessionMode.realBle) {
      await _startMotionListenerIfNeeded();
      if (_disposed || _exited) return;

      final realSample = _latestMotionSample;
      if (!_sensorAvailable || realSample == null) {
        _gestureDetector.reset();
        _updateSnapshot(
          stage: BookModeStage.ready,
          isCalibrated: false,
          sensorAvailable: false,
          statusMessage:
              'Máy chưa có cảm biến góc nghiêng phù hợp. Bạn có thể dùng nút Trang trước / Trang sau để lật cùng nhau.',
        );
        return;
      }
      _gestureDetector.calibrate(realSample);
      _updateSnapshot(
        stage: BookModeStage.ready,
        isCalibrated: true,
        sensorAvailable: true,
        statusMessage:
            'Hai máy đã sẵn sàng. Gập hai màn hình vào nhau rồi mở ra để lật trang, hoặc dùng mũi tên.',
      );
      return;
    }

    // Simulation mode explicitly uses a simulated neutral baseline.
    final simSample = _latestMotionSample ??
        BookGestureDetector.sampleAtFoldAngle(
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          angleDeg: 0.0,
          gyroYRadPerSec: 0.0,
        );
    _gestureDetector.calibrate(simSample);
    _updateSnapshot(
      stage: BookModeStage.ready,
      isCalibrated: true,
      sensorAvailable: true,
      statusMessage: 'Sẵn sàng xem. Bạn có thể thử nút úp–mở hoặc mũi tên.',
    );
  }

  /// Manual fallback page turn (always available while connected in Book Mode).
  Future<void> triggerManualFlip(PageTurnDirection direction) async {
    if (_disposed || _exited || !_snapshot.canFlipManually) return;
    await _initiateFlip(direction, source: 'manual');
  }

  /// Simulates a full relative fold-close -> hold -> open gesture through the real
  /// [BookGestureDetector] state machine (Simulation mode only).
  Future<void> simulateFoldAndOpenGesture(PageTurnDirection direction) async {
    if (_disposed || _exited || !isSimulated || !_snapshot.canFlipByGesture) {
      return;
    }
    final t0 = DateTime.now().millisecondsSinceEpoch;
    final steps = <MotionSampleEvent>[
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0, angleDeg: 10),
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0 + 40, angleDeg: 58),
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0 + 120, angleDeg: 74),
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0 + 260, angleDeg: 78),
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0 + 340, angleDeg: 40),
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0 + 420, angleDeg: 14),
      BookGestureDetector.sampleAtFoldAngle(timestampMs: t0 + 480, angleDeg: 4),
    ];

    for (final sample in steps) {
      final eval = _gestureDetector.processSample(
        sample: sample,
        isSessionReady: _snapshot.stage == BookModeStage.ready ||
            _snapshot.stage == BookModeStage.closed,
        currentRssiDbm: _snapshot.lastRssiDbm,
        enforceRssiProximity: false,
      );
      if (eval.phase == GesturePhase.closed &&
          _snapshot.stage != BookModeStage.closed) {
        _updateSnapshot(
          stage: BookModeStage.closed,
          statusMessage: 'Mở hai máy ra để lật trang…',
        );
      }
      if (eval.didTriggerFlip) {
        await _initiateFlip(direction, source: 'simulated_gesture');
        return;
      }
    }
  }

  /// Simulation controls to verify disconnect -> PAUSED -> reconnect re-auth + resync.
  void simulateConnectionDrop() {
    final t = _transport;
    if (t is SimulatedBookTransport) {
      t.simulateDisconnect();
    }
  }

  void simulateConnectionRestore() {
    final t = _transport;
    if (t is SimulatedBookTransport) {
      t.simulateReconnect();
    }
  }

  /// Explicit user-triggered reconnect attempt from PAUSED state (requires fresh auth).
  Future<void> retryBleReconnect() async {
    if (_disposed || _exited || mode != BookSessionMode.realBle) return;
    if (_snapshot.stage != BookModeStage.paused) return;
    final transport = _transport;
    if (transport == null) return;
    _connectingPeer = false;
    _peerAuthenticated = false;
    _helloSent = false;
    _awaitingResyncAfterReconnect = true;
    _updateSnapshot(
      stage: BookModeStage.reconnecting,
      statusMessage: 'Đang kết nối lại với máy của người ấy…',
      errorMessage: null,
    );
    await transport.start(role: bleRole);
  }

  /// Handles Android lifecycle transitions while distinguishing OS permission prompts
  /// from genuine background/lock events (P0-05).
  Future<void> handleAppPausedOrLocked({bool isTransientInactive = false}) async {
    if (_disposed || _exited || _snapshot.stage == BookModeStage.exited) return;
    if (isTransientInactive && _awaitingPermissionDialog) {
      logger.info('book', 'Ignoring transient inactive state during OS permission prompt');
      return;
    }
    logger.info('book', 'App paused/locked -> stopping Book session safely');
    await exitSession(
      reasonMessage: 'Cuốn album đã tạm đóng khi bạn rời màn hình.',
    );
  }

  /// Cancels or exits Book Mode cleanly, invalidating any in-flight async calls.
  Future<void> exitSession({String? reasonMessage}) async {
    if (_disposed) return;
    _exited = true;
    _sessionGeneration++;
    final transport = _transport;
    if (transport != null && _snapshot.peerConnected) {
      try {
        await transport.sendPacket(
          BookProtocolPacket(
            type: BookPacketType.exitSession,
            sessionId: _sessionId,
            body: const <String, Object?>{'reason': 'user_exit'},
          ),
        );
      } catch (_) {}
    }

    await sessionRepository.revokeConsent(_sessionId);
    await _teardownHardware();
    _helloSent = false;
    _peerAuthenticated = false;
    _awaitingResyncAfterReconnect = false;
    _gestureDetector.reset();
    _protocol?.onDisconnected();

    _updateSnapshot(
      stage: BookModeStage.exited,
      peerConnected: false,
      isCalibrated: false,
      pendingSeq: null,
      pendingSpreadIndex: null,
      statusMessage: reasonMessage ?? 'Đã đóng cuốn album.',
    );
  }

  Future<void> _initiateFlip(
    PageTurnDirection direction, {
    required String source,
  }) async {
    final protocol = _protocol;
    final transport = _transport;
    if (protocol == null ||
        transport == null ||
        !_snapshot.peerConnected ||
        !_peerAuthenticated) {
      return;
    }

    // Coalesce simultaneous dual-phone gesture intents within a short window (P1-07).
    final isGestureSource = source == 'motion_gesture' ||
        source == 'peer_intent_gesture';
    if (isGestureSource) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - _lastGestureFlipAtMs < gestureCoalesceWindowMs) {
        logger.info('sync', 'Coalesced duplicate dual-phone gesture intent');
        return;
      }
      _lastGestureFlipAtMs = nowMs;
    }

    if (protocol.isLeader) {
      final step = protocol.proposeFlip(direction);
      if (step.rejectedReason != null) {
        _updateSnapshot(
          stage: _snapshot.stage == BookModeStage.closed
              ? BookModeStage.ready
              : _snapshot.stage,
          statusMessage: 'Đã đến đầu hoặc cuối cuốn album.',
        );
        return;
      }
      final pendingSeq = protocol.pending?.seq;
      _updateSnapshot(
        stage: BookModeStage.openFlipping,
        pendingSeq: pendingSeq,
        pendingSpreadIndex: protocol.pending?.spreadIndex,
        statusMessage: 'Đang lật trang cùng nhau…',
      );
      for (final pkt in step.outboundPackets) {
        final ok = await transport.sendPacket(pkt);
        if (!ok) {
          _handleFlipDeliveryFailure();
          return;
        }
      }
      _startPrepareAckTimeout(pendingSeq);
      logger.info('sync', 'Leader sent PREPARE ($source)');
    } else {
      final sent = await transport.sendPacket(
        BookProtocolPacket(
          type: BookPacketType.flipIntent,
          sessionId: _sessionId,
          body: <String, Object?>{
            'dir': direction.name,
            'src': source == 'motion_gesture' ? 'gesture' : 'manual',
          },
        ),
      );
      if (!sent) {
        _handleFlipDeliveryFailure();
        return;
      }
      _updateSnapshot(
        statusMessage: 'Đang lật trang cùng nhau…',
      );
    }
  }

  void _startPrepareAckTimeout(int? pendingSeq) {
    _prepareAckTimer?.cancel();
    if (pendingSeq == null) return;
    _prepareAckTimer = Timer(prepareAckTimeout, () {
      if (_disposed || _exited) return;
      final protocol = _protocol;
      if (protocol != null && protocol.pending?.seq == pendingSeq) {
        logger.info('sync', 'PREPARE ACK timed out; returning to safe ready/paused');
        protocol.onDisconnected();
        _updateSnapshot(
          stage: BookModeStage.paused,
          peerConnected: false,
          pendingSeq: null,
          pendingSpreadIndex: null,
          statusMessage: 'Tạm dừng · Chưa nhận phản hồi từ máy kia. Hãy kết nối lại.',
        );
      }
    });
  }

  void _handleFlipDeliveryFailure() {
    _prepareAckTimer?.cancel();
    _protocol?.onDisconnected();
    _updateSnapshot(
      stage: BookModeStage.paused,
      peerConnected: false,
      pendingSeq: null,
      pendingSpreadIndex: null,
      statusMessage: 'Tạm dừng · Mất kết nối khi lật trang. Trang hiện tại vẫn được giữ nguyên.',
    );
  }

  Future<void> _handleTransportEvent(BookTransportEvent event) async {
    if (_disposed || _exited) return;
    switch (event) {
      case TransportStateEvent(:final status, :final message):
        logger.info('ble', 'state=$status');
        if (status == 'gatt_ready' &&
            bleRole == NearbyBookRole.peripheral &&
            !_peerAuthenticated) {
          await _sendHelloPacket();
        } else if (message.isNotEmpty &&
            _snapshot.stage == BookModeStage.discovering) {
          _updateSnapshot(statusMessage: 'Đang tìm điện thoại ở gần…');
        }

      case TransportPeerFoundEvent(:final peerHandle, :final rssi):
        _updateSnapshot(lastRssiDbm: rssi);
        if (!_connectingPeer &&
            (_snapshot.stage == BookModeStage.discovering ||
                _snapshot.stage == BookModeStage.reconnecting) &&
            bleRole == NearbyBookRole.central) {
          _connectingPeer = true;
          _updateSnapshot(
            stage: _snapshot.stage == BookModeStage.reconnecting
                ? BookModeStage.reconnecting
                : BookModeStage.mutualAuth,
            statusMessage: 'Đã tìm thấy điện thoại ở gần. Đang kết nối…',
          );
          await _transport?.connectToPeer(peerHandle);
        }

      case TransportConnectionEvent(:final connected, :final reason):
        _connectingPeer = false;
        if (connected) {
          // Always require fresh challenge-response authentication on every connection,
          // including reconnects (P0-03).
          final isReconnect = _hasCompletedInitialAuth &&
              (_snapshot.stage == BookModeStage.paused ||
                  _snapshot.stage == BookModeStage.reconnecting);
          _peerAuthenticated = false;
          _helloSent = false;
          _awaitingResyncAfterReconnect = isReconnect;
          _rotateLocalChallengeNonce();

          _updateSnapshot(
            stage: isReconnect
                ? BookModeStage.reconnecting
                : BookModeStage.mutualAuth,
            peerConnected: false,
            statusMessage: isReconnect
                ? 'Đang xác nhận lại hai máy trước khi đồng bộ…'
                : 'Đang kiểm tra mã ghép của hai máy…',
          );
          await _sendHelloPacket();
          _startRssiPolling();
        } else {
          if (reason == 'app_backgrounded' || reason == 'app_stopped') {
            await handleAppPausedOrLocked();
            return;
          }
          _prepareAckTimer?.cancel();
          _peerAuthenticated = false;
          _helloSent = false;
          if (_hasCompletedInitialAuth && _snapshot.stage != BookModeStage.exited) {
            _protocol?.onDisconnected();
            _updateSnapshot(
              stage: BookModeStage.paused,
              peerConnected: false,
              pendingSeq: null,
              pendingSpreadIndex: null,
              statusMessage:
                  'Giữ nguyên trang hiện tại. Hãy kết nối lại để tiếp tục xem cùng nhau.',
            );
          } else if (_snapshot.stage != BookModeStage.exited) {
            _updateSnapshot(
              stage: BookModeStage.discovering,
              peerConnected: false,
              statusMessage: 'Kết nối bị gián đoạn. Đang chờ máy còn lại…',
            );
          }
        }

      case TransportPacketEvent(:final packet):
        await _handleProtocolPacket(packet);

      case TransportRssiEvent(:final rssi):
        _updateSnapshot(lastRssiDbm: rssi);

      case TransportErrorEvent(:final code):
        logger.info('ble', 'error=$code');
        _updateSnapshot(
          errorMessage: 'Chưa kết nối được. Hãy kiểm tra Bluetooth và thử lại.',
          statusMessage: 'Chưa kết nối được.',
        );
    }
  }

  void _rotateLocalChallengeNonce() {
    final current = _localConsent;
    if (current == null) return;
    _localConsent = current.copyWith(
      sessionId: _sessionId,
      nonce: BookConsentValidator.generateNonce(),
    );
  }

  Future<void> _sendHelloPacket() async {
    final consent = _localConsent;
    final transport = _transport;
    if (consent == null || transport == null || _helloSent) return;
    _helloSent = true;
    final hello = BookProtocolPacket(
      type: BookPacketType.hello,
      sessionId: _sessionId,
      body: <String, Object?>{
        'coupleId': consent.coupleId,
        'albumId': consent.albumId,
        'av': consent.albumVersion,
        'mv': consent.membershipVersion,
        'mh': manifest.manifestHash,
        'cnt': manifest.totalPhotos,
        'side': _side.name,
        'uid': consent.userId,
        'did': consent.deviceId,
        'nonce': consent.nonce,
        'exp': consent.expiresAtUtc.millisecondsSinceEpoch,
        'consented': true,
      },
    );
    await transport.sendPacket(hello);
  }

  Future<void> _handleProtocolPacket(BookProtocolPacket packet) async {
    // During initial unauthenticated HELLO exchange between two physical devices,
    // Central deterministically adopts Peripheral's random opaque sessionId and
    // re-sends its HELLO under that agreed sessionId so both sides complete mutual auth.
    var justAdoptedSessionId = false;
    if (packet.type == BookPacketType.hello &&
        !_hasCompletedInitialAuth &&
        !_sessionIdAgreed &&
        bleRole == NearbyBookRole.central &&
        packet.sessionId.startsWith('sess_')) {
      _sessionId = packet.sessionId;
      _sessionIdAgreed = true;
      justAdoptedSessionId = true;
      _helloSent = false;
      _localConsent = _localConsent?.copyWith(sessionId: _sessionId);
      _updateSnapshot(sessionId: _sessionId);
    } else if (packet.sessionId != _sessionId) {
      logger.info('auth', 'Rejected packet for mismatched session');
      return;
    }

    switch (packet.type) {
      case BookPacketType.hello:
        final consent = _localConsent;
        if (consent == null) return;
        final peerChallengeNonce = packet.body['nonce']?.toString() ?? '';
        final proof = BookConsentValidator.computeChallengeProof(
          pairCode: consent.pairCode,
          sessionId: _sessionId,
          coupleId: consent.coupleId,
          albumId: consent.albumId,
          albumVersion: consent.albumVersion,
          membershipVersion: consent.membershipVersion,
          manifestHash: manifest.manifestHash,
          challengeNonce: peerChallengeNonce,
          responderUserId: consent.userId,
          responderDeviceId: consent.deviceId,
        );
        await _transport?.sendPacket(
          BookProtocolPacket(
            type: BookPacketType.challengeResponse,
            sessionId: _sessionId,
            body: <String, Object?>{
              'coupleId': consent.coupleId,
              'albumId': consent.albumId,
              'av': consent.albumVersion,
              'mv': consent.membershipVersion,
              'mh': manifest.manifestHash,
              'cnt': manifest.totalPhotos,
              'side': _side.name,
              'uid': consent.userId,
              'did': consent.deviceId,
              'nonce': consent.nonce,
              'exp': consent.expiresAtUtc.millisecondsSinceEpoch,
              'consented': true,
              'proof': proof,
            },
          ),
        );
        if (!_peerAuthenticated && (!_helloSent || justAdoptedSessionId)) {
          await _sendHelloPacket();
        }

      case BookPacketType.challengeResponse:
        if (_peerAuthenticated) return;
        final consent = _localConsent;
        if (consent == null) return;
        final peerAnnouncement = PeerConsentAnnouncement(
          sessionId: packet.sessionId,
          coupleId: packet.body['coupleId']?.toString() ?? '',
          albumId: packet.body['albumId']?.toString() ?? '',
          albumVersion: (packet.body['av'] as num?)?.toInt() ?? -1,
          membershipVersion: (packet.body['mv'] as num?)?.toInt() ?? -1,
          manifestHash: packet.body['mh']?.toString(),
          photoCount: (packet.body['cnt'] as num?)?.toInt(),
          pageSide: packet.body['side']?.toString(),
          userId: packet.body['uid']?.toString() ?? '',
          deviceId: packet.body['did']?.toString() ?? '',
          nonce: packet.body['nonce']?.toString() ?? '',
          expiresAtUtcMs: (packet.body['exp'] as num?)?.toInt() ?? 0,
          hasActivelyConsented: packet.body['consented'] == true,
        );
        final proof = packet.body['proof']?.toString() ?? '';

        final validation = _consentValidator.validateMutualHandshake(
          localConsent: consent,
          peer: peerAnnouncement,
          expectedChallengeNonce: consent.nonce,
          peerProof: proof,
          expectedManifestHash: manifest.manifestHash,
          localPageSide: _side.name,
          expectedPeerUserId: _boundPeerUserId,
          expectedPeerDeviceId: _boundPeerDeviceId,
        );

        if (!validation.isValid) {
          logger.info('auth', 'Mutual auth rejected: ${validation.rejectionReason}');
          // Notify peer cleanly so it also exits with the friendly reason instead of hanging.
          try {
            await _transport?.sendPacket(
              BookProtocolPacket(
                type: BookPacketType.exitSession,
                sessionId: _sessionId,
                body: <String, Object?>{'message': validation.message},
              ),
            );
          } catch (_) {}
          _exited = true;
          await _teardownHardware();
          _updateSnapshot(
            stage: BookModeStage.exited,
            peerConnected: false,
            statusMessage: 'Không thể kết nối hai máy.',
            errorMessage: validation.message,
          );
          return;
        }

        _peerAuthenticated = true;
        _sessionIdAgreed = true;
        _boundPeerUserId ??= peerAnnouncement.userId;
        _boundPeerDeviceId ??= peerAnnouncement.deviceId;

        if (_awaitingResyncAfterReconnect && _protocol != null) {
          _awaitingResyncAfterReconnect = false;
          final resyncReq = _protocol!.onReconnected();
          _updateSnapshot(
            stage: BookModeStage.reconnecting,
            peerConnected: true,
            statusMessage: 'Đang đồng bộ lại trang đang xem…',
          );
          await _transport?.sendPacket(resyncReq);
          return;
        }

        _hasCompletedInitialAuth = true;
        final leader = mode == BookSessionMode.singleDeviceSimulation
            ? true
            : BookSyncProtocol.electLeader(
                localDeviceId: identity.deviceId,
                peerDeviceId: _boundPeerDeviceId!,
              );
        _protocol = BookSyncProtocol(
          sessionId: _sessionId,
          albumVersion: manifest.albumVersion,
          totalSpreads: manifest.totalSpreads,
          isLeader: leader,
        );

        if (mode == BookSessionMode.realBle) {
          await _startMotionListenerIfNeeded();
        }

        _updateSnapshot(
          stage: BookModeStage.calibrating,
          isLeader: leader,
          peerConnected: true,
          sensorAvailable: _sensorAvailable,
          statusMessage:
              'Hai máy đã kết nối thử thành công. Đặt hai máy cạnh nhau rồi bấm “Sẵn sàng”.',
        );

        if (mode == BookSessionMode.singleDeviceSimulation) {
          await calibrateNow();
        }

      case BookPacketType.flipIntent:
        if (!_peerAuthenticated) return;
        if (_protocol?.isLeader == true && _snapshot.canFlipManually) {
          final dirName = packet.body['dir']?.toString();
          final dir = dirName == PageTurnDirection.previous.name
              ? PageTurnDirection.previous
              : PageTurnDirection.next;
          final src = packet.body['src']?.toString() == 'gesture'
              ? 'peer_intent_gesture'
              : 'peer_intent';
          await _initiateFlip(dir, source: src);
        }

      case BookPacketType.prepare:
      case BookPacketType.readyAck:
      case BookPacketType.commit:
      case BookPacketType.resyncRequest:
      case BookPacketType.resyncAck:
        if (!_peerAuthenticated) {
          logger.info('auth', 'Dropped protocol packet before peer re-authentication');
          return;
        }
        final protocol = _protocol;
        if (protocol == null) return;
        final step = protocol.handlePacket(packet);
        for (final out in step.outboundPackets) {
          await _transport?.sendPacket(out);
        }
        if (step.rejectedReason != null) {
          logger.info('sync', 'Rejected packet: ${step.rejectedReason}');
          final isResyncReject = packet.type == BookPacketType.resyncAck ||
              packet.type == BookPacketType.resyncRequest;
          if (isResyncReject) {
            // Do NOT enter READY on a rejected resync (P0-03).
            _updateSnapshot(
              stage: BookModeStage.paused,
              peerConnected: false,
              pendingSeq: null,
              pendingSpreadIndex: null,
              errorMessage:
                  'Album trên hai máy không khớp phiên bản. Hãy đóng cuốn album và mở lại.',
              statusMessage: 'Tạm dừng · Cần mở lại để đồng bộ.',
            );
          }
          return;
        }
        final isResync = packet.type == BookPacketType.resyncAck ||
            packet.type == BookPacketType.resyncRequest;
        if (isResync) {
          _updateSnapshot(
            stage: _gestureDetector.isCalibrated || !_sensorAvailable
                ? BookModeStage.ready
                : BookModeStage.calibrating,
            committedSpreadIndex: protocol.committedSpreadIndex,
            committedSeq: protocol.committedSeq,
            pendingSeq: null,
            pendingSpreadIndex: null,
            peerConnected: true,
            statusMessage: 'Đã kết nối và đồng bộ lại trang đang xem.',
          );
        } else if (step.didCommit) {
          _prepareAckTimer?.cancel();
          _applyCommit(
            spreadIndex: step.committedSpreadIndex!,
            seq: step.committedSeq!,
            commitStartAtMs: step.commitStartAtMs,
            clockOffsetMs: protocol.clockOffsetMs,
          );
        }

      case BookPacketType.exitSession:
        final peerMsg = packet.body['message']?.toString();
        await exitSession(
          reasonMessage: (peerMsg != null && peerMsg.isNotEmpty)
              ? peerMsg
              : 'Người ấy đã đóng cuốn album.',
        );

      case BookPacketType.readyManifest:
        break;
    }
  }

  void _applyCommit({
    required int spreadIndex,
    required int seq,
    required int? commitStartAtMs,
    required int clockOffsetMs,
  }) {
    _commitScheduleTimer?.cancel();
    _commitVisualTimer?.cancel();

    void startVisualTurn() {
      if (_disposed || _exited) return;
      _updateSnapshot(
        stage: BookModeStage.openFlipping,
        committedSpreadIndex: spreadIndex,
        committedSeq: seq,
        pendingSeq: null,
        pendingSpreadIndex: null,
        clockOffsetMs: clockOffsetMs,
        statusMessage: 'Đang xem trang ${spreadIndex + 1} / ${manifest.totalSpreads}',
      );
      _commitVisualTimer = Timer(const Duration(milliseconds: 280), () {
        if (_disposed || _exited) return;
        if (_snapshot.stage == BookModeStage.openFlipping) {
          _updateSnapshot(
            stage: BookModeStage.ready,
            statusMessage: 'Sẵn sàng đọc',
          );
        }
      });
    }

    // Schedule visual start using `commitStartAtMs` adjusted for clock offset (P1-06).
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final delayMs = commitStartAtMs == null
        ? 0
        : (commitStartAtMs - nowMs).clamp(0, 300);

    if (delayMs > 0) {
      _commitScheduleTimer = Timer(Duration(milliseconds: delayMs), startVisualTurn);
    } else {
      startVisualTurn();
    }
  }

  Future<void> _startMotionListenerIfNeeded() async {
    if (_motionSub != null) return;
    final gen = _sessionGeneration;
    final ok = await platform.startMotionSensors();
    if (_isStale(gen)) {
      try {
        await platform.stopMotionSensors();
      } catch (_) {}
      return;
    }
    if (!ok) {
      _sensorAvailable = false;
      logger.info('motion', 'Motion sensors unavailable; manual fallback active');
      return;
    }
    _sensorAvailable = true;
    _motionSub = platform.motionEvents.listen((sample) {
      _latestMotionSample = sample;
      if (_disposed || _exited || !_gestureDetector.isCalibrated) return;
      final sessionReady = (_snapshot.stage == BookModeStage.ready ||
              _snapshot.stage == BookModeStage.closed) &&
          _snapshot.peerConnected &&
          _peerAuthenticated;
      final eval = _gestureDetector.processSample(
        sample: sample,
        isSessionReady: sessionReady,
        currentRssiDbm: _snapshot.lastRssiDbm,
        enforceRssiProximity: mode == BookSessionMode.realBle,
      );
      if (eval.phase == GesturePhase.closed &&
          _snapshot.stage != BookModeStage.closed) {
        _updateSnapshot(
          stage: BookModeStage.closed,
          statusMessage: 'Mở hai máy ra để lật trang…',
        );
      } else if (eval.phase == GesturePhase.ready &&
          _snapshot.stage == BookModeStage.closed) {
        _updateSnapshot(
          stage: BookModeStage.ready,
          statusMessage: 'Đã giữ nguyên trang hiện tại.',
        );
      }
      if (eval.didTriggerFlip) {
        _initiateFlip(PageTurnDirection.next, source: 'motion_gesture');
      }
    });
  }

  void _startRssiPolling() {
    _rssiTimer?.cancel();
    if (mode != BookSessionMode.realBle) return;
    _rssiTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_disposed && !_exited && _snapshot.peerConnected) {
        _transport?.requestRssi();
      }
    });
  }

  bool _isStale(int gen) => _disposed || _exited || gen != _sessionGeneration;

  Future<void> _teardownHardware() async {
    _rssiTimer?.cancel();
    _rssiTimer = null;
    _commitScheduleTimer?.cancel();
    _commitScheduleTimer = null;
    _commitVisualTimer?.cancel();
    _commitVisualTimer = null;
    _prepareAckTimer?.cancel();
    _prepareAckTimer = null;

    final motionSub = _motionSub;
    _motionSub = null;
    if (motionSub != null) {
      unawaited(motionSub.cancel());
    }

    final transportSub = _transportSub;
    _transportSub = null;
    if (transportSub != null) {
      unawaited(transportSub.cancel());
    }

    if (mode == BookSessionMode.realBle) {
      try {
        await platform.stopMotionSensors();
      } catch (_) {}
    }
    final transport = _transport;
    _transport = null;
    try {
      await transport?.stop();
    } catch (_) {}
    transport?.dispose();
  }

  void _updateSnapshot({
    BookModeStage? stage,
    BookPageSide? side,
    String? sessionId,
    int? committedSpreadIndex,
    int? committedSeq,
    bool? isLeader,
    bool? isCalibrated,
    bool? peerConnected,
    bool? sensorAvailable,
    int? lastRssiDbm,
    int? clockOffsetMs,
    String? statusMessage,
    Object? errorMessage = _sentinel,
    Object? pendingSeq = _sentinel,
    Object? pendingSpreadIndex = _sentinel,
  }) {
    if (_disposed) return;
    _snapshot = BookSessionSnapshot(
      mode: _snapshot.mode,
      stage: stage ?? _snapshot.stage,
      side: side ?? _snapshot.side,
      sessionId: sessionId ?? _snapshot.sessionId,
      manifest: _snapshot.manifest,
      committedSpreadIndex:
          committedSpreadIndex ?? _snapshot.committedSpreadIndex,
      committedSeq: committedSeq ?? _snapshot.committedSeq,
      isLeader: isLeader ?? _snapshot.isLeader,
      isCalibrated: isCalibrated ?? _snapshot.isCalibrated,
      peerConnected: peerConnected ?? _snapshot.peerConnected,
      sensorAvailable: sensorAvailable ?? _snapshot.sensorAvailable,
      lastRssiDbm: lastRssiDbm ?? _snapshot.lastRssiDbm,
      clockOffsetMs: clockOffsetMs ?? _snapshot.clockOffsetMs,
      statusMessage: statusMessage ?? _snapshot.statusMessage,
      errorMessage: identical(errorMessage, _sentinel)
          ? _snapshot.errorMessage
          : errorMessage as String?,
      pendingSeq: identical(pendingSeq, _sentinel)
          ? _snapshot.pendingSeq
          : pendingSeq as int?,
      pendingSpreadIndex: identical(pendingSpreadIndex, _sentinel)
          ? _snapshot.pendingSpreadIndex
          : pendingSpreadIndex as int?,
    );
    notifyListeners();
  }

  static const Object _sentinel = Object();

  @override
  void dispose() {
    _disposed = true;
    _exited = true;
    _sessionGeneration++;
    _rssiTimer?.cancel();
    _commitScheduleTimer?.cancel();
    _commitVisualTimer?.cancel();
    _prepareAckTimer?.cancel();
    _motionSub?.cancel();
    _transportSub?.cancel();
    _transport?.stop();
    _transport?.dispose();
    if (mode == BookSessionMode.realBle) {
      platform.stopAll();
    }
    super.dispose();
  }
}
