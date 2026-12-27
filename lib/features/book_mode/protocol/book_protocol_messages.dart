import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../domain/entities/book_state.dart';

/// Wire-level protocol messages exchanged over GATT or in-memory simulation.
enum BookPacketType {
  hello,
  challengeResponse,
  readyManifest,
  flipIntent,
  prepare,
  readyAck,
  commit,
  resyncRequest,
  resyncAck,
  exitSession,
}

@immutable
class BookProtocolPacket {
  const BookProtocolPacket({
    required this.type,
    required this.sessionId,
    required this.body,
  });

  final BookPacketType type;
  final String sessionId;
  final Map<String, Object?> body;

  Uint8List encode() {
    final map = <String, Object?>{
      't': type.name,
      'sid': sessionId,
      'b': body,
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(map)));
  }

  static BookProtocolPacket? decode(Uint8List bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      final typeName = decoded['t']?.toString();
      final sid = decoded['sid']?.toString();
      final bodyRaw = decoded['b'];
      if (typeName == null || sid == null || bodyRaw is! Map) return null;
      final type = BookPacketType.values.where((e) => e.name == typeName).firstOrNull;
      if (type == null) return null;
      return BookProtocolPacket(
        type: type,
        sessionId: sid,
        body: bodyRaw.map((k, v) => MapEntry(k.toString(), v)),
      );
    } catch (_) {
      return null;
    }
  }

  static BookProtocolPacket prepare({
    required String sessionId,
    required int seq,
    required int spreadIndex,
    required int albumVersion,
    required PageTurnDirection direction,
    required int leaderSentAtMs,
  }) {
    return BookProtocolPacket(
      type: BookPacketType.prepare,
      sessionId: sessionId,
      body: <String, Object?>{
        'seq': seq,
        'spread': spreadIndex,
        'av': albumVersion,
        'dir': direction.name,
        'ts': leaderSentAtMs,
      },
    );
  }

  static BookProtocolPacket readyAck({
    required String sessionId,
    required int seq,
    required int spreadIndex,
    required int albumVersion,
    required int leaderSentAtMs,
    required int responderTimeMs,
  }) {
    return BookProtocolPacket(
      type: BookPacketType.readyAck,
      sessionId: sessionId,
      body: <String, Object?>{
        'seq': seq,
        'spread': spreadIndex,
        'av': albumVersion,
        'lts': leaderSentAtMs,
        'rts': responderTimeMs,
      },
    );
  }

  static BookProtocolPacket commit({
    required String sessionId,
    required int seq,
    required int spreadIndex,
    required int albumVersion,
    required int startAtMs,
    required int leaderTimeMs,
  }) {
    return BookProtocolPacket(
      type: BookPacketType.commit,
      sessionId: sessionId,
      body: <String, Object?>{
        'seq': seq,
        'spread': spreadIndex,
        'av': albumVersion,
        'startAt': startAtMs,
        'lts': leaderTimeMs,
      },
    );
  }

  static BookProtocolPacket resyncRequest({
    required String sessionId,
    required int lastCommittedSeq,
    required int lastCommittedSpread,
    required int albumVersion,
  }) {
    return BookProtocolPacket(
      type: BookPacketType.resyncRequest,
      sessionId: sessionId,
      body: <String, Object?>{
        'seq': lastCommittedSeq,
        'spread': lastCommittedSpread,
        'av': albumVersion,
      },
    );
  }

  static BookProtocolPacket resyncAck({
    required String sessionId,
    required int committedSeq,
    required int committedSpread,
    required int albumVersion,
  }) {
    return BookProtocolPacket(
      type: BookPacketType.resyncAck,
      sessionId: sessionId,
      body: <String, Object?>{
        'seq': committedSeq,
        'spread': committedSpread,
        'av': albumVersion,
      },
    );
  }
}
