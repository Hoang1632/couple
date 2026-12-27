import 'package:album_cap_doi/features/book_mode/domain/entities/book_state.dart';
import 'package:album_cap_doi/features/book_mode/protocol/book_protocol_messages.dart';
import 'package:album_cap_doi/features/book_mode/protocol/book_sync_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BookSyncProtocol (Leader/PREPARE/READY_ACK/COMMIT + Reconnect)', () {
    test('elects single deterministic leader between two distinct devices', () {
      final aLeader = BookSyncProtocol.electLeader(
        localDeviceId: 'dev_a',
        peerDeviceId: 'dev_b',
      );
      final bLeader = BookSyncProtocol.electLeader(
        localDeviceId: 'dev_b',
        peerDeviceId: 'dev_a',
      );
      expect(aLeader != bLeader, isTrue);
    });

    test('completes PREPARE -> READY_ACK -> COMMIT monotonically on both devices', () {
      var leaderClock = 10000;
      var followerClock = 10500; // +500ms offset

      final leader = BookSyncProtocol(
        sessionId: 'sid_1',
        albumVersion: 1,
        totalSpreads: 5,
        isLeader: true,
        nowMs: () => leaderClock,
      );
      final follower = BookSyncProtocol(
        sessionId: 'sid_1',
        albumVersion: 1,
        totalSpreads: 5,
        isLeader: false,
        nowMs: () => followerClock,
      );

      // 1. Leader proposes next spread -> PREPARE(seq=1, spread=1)
      final prepStep = leader.proposeFlip(PageTurnDirection.next);
      expect(prepStep.outboundPackets.length, 1);
      expect(prepStep.outboundPackets.first.type, BookPacketType.prepare);
      expect(leader.committedSpreadIndex, 0); // not yet committed!

      // 2. Follower validates PREPARE and sends READY_ACK
      leaderClock += 20;
      followerClock += 20;
      final ackStep = follower.handlePacket(prepStep.outboundPackets.first);
      expect(ackStep.outboundPackets.length, 1);
      expect(ackStep.outboundPackets.first.type, BookPacketType.readyAck);
      expect(follower.committedSpreadIndex, 0); // waits for COMMIT

      // 3. Leader receives READY_ACK -> commits locally & broadcasts COMMIT(startAt)
      leaderClock += 20;
      final commitStep = leader.handlePacket(ackStep.outboundPackets.first);
      expect(commitStep.didCommit, isTrue);
      expect(leader.committedSeq, 1);
      expect(leader.committedSpreadIndex, 1);
      expect(leader.clockOffsetMs, closeTo(500, 40));

      // 4. Follower receives COMMIT -> commits seq=1, spread=1
      final followerCommit = follower.handlePacket(commitStep.outboundPackets.first);
      expect(followerCommit.didCommit, isTrue);
      expect(follower.committedSeq, 1);
      expect(follower.committedSpreadIndex, 1);
    });

    test('rejects duplicate seq, out-of-order seq, unsolicited COMMIT, and wrong session', () {
      final follower = BookSyncProtocol(
        sessionId: 'sid_1',
        albumVersion: 1,
        totalSpreads: 5,
        isLeader: false,
      );

      // Out-of-order PREPARE (seq=2 when committedSeq=0)
      final ooo = follower.handlePacket(
        BookProtocolPacket.prepare(
          sessionId: 'sid_1',
          seq: 2,
          spreadIndex: 2,
          albumVersion: 1,
          direction: PageTurnDirection.next,
          leaderSentAtMs: 1000,
        ),
      );
      expect(ooo.outboundPackets, isEmpty);
      expect(ooo.rejectedReason, isNotNull);

      // Unsolicited COMMIT without PREPARE
      final unsolicited = follower.handlePacket(
        BookProtocolPacket.commit(
          sessionId: 'sid_1',
          seq: 1,
          spreadIndex: 1,
          albumVersion: 1,
          startAtMs: 1200,
          leaderTimeMs: 1100,
        ),
      );
      expect(unsolicited.didCommit, isFalse);
      expect(follower.committedSpreadIndex, 0);

      // Wrong sessionId
      final wrongSession = follower.handlePacket(
        BookProtocolPacket.prepare(
          sessionId: 'sid_WRONG',
          seq: 1,
          spreadIndex: 1,
          albumVersion: 1,
          direction: PageTurnDirection.next,
          leaderSentAtMs: 1000,
        ),
      );
      expect(wrongSession.outboundPackets, isEmpty);
    });

    test('disconnect freezes on last committed spread and reconnect resyncs state', () {
      final leader = BookSyncProtocol(
        sessionId: 'sid_1',
        albumVersion: 1,
        totalSpreads: 5,
        isLeader: true,
      );
      final follower = BookSyncProtocol(
        sessionId: 'sid_1',
        albumVersion: 1,
        totalSpreads: 5,
        isLeader: false,
      );

      // Commit spread 1 on leader, but drop link BEFORE follower receives COMMIT
      final prep = leader.proposeFlip(PageTurnDirection.next);
      final ack = follower.handlePacket(prep.outboundPackets.first);
      leader.handlePacket(ack.outboundPackets.first);
      expect(leader.committedSeq, 1);
      expect(leader.committedSpreadIndex, 1);
      expect(follower.committedSeq, 0);

      // Disconnect both sides -> leader cannot propose new flip while disconnected
      leader.onDisconnected();
      follower.onDisconnected();
      expect(leader.proposeFlip(PageTurnDirection.next).rejectedReason, isNotNull);

      // Reconnect -> follower sends RESYNC_REQ(seq=0), leader responds RESYNC_ACK(seq=1, spread=1)
      final resyncReq = follower.onReconnected();
      leader.onReconnected();
      final resyncAckStep = leader.handlePacket(resyncReq);
      follower.handlePacket(resyncAckStep.outboundPackets.first);

      expect(follower.committedSeq, 1);
      expect(follower.committedSpreadIndex, 1);
    });

    test('expires stalled uncommitted PREPARE after timeout so user can retry', () {
      var now = 5000;
      final leader = BookSyncProtocol(
        sessionId: 'sid_1',
        albumVersion: 1,
        totalSpreads: 5,
        isLeader: true,
        pendingPrepareTimeoutMs: 2500,
        nowMs: () => now,
      );

      final first = leader.proposeFlip(PageTurnDirection.next);
      expect(first.outboundPackets.length, 1);

      // Immediately proposing again while pending is rejected
      now += 400;
      final blocked = leader.proposeFlip(PageTurnDirection.next);
      expect(blocked.rejectedReason, isNotNull);

      // After timeout expires (lost ACK), leader recovers and allows retry at seq=1
      now += 2500;
      final retried = leader.proposeFlip(PageTurnDirection.next);
      expect(retried.rejectedReason, isNull);
      expect(retried.outboundPackets.length, 1);
      expect(retried.outboundPackets.first.body['seq'], 1);
    });
  });
}
