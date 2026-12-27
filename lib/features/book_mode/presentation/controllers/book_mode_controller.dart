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

/// Orchestrates Book Mode lifecycle:
/// 1. Explicit dual consent & permission check (never starts before button tap).
/// 2. Foreground BLE discovery or explicit Single-Device Simulation.
/// 3. Mutual challenge-response handshake (rejects same user, wrong pair, replay, expiry).
/// 4. Per-device relative orientation calibration.
/// 5. Gesture (READY -> CLOSED -> OPEN/FLIPPING -> READY) + Manual arrows.
/// 6. Single-leader PREPARE -> READY_ACK -> COMMIT(startAt) sync + PAUSED/RECONNECT.
/// 7. Immediate teardown on cancel/exit/background with zero auto-restart.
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
  })  : _consentValidator = consentValidator ?? BookConsentValidator(),
        _gestureDetector = gestureDetector ?? BookGestureDetector(),
        _side = initialSide,
        _sessionId = _deriveSessionId(manifest.albumId, pairCode) {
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
      statusMessage: 'Sẵn sàng khởi tạo phiên Book mode.',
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

  final String _sessionId;
  BookPageSide _side;
  late BookSessionSnapshot _snapshot;

  BookConsentTicket? _localConsent;
  BookTransport? _transport;
  BookSyncProtocol? _protocol;
  StreamSubscription<BookTransportEvent>? _transportSub;
  StreamSubscription<MotionSampleEvent>? _motionSub;
  Timer? _rssiTimer;
  Timer? _commitVisualTimer;

  MotionSampleEvent? _latestMotionSample;
  String? _peerDeviceId;
  bool _helloSent = false;
  bool _peerAuthenticated = false;
  bool _connectingPeer = false;
  bool _disposed = false;

  BookSessionSnapshot get snapshot => _snapshot;
  double get currentFoldAngleDeg => _gestureDetector.filteredFoldAngleDeg;
  bool get isSimulated => mode == BookSessionMode.singleDeviceSimulation;

  static String _deriveSessionId(String albumId, String pairCode) {
    final normalized = pairCode.trim().toUpperCase();
    return 'bk_${albumId}_$normalized';
  }

  /// Starts the session ONLY after the user actively pressed "Mở album cùng nhau".
  Future<void> startWithExplicitConsent() async {
    if (_disposed) return;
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

    _updateSnapshot(
      stage: BookModeStage.bothConsent,
      statusMessage: 'Đã ghi nhận đồng ý trên máy này. Đang kiểm tra kết nối...',
      errorMessage: null,
    );

    if (mode == BookSessionMode.realBle) {
      final perm = await permissionService.requestForBookMode();
      if (!perm.canProceed) {
        logger.info('book', 'BLE permission or hardware blocked');
        _updateSnapshot(
          stage: BookModeStage.exited,
          peerConnected: false,
          statusMessage: 'Không thể bắt đầu BLE thật.',
          errorMessage: perm.guidanceMessage,
        );
        return;
      }
      if (bleRole == NearbyBookRole.peripheral && !perm.status.canAdvertise) {
        _updateSnapshot(
          stage: BookModeStage.exited,
          peerConnected: false,
          statusMessage: 'Máy này không hỗ trợ phát BLE (Peripheral).',
          errorMessage:
              'Thiết bị không hỗ trợ BLE Advertising. Hãy đổi sang vai trò Quét (Central) trên máy này và Phát (Peripheral) trên máy còn lại.',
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
                pairCode: pairCode,
                totalSpreads: manifest.totalSpreads,
              )
            : BleBookTransport(platform));

    _transportSub = _transport!.events.listen(_handleTransportEvent);

    _updateSnapshot(
      stage: BookModeStage.discovering,
      statusMessage: mode == BookSessionMode.singleDeviceSimulation
          ? 'Đang khởi tạo máy ảo mô phỏng (không dùng BLE thật)...'
          : bleRole == NearbyBookRole.peripheral
              ? 'Đang phát Service UUID (không kèm ID/bí mật). Chờ người kia bấm mở...'
              : 'Đang quét máy còn lại trong tầm gần. Cả hai cần cùng bấm mở...',
    );

    final started = await _transport!.start(role: bleRole);
    if (!started && !_disposed) {
      _updateSnapshot(
        stage: BookModeStage.exited,
        statusMessage: 'Khởi tạo kết nối thất bại.',
        errorMessage: 'Không thể bật kênh BLE foreground. Vui lòng thử lại hoặc dùng Mô phỏng.',
      );
    }
  }

  void selectSide(BookPageSide newSide) {
    if (_disposed) return;
    _side = newSide;
    _updateSnapshot(side: newSide);
  }

  /// Calibrates the device's neutral flat orientation for relative fold detection.
  Future<void> calibrateNow() async {
    if (_disposed) return;
    if (_snapshot.stage != BookModeStage.calibrating &&
        _snapshot.stage != BookModeStage.ready) {
      return;
    }

    if (mode == BookSessionMode.realBle) {
      await _startMotionListenerIfNeeded();
    }

    final sample = _latestMotionSample ??
        BookGestureDetector.sampleAtFoldAngle(
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          angleDeg: 0.0,
          gyroYRadPerSec: 0.0,
        );
    _gestureDetector.calibrate(sample);

    _updateSnapshot(
      stage: BookModeStage.ready,
      isCalibrated: true,
      statusMessage: mode == BookSessionMode.singleDeviceSimulation
          ? 'Đã hiệu chỉnh (Mô phỏng). Có thể thử nút Úp–Mở mô phỏng hoặc mũi tên.'
          : 'Đã hiệu chỉnh góc nghỉ. Úp hai màn hình vào nhau rồi mở ra để lật trang, hoặc dùng mũi tên.',
    );
  }

  /// Manual fallback page turn (always available while connected in Book Mode).
  Future<void> triggerManualFlip(PageTurnDirection direction) async {
    if (_disposed || !_snapshot.canFlipManually) return;
    await _initiateFlip(direction, source: 'manual');
  }

  /// Simulates a full relative fold-close -> hold -> open gesture through the real
  /// [BookGestureDetector] state machine (Simulation mode only).
  Future<void> simulateFoldAndOpenGesture(PageTurnDirection direction) async {
    if (_disposed || !isSimulated || !_snapshot.canFlipByGesture) return;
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
          statusMessage: 'Phát hiện trạng thái ÚP (CLOSED)... đang chờ mở ra.',
        );
      }
      if (eval.didTriggerFlip) {
        await _initiateFlip(direction, source: 'simulated_gesture');
        return;
      }
    }
  }

  /// Simulation controls to verify disconnect -> PAUSED -> reconnect resync in UI.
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

  /// Explicit user-triggered BLE reconnect attempt from PAUSED state.
  /// Never invoked automatically without user intent.
  Future<void> retryBleReconnect() async {
    if (_disposed || mode != BookSessionMode.realBle) return;
    if (_snapshot.stage != BookModeStage.paused) return;
    final transport = _transport;
    if (transport == null) return;
    _connectingPeer = false;
    _updateSnapshot(
      stage: BookModeStage.reconnecting,
      statusMessage: 'Đang tìm lại máy đối phương để đồng bộ trang đã chốt...',
      errorMessage: null,
    );
    await transport.start(role: bleRole);
  }

  /// Called when app goes to background or screen locks: stops BLE/sensors immediately
  /// and NEVER auto-restarts without fresh user consent.
  Future<void> handleAppPausedOrLocked() async {
    if (_disposed || _snapshot.stage == BookModeStage.exited) return;
    logger.info('book', 'App paused/locked -> stopping Book session safely');
    await exitSession(
      reasonMessage:
          'Ứng dụng vừa chuyển nền hoặc khóa màn hình. Phiên Book đã dừng an toàn để bảo vệ quyền riêng tư.',
    );
  }

  /// Cancels or exits Book Mode cleanly, stopping discovery, GATT, timers, and sensors.
  Future<void> exitSession({String? reasonMessage}) async {
    if (_disposed) return;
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
    _gestureDetector.reset();
    _protocol?.onDisconnected();

    _updateSnapshot(
      stage: BookModeStage.exited,
      peerConnected: false,
      isCalibrated: false,
      pendingSeq: null,
      pendingSpreadIndex: null,
      statusMessage: reasonMessage ?? 'Đã thoát Book mode. Ảnh gốc trong album không thay đổi.',
    );
  }

  Future<void> _initiateFlip(
    PageTurnDirection direction, {
    required String source,
  }) async {
    final protocol = _protocol;
    final transport = _transport;
    if (protocol == null || transport == null || !_snapshot.peerConnected) return;

    if (protocol.isLeader) {
      final step = protocol.proposeFlip(direction);
      if (step.rejectedReason != null) {
        _updateSnapshot(
          stage: _snapshot.stage == BookModeStage.closed
              ? BookModeStage.ready
              : _snapshot.stage,
          statusMessage: step.rejectedReason!,
        );
        return;
      }
      _updateSnapshot(
        stage: BookModeStage.openFlipping,
        pendingSeq: protocol.pending?.seq,
        pendingSpreadIndex: protocol.pending?.spreadIndex,
        statusMessage: 'Đang đồng bộ PREPARE (seq ${protocol.pending?.seq})...',
      );
      for (final pkt in step.outboundPackets) {
        await transport.sendPacket(pkt);
      }
      logger.info('sync', 'Leader sent PREPARE ($source)');
    } else {
      // Follower forwards flip intent to leader; only leader increments seq.
      await transport.sendPacket(
        BookProtocolPacket(
          type: BookPacketType.flipIntent,
          sessionId: _sessionId,
          body: <String, Object?>{'dir': direction.name},
        ),
      );
      _updateSnapshot(
        statusMessage: 'Đã gửi yêu cầu lật tới máy Leader, chờ PREPARE/COMMIT...',
      );
    }
  }

  Future<void> _handleTransportEvent(BookTransportEvent event) async {
    if (_disposed) return;
    switch (event) {
      case TransportStateEvent(:final status, :final message):
        logger.info('ble', 'state=$status');
        if (status == 'gatt_ready' &&
            bleRole == NearbyBookRole.peripheral &&
            !_peerAuthenticated) {
          await _sendHelloPacket();
        } else if (message.isNotEmpty &&
            _snapshot.stage == BookModeStage.discovering) {
          _updateSnapshot(statusMessage: message);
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
            statusMessage:
                'Tìm thấy thiết bị có Service UUID khớp (RSSI ~$rssi dBm). Đang kết nối GATT...',
          );
          await _transport?.connectToPeer(peerHandle);
        }

      case TransportConnectionEvent(:final connected, :final reason):
        _connectingPeer = false;
        if (connected) {
          if (_snapshot.stage == BookModeStage.paused ||
              _snapshot.stage == BookModeStage.reconnecting) {
            final resyncPkt = _protocol?.onReconnected();
            _updateSnapshot(
              stage: BookModeStage.reconnecting,
              peerConnected: true,
              statusMessage: 'Kết nối lại thành công. Đang đồng bộ lại seq và trang đã chốt...',
            );
            if (resyncPkt != null) {
              await _transport?.sendPacket(resyncPkt);
            }
          } else {
            _updateSnapshot(
              stage: BookModeStage.mutualAuth,
              peerConnected: true,
              statusMessage:
                  'Đã kết nối GATT. Đang xác thực hai chiều bằng challenge-response...',
            );
            await _sendHelloPacket();
            _startRssiPolling();
          }
        } else {
          if (reason == 'app_backgrounded' || reason == 'app_stopped') {
            await handleAppPausedOrLocked();
            return;
          }
          if (_peerAuthenticated && _snapshot.stage != BookModeStage.exited) {
            _protocol?.onDisconnected();
            _updateSnapshot(
              stage: BookModeStage.paused,
              peerConnected: false,
              pendingSeq: null,
              pendingSpreadIndex: null,
              statusMessage:
                  'Mất kết nối BLE ($reason). Giữ nguyên trang đã chốt (${_snapshot.committedSpreadIndex + 1}/${manifest.totalSpreads}) — không cam kết đồng bộ khi đứt kết nối.',
            );
          } else if (_snapshot.stage != BookModeStage.exited) {
            _updateSnapshot(
              stage: BookModeStage.discovering,
              peerConnected: false,
              statusMessage: 'Kết nối gián đoạn ($reason). Đang chờ máy còn lại...',
            );
          }
        }

      case TransportPacketEvent(:final packet):
        await _handleProtocolPacket(packet);

      case TransportRssiEvent(:final rssi):
        _updateSnapshot(lastRssiDbm: rssi);

      case TransportErrorEvent(:final code, :final message):
        logger.info('ble', 'error=$code');
        _updateSnapshot(
          errorMessage: 'Lỗi BLE ($code): $message',
          statusMessage: 'Kết nối gặp lỗi. Bạn có thể thoát hoặc dùng chế độ Mô phỏng.',
        );
    }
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
    if (packet.sessionId != _sessionId) {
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
          sessionId: consent.sessionId,
          coupleId: consent.coupleId,
          albumId: consent.albumId,
          albumVersion: consent.albumVersion,
          membershipVersion: consent.membershipVersion,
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
              'uid': consent.userId,
              'did': consent.deviceId,
              'nonce': consent.nonce,
              'exp': consent.expiresAtUtc.millisecondsSinceEpoch,
              'consented': true,
              'proof': proof,
            },
          ),
        );
        if (!_peerAuthenticated && !_helloSent) {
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
        );

        if (!validation.isValid) {
          logger.info('auth', 'Mutual auth rejected: ${validation.rejectionReason}');
          await _teardownHardware();
          _updateSnapshot(
            stage: BookModeStage.exited,
            peerConnected: false,
            statusMessage: 'Từ chối ghép phiên Book mode.',
            errorMessage: validation.message,
          );
          return;
        }

        _peerAuthenticated = true;
        _peerDeviceId = peerAnnouncement.deviceId;
        final leader = mode == BookSessionMode.singleDeviceSimulation
            ? true
            : BookSyncProtocol.electLeader(
                localDeviceId: identity.deviceId,
                peerDeviceId: _peerDeviceId!,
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
          statusMessage:
              'Xác thực hai máy thành công (${leader ? "Leader" : "Follower"}). '
              'Chọn Trang trái/phải và bấm Hiệu chỉnh để bắt đầu đọc.',
        );

        // In simulation mode, auto-calibrate cleanly after entering CALIBRATING
        // so user can still re-calibrate or start reading smoothly.
        if (mode == BookSessionMode.singleDeviceSimulation) {
          await calibrateNow();
        }

      case BookPacketType.flipIntent:
        if (_protocol?.isLeader == true && _snapshot.canFlipManually) {
          final dirName = packet.body['dir']?.toString();
          final dir = dirName == PageTurnDirection.previous.name
              ? PageTurnDirection.previous
              : PageTurnDirection.next;
          await _initiateFlip(dir, source: 'peer_intent');
        }

      case BookPacketType.prepare:
      case BookPacketType.readyAck:
      case BookPacketType.commit:
      case BookPacketType.resyncRequest:
      case BookPacketType.resyncAck:
        final protocol = _protocol;
        if (protocol == null) return;
        final step = protocol.handlePacket(packet);
        for (final out in step.outboundPackets) {
          await _transport?.sendPacket(out);
        }
        if (step.rejectedReason != null) {
          logger.info('sync', 'Rejected packet: ${step.rejectedReason}');
        }
        final isResync = packet.type == BookPacketType.resyncAck ||
            packet.type == BookPacketType.resyncRequest;
        if (isResync) {
          _updateSnapshot(
            stage: _gestureDetector.isCalibrated
                ? BookModeStage.ready
                : BookModeStage.calibrating,
            committedSpreadIndex: protocol.committedSpreadIndex,
            committedSeq: protocol.committedSeq,
            pendingSeq: null,
            pendingSpreadIndex: null,
            peerConnected: true,
            statusMessage:
                'Đã đồng bộ lại phiên (seq ${protocol.committedSeq}, spread ${protocol.committedSpreadIndex + 1}).',
          );
        } else if (step.didCommit) {
          _applyCommit(
            spreadIndex: step.committedSpreadIndex!,
            seq: step.committedSeq!,
            clockOffsetMs: protocol.clockOffsetMs,
          );
        }

      case BookPacketType.exitSession:
        await exitSession(
          reasonMessage: 'Máy còn lại đã kết thúc phiên Book mode.',
        );

      case BookPacketType.readyManifest:
        break;
    }
  }

  void _applyCommit({
    required int spreadIndex,
    required int seq,
    required int clockOffsetMs,
  }) {
    _commitVisualTimer?.cancel();
    _updateSnapshot(
      stage: BookModeStage.openFlipping,
      committedSpreadIndex: spreadIndex,
      committedSeq: seq,
      pendingSeq: null,
      pendingSpreadIndex: null,
      clockOffsetMs: clockOffsetMs,
      statusMessage:
          'Đã chốt lật trang (seq $seq · Spread ${spreadIndex + 1}/${manifest.totalSpreads}).',
    );
    _commitVisualTimer = Timer(const Duration(milliseconds: 280), () {
      if (_disposed) return;
      if (_snapshot.stage == BookModeStage.openFlipping) {
        _updateSnapshot(stage: BookModeStage.ready);
      }
    });
  }

  Future<void> _startMotionListenerIfNeeded() async {
    if (_motionSub != null) return;
    final ok = await platform.startMotionSensors();
    if (!ok) {
      logger.info('motion', 'Motion sensors unavailable; manual fallback active');
      return;
    }
    _motionSub = platform.motionEvents.listen((sample) {
      _latestMotionSample = sample;
      if (_disposed || !_gestureDetector.isCalibrated) return;
      final sessionReady = (_snapshot.stage == BookModeStage.ready ||
              _snapshot.stage == BookModeStage.closed) &&
          _snapshot.peerConnected;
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
          statusMessage: 'Đang úp sách (CLOSED)... mở ra để lật trang tiếp.',
        );
      } else if (eval.phase == GesturePhase.ready &&
          _snapshot.stage == BookModeStage.closed) {
        _updateSnapshot(
          stage: BookModeStage.ready,
          statusMessage: 'Hủy cử chỉ úp (giữ nguyên trang).',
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
      if (!_disposed && _snapshot.peerConnected) {
        _transport?.requestRssi();
      }
    });
  }

  Future<void> _teardownHardware() async {
    _rssiTimer?.cancel();
    _rssiTimer = null;
    _commitVisualTimer?.cancel();
    _commitVisualTimer = null;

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
    int? committedSpreadIndex,
    int? committedSeq,
    bool? isLeader,
    bool? isCalibrated,
    bool? peerConnected,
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
      sessionId: _snapshot.sessionId,
      manifest: _snapshot.manifest,
      committedSpreadIndex:
          committedSpreadIndex ?? _snapshot.committedSpreadIndex,
      committedSeq: committedSeq ?? _snapshot.committedSeq,
      isLeader: isLeader ?? _snapshot.isLeader,
      isCalibrated: isCalibrated ?? _snapshot.isCalibrated,
      peerConnected: peerConnected ?? _snapshot.peerConnected,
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
    if (_disposed) return;
    _disposed = true;
    _rssiTimer?.cancel();
    _commitVisualTimer?.cancel();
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
