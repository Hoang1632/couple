import 'package:meta/meta.dart';

import '../domain/entities/book_state.dart';
import 'book_protocol_messages.dart';

@immutable
class PendingPrepare {
  const PendingPrepare({
    required this.seq,
    required this.spreadIndex,
    required this.albumVersion,
    required this.direction,
    required this.sentAtMs,
    required this.localReady,
    required this.peerReady,
  });

  final int seq;
  final int spreadIndex;
  final int albumVersion;
  final PageTurnDirection direction;
  final int sentAtMs;
  final bool localReady;
  final bool peerReady;

  bool get bothReady => localReady && peerReady;

  PendingPrepare copyWith({bool? localReady, bool? peerReady}) {
    return PendingPrepare(
      seq: seq,
      spreadIndex: spreadIndex,
      albumVersion: albumVersion,
      direction: direction,
      sentAtMs: sentAtMs,
      localReady: localReady ?? this.localReady,
      peerReady: peerReady ?? this.peerReady,
    );
  }
}

@immutable
class ProtocolStepResult {
  const ProtocolStepResult({
    this.outboundPackets = const <BookProtocolPacket>[],
    this.committedSpreadIndex,
    this.committedSeq,
    this.commitStartAtMs,
    this.rejectedReason,
  });

  final List<BookProtocolPacket> outboundPackets;
  final int? committedSpreadIndex;
  final int? committedSeq;
  final int? commitStartAtMs;
  final String? rejectedReason;

  bool get didCommit => committedSpreadIndex != null && committedSeq != null;
}

/// Deterministic two-phone page-turn protocol (PDF p.5 & Prompt 3):
/// - Single leader per session.
/// - PREPARE(sessionId, seq, spreadIndex, albumVersion) -> READY_ACK from peer
///   -> COMMIT(startAtMs).
/// - Strict monotonic `seq` rejects duplicates, replays, and out-of-order events.
/// - Disconnect freezes on `lastCommittedSpreadIndex`; reconnect runs `RESYNC_REQ`/`RESYNC_ACK`.
class BookSyncProtocol {
  BookSyncProtocol({
    required this.sessionId,
    required this.albumVersion,
    required this.totalSpreads,
    required this.isLeader,
    this.syncLeadTimeMs = 120,
    this.pendingPrepareTimeoutMs = 2500,
    int Function()? nowMs,
  }) : _nowMs = nowMs ?? _defaultNowMs;

  static int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

  final String sessionId;
  final int albumVersion;
  final int totalSpreads;
  final bool isLeader;
  final int syncLeadTimeMs;
  final int pendingPrepareTimeoutMs;
  final int Function() _nowMs;

  int _committedSeq = 0;
  int _committedSpreadIndex = 0;
  int _clockOffsetMs = 0;
  bool _connected = true;
  PendingPrepare? _pending;

  int get committedSeq => _committedSeq;
  int get committedSpreadIndex => _committedSpreadIndex;
  int get clockOffsetMs => _clockOffsetMs;
  bool get isConnected => _connected;
  PendingPrepare? get pending => _pending;

  /// Deterministically elects a single leader between two distinct devices.
  static bool electLeader({
    required String localDeviceId,
    required String peerDeviceId,
  }) {
    return localDeviceId.compareTo(peerDeviceId) < 0;
  }

  /// Leader proposes a page turn. Follower must forward intent or wait for leader's PREPARE.
  ProtocolStepResult proposeFlip(PageTurnDirection direction) {
    if (!_connected) {
      return const ProtocolStepResult(
        rejectedReason: 'Mất kết nối với máy còn lại; giữ nguyên trang đã chốt.',
      );
    }
    if (!isLeader) {
      return const ProtocolStepResult(
        rejectedReason: 'Chỉ máy Leader mới được phát lệnh PREPARE.',
      );
    }
    if (_pending != null) {
      if (_nowMs() - _pending!.sentAtMs >= pendingPrepareTimeoutMs) {
        _pending = null;
      } else {
        return const ProtocolStepResult(
          rejectedReason: 'Đang chờ xác nhận lượt lật trước đó.',
        );
      }
    }
    final targetSpread = direction == PageTurnDirection.next
        ? _committedSpreadIndex + 1
        : _committedSpreadIndex - 1;
    if (targetSpread < 0 || targetSpread >= totalSpreads) {
      return const ProtocolStepResult(
        rejectedReason: 'Đã đến đầu hoặc cuối danh sách ảnh trong phiên.',
      );
    }

    final nextSeq = _committedSeq + 1;
    final sentAt = _nowMs();
    _pending = PendingPrepare(
      seq: nextSeq,
      spreadIndex: targetSpread,
      albumVersion: albumVersion,
      direction: direction,
      sentAtMs: sentAt,
      localReady: true,
      peerReady: false,
    );

    return ProtocolStepResult(
      outboundPackets: [
        BookProtocolPacket.prepare(
          sessionId: sessionId,
          seq: nextSeq,
          spreadIndex: targetSpread,
          albumVersion: albumVersion,
          direction: direction,
          leaderSentAtMs: sentAt,
        ),
      ],
    );
  }

  /// Processes an incoming protocol packet from the peer.
  ProtocolStepResult handlePacket(BookProtocolPacket packet) {
    if (packet.sessionId != sessionId) {
      return const ProtocolStepResult(rejectedReason: 'Sai sessionId.');
    }
    if (!_connected &&
        packet.type != BookPacketType.resyncRequest &&
        packet.type != BookPacketType.resyncAck) {
      return const ProtocolStepResult(
        rejectedReason: 'Bỏ qua gói tin khi phiên đang PAUSED/mất kết nối.',
      );
    }

    switch (packet.type) {
      case BookPacketType.prepare:
        return _handlePrepare(packet);
      case BookPacketType.readyAck:
        return _handleReadyAck(packet);
      case BookPacketType.commit:
        return _handleCommit(packet);
      case BookPacketType.resyncRequest:
        return _handleResyncRequest(packet);
      case BookPacketType.resyncAck:
        return _handleResyncAck(packet);
      default:
        return const ProtocolStepResult();
    }
  }

  /// Called when BLE drops: drops any uncommitted PREPARE and freezes at committed state.
  void onDisconnected() {
    _connected = false;
    _pending = null;
  }

  /// Called when BLE reconnects: creates a RESYNC_REQ packet carrying last committed state.
  BookProtocolPacket onReconnected() {
    _connected = true;
    _pending = null;
    return BookProtocolPacket.resyncRequest(
      sessionId: sessionId,
      lastCommittedSeq: _committedSeq,
      lastCommittedSpread: _committedSpreadIndex,
      albumVersion: albumVersion,
    );
  }

  ProtocolStepResult _handlePrepare(BookProtocolPacket packet) {
    final seq = (packet.body['seq'] as num?)?.toInt();
    final spread = (packet.body['spread'] as num?)?.toInt();
    final av = (packet.body['av'] as num?)?.toInt();
    final leaderSentAt = (packet.body['ts'] as num?)?.toInt() ?? _nowMs();
    final dirName = packet.body['dir']?.toString() ?? PageTurnDirection.next.name;
    final dir = dirName == PageTurnDirection.previous.name
        ? PageTurnDirection.previous
        : PageTurnDirection.next;

    if (seq == null || spread == null || av == null) {
      return const ProtocolStepResult(rejectedReason: 'Thiếu trường trong PREPARE.');
    }
    if (av != albumVersion) {
      return const ProtocolStepResult(rejectedReason: 'Sai album_version trong PREPARE.');
    }
    if (seq != _committedSeq + 1) {
      return ProtocolStepResult(
        rejectedReason:
            'Bỏ qua PREPARE sai thứ tự/trùng lặp (nhận seq=$seq, kỳ vọng ${_committedSeq + 1}).',
      );
    }
    if (spread < 0 || spread >= totalSpreads) {
      return const ProtocolStepResult(rejectedReason: 'Chỉ số spread vượt giới hạn.');
    }

    _pending = PendingPrepare(
      seq: seq,
      spreadIndex: spread,
      albumVersion: av,
      direction: dir,
      sentAtMs: leaderSentAt,
      localReady: true,
      peerReady: true,
    );

    return ProtocolStepResult(
      outboundPackets: [
        BookProtocolPacket.readyAck(
          sessionId: sessionId,
          seq: seq,
          spreadIndex: spread,
          albumVersion: albumVersion,
          leaderSentAtMs: leaderSentAt,
          responderTimeMs: _nowMs(),
        ),
      ],
    );
  }

  ProtocolStepResult _handleReadyAck(BookProtocolPacket packet) {
    if (!isLeader) {
      return const ProtocolStepResult(rejectedReason: 'Follower không xử lý READY_ACK.');
    }
    final pending = _pending;
    if (pending == null) {
      return const ProtocolStepResult(rejectedReason: 'Không có PREPARE đang chờ ACK.');
    }
    final seq = (packet.body['seq'] as num?)?.toInt();
    final spread = (packet.body['spread'] as num?)?.toInt();
    final av = (packet.body['av'] as num?)?.toInt();
    final lts = (packet.body['lts'] as num?)?.toInt();
    final rts = (packet.body['rts'] as num?)?.toInt();

    if (av != albumVersion || seq != pending.seq || spread != pending.spreadIndex) {
      return const ProtocolStepResult(
        rejectedReason: 'READY_ACK không khớp seq/spread/version đang chờ.',
      );
    }

    final now = _nowMs();
    if (lts != null && rts != null) {
      final rtt = (now - lts).clamp(0, 5000);
      final estimatedPeerNow = rts + (rtt ~/ 2);
      final sampleOffset = estimatedPeerNow - now;
      _clockOffsetMs = _clockOffsetMs == 0
          ? sampleOffset
          : ((_clockOffsetMs * 7 + sampleOffset * 3) ~/ 10);
    }

    final updated = pending.copyWith(peerReady: true);
    if (!updated.bothReady) {
      _pending = updated;
      return const ProtocolStepResult();
    }

    // Both sides ready -> commit monotonically and broadcast COMMIT(startAtMs).
    final startAt = now + syncLeadTimeMs;
    _committedSeq = updated.seq;
    _committedSpreadIndex = updated.spreadIndex;
    _pending = null;

    return ProtocolStepResult(
      outboundPackets: [
        BookProtocolPacket.commit(
          sessionId: sessionId,
          seq: _committedSeq,
          spreadIndex: _committedSpreadIndex,
          albumVersion: albumVersion,
          startAtMs: startAt,
          leaderTimeMs: now,
        ),
      ],
      committedSeq: _committedSeq,
      committedSpreadIndex: _committedSpreadIndex,
      commitStartAtMs: startAt,
    );
  }

  ProtocolStepResult _handleCommit(BookProtocolPacket packet) {
    final seq = (packet.body['seq'] as num?)?.toInt();
    final spread = (packet.body['spread'] as num?)?.toInt();
    final av = (packet.body['av'] as num?)?.toInt();
    final startAt = (packet.body['startAt'] as num?)?.toInt() ?? _nowMs();

    if (seq == null || spread == null || av == null) {
      return const ProtocolStepResult(rejectedReason: 'Thiếu trường trong COMMIT.');
    }
    if (av != albumVersion) {
      return const ProtocolStepResult(rejectedReason: 'Sai album_version trong COMMIT.');
    }
    final pending = _pending;
    if (pending == null || pending.seq != seq || pending.spreadIndex != spread) {
      return const ProtocolStepResult(
        rejectedReason: 'Từ chối COMMIT không có PREPARE tương ứng hoặc trùng lặp.',
      );
    }
    if (seq <= _committedSeq) {
      return const ProtocolStepResult(rejectedReason: 'Bỏ qua COMMIT cũ (seq <= committed).');
    }

    _committedSeq = seq;
    _committedSpreadIndex = spread;
    _pending = null;

    return ProtocolStepResult(
      committedSeq: _committedSeq,
      committedSpreadIndex: _committedSpreadIndex,
      commitStartAtMs: startAt,
    );
  }

  ProtocolStepResult _handleResyncRequest(BookProtocolPacket packet) {
    final av = (packet.body['av'] as num?)?.toInt();
    if (av != albumVersion) {
      return const ProtocolStepResult(rejectedReason: 'Sai album_version khi resync.');
    }
    final peerSeq = (packet.body['seq'] as num?)?.toInt() ?? 0;
    final peerSpread = (packet.body['spread'] as num?)?.toInt() ?? 0;
    _connected = true;
    _pending = null;

    // Converge to the highest committed seq (authoritative state).
    if (peerSeq > _committedSeq && peerSpread >= 0 && peerSpread < totalSpreads) {
      _committedSeq = peerSeq;
      _committedSpreadIndex = peerSpread;
    }

    return ProtocolStepResult(
      outboundPackets: [
        BookProtocolPacket.resyncAck(
          sessionId: sessionId,
          committedSeq: _committedSeq,
          committedSpread: _committedSpreadIndex,
          albumVersion: albumVersion,
        ),
      ],
      committedSeq: _committedSeq,
      committedSpreadIndex: _committedSpreadIndex,
    );
  }

  ProtocolStepResult _handleResyncAck(BookProtocolPacket packet) {
    final av = (packet.body['av'] as num?)?.toInt();
    if (av != albumVersion) {
      return const ProtocolStepResult(rejectedReason: 'Sai album_version trong RESYNC_ACK.');
    }
    final seq = (packet.body['seq'] as num?)?.toInt() ?? _committedSeq;
    final spread = (packet.body['spread'] as num?)?.toInt() ?? _committedSpreadIndex;
    _connected = true;
    _pending = null;
    if (seq >= _committedSeq && spread >= 0 && spread < totalSpreads) {
      _committedSeq = seq;
      _committedSpreadIndex = spread;
    }
    return ProtocolStepResult(
      committedSeq: _committedSeq,
      committedSpreadIndex: _committedSpreadIndex,
    );
  }
}
