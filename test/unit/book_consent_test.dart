import 'package:album_cap_doi/features/book_mode/domain/entities/book_session.dart';
import 'package:album_cap_doi/features/book_mode/protocol/book_consent_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final baseTime = DateTime.utc(2026, 12, 27, 10, 0, 0);

  BookConsentTicket makeLocal({
    String sessionId = 'bk_album1_PAIR26',
    String coupleId = 'couple_1',
    String albumId = 'album_1',
    int albumVersion = 1,
    int membershipVersion = 1,
    String userId = 'user_a',
    String deviceId = 'device_a',
    String pairCode = 'PAIR26',
    String nonce = 'nonce_local_1',
    DateTime? expiresAt,
    DateTime? revokedAt,
  }) {
    return BookConsentTicket(
      sessionId: sessionId,
      coupleId: coupleId,
      albumId: albumId,
      albumVersion: albumVersion,
      membershipVersion: membershipVersion,
      userId: userId,
      deviceId: deviceId,
      pairCode: pairCode,
      nonce: nonce,
      consentedAtUtc: baseTime,
      expiresAtUtc: expiresAt ?? baseTime.add(const Duration(minutes: 5)),
      revokedAtUtc: revokedAt,
    );
  }

  PeerConsentAnnouncement makePeer({
    String sessionId = 'bk_album1_PAIR26',
    String coupleId = 'couple_1',
    String albumId = 'album_1',
    int albumVersion = 1,
    int membershipVersion = 1,
    String userId = 'user_b',
    String deviceId = 'device_b',
    String nonce = 'nonce_peer_1',
    DateTime? expiresAt,
    bool consented = true,
  }) {
    return PeerConsentAnnouncement(
      sessionId: sessionId,
      coupleId: coupleId,
      albumId: albumId,
      albumVersion: albumVersion,
      membershipVersion: membershipVersion,
      userId: userId,
      deviceId: deviceId,
      nonce: nonce,
      expiresAtUtcMs:
          (expiresAt ?? baseTime.add(const Duration(minutes: 5))).millisecondsSinceEpoch,
      hasActivelyConsented: consented,
    );
  }

  String proofFor(BookConsentTicket local, PeerConsentAnnouncement peer,
      {String? overridePairCode}) {
    return BookConsentValidator.computeChallengeProof(
      pairCode: overridePairCode ?? local.pairCode,
      sessionId: local.sessionId,
      coupleId: peer.coupleId,
      albumId: peer.albumId,
      albumVersion: peer.albumVersion,
      membershipVersion: peer.membershipVersion,
      challengeNonce: local.nonce,
      responderUserId: peer.userId,
      responderDeviceId: peer.deviceId,
    );
  }

  group('BookConsentValidator (P0 dual-consent & anti-spoof)', () {
    test('accepts valid two-distinct-user mutual consent with valid proof', () {
      final validator = BookConsentValidator(clock: () => baseTime.add(const Duration(seconds: 20)));
      final local = makeLocal();
      final peer = makePeer();
      final res = validator.validateMutualHandshake(
        localConsent: local,
        peer: peer,
        expectedChallengeNonce: local.nonce,
        peerProof: proofFor(local, peer),
      );
      expect(res.isValid, isTrue);
    });

    test('rejects when only one device pressed open (missing peer or local consent)', () {
      final validator = BookConsentValidator(clock: () => baseTime);
      final local = makeLocal();
      final peerNotConsented = makePeer(consented: false);

      final resPeer = validator.validateMutualHandshake(
        localConsent: local,
        peer: peerNotConsented,
        expectedChallengeNonce: local.nonce,
        peerProof: proofFor(local, peerNotConsented),
      );
      expect(resPeer.isValid, isFalse);
      expect(resPeer.rejectionReason, ConsentRejectionReason.peerConsentMissing);

      final resLocal = validator.validateMutualHandshake(
        localConsent: null,
        peer: makePeer(),
        expectedChallengeNonce: local.nonce,
        peerProof: 'anything',
      );
      expect(resLocal.isValid, isFalse);
      expect(resLocal.rejectionReason, ConsentRejectionReason.localConsentMissing);
    });

    test('rejects two devices using the same user identity', () {
      final validator = BookConsentValidator(clock: () => baseTime);
      final local = makeLocal(userId: 'user_a', deviceId: 'device_a');
      final peer = makePeer(userId: 'user_a', deviceId: 'device_b');
      final res = validator.validateMutualHandshake(
        localConsent: local,
        peer: peer,
        expectedChallengeNonce: local.nonce,
        peerProof: proofFor(local, peer),
      );
      expect(res.isValid, isFalse);
      expect(res.rejectionReason, ConsentRejectionReason.sameUserNotAllowed);
    });

    test('rejects same device identity', () {
      final validator = BookConsentValidator(clock: () => baseTime);
      final local = makeLocal(userId: 'user_a', deviceId: 'same_dev');
      final peer = makePeer(userId: 'user_b', deviceId: 'same_dev');
      final res = validator.validateMutualHandshake(
        localConsent: local,
        peer: peer,
        expectedChallengeNonce: local.nonce,
        peerProof: proofFor(local, peer),
      );
      expect(res.isValid, isFalse);
      expect(res.rejectionReason, ConsentRejectionReason.sameDeviceNotAllowed);
    });

    test('rejects wrong session, user C couple, wrong album/version, or wrong pair code', () {
      final validator = BookConsentValidator(clock: () => baseTime);
      final local = makeLocal();

      final wrongSession = makePeer(sessionId: 'bk_other');
      expect(
        validator
            .validateMutualHandshake(
              localConsent: local,
              peer: wrongSession,
              expectedChallengeNonce: local.nonce,
              peerProof: proofFor(local, wrongSession),
            )
            .rejectionReason,
        ConsentRejectionReason.sessionIdMismatch,
      );

      final userC = makePeer(coupleId: 'couple_other', userId: 'user_c');
      expect(
        validator
            .validateMutualHandshake(
              localConsent: local,
              peer: userC,
              expectedChallengeNonce: local.nonce,
              peerProof: proofFor(local, userC),
            )
            .rejectionReason,
        ConsentRejectionReason.coupleMismatch,
      );

      final wrongAlbumVer = makePeer(albumVersion: 2);
      expect(
        validator
            .validateMutualHandshake(
              localConsent: local,
              peer: wrongAlbumVer,
              expectedChallengeNonce: local.nonce,
              peerProof: proofFor(local, wrongAlbumVer),
            )
            .rejectionReason,
        ConsentRejectionReason.albumVersionMismatch,
      );

      final wrongCodePeer = makePeer(nonce: 'nonce_bad_code');
      expect(
        validator
            .validateMutualHandshake(
              localConsent: local,
              peer: wrongCodePeer,
              expectedChallengeNonce: local.nonce,
              peerProof: proofFor(local, wrongCodePeer, overridePairCode: 'WRONG9'),
            )
            .rejectionReason,
        ConsentRejectionReason.invalidChallengeProof,
      );
    });

    test('rejects expired consent, revoked consent, and replayed nonce', () {
      final expiredValidator = BookConsentValidator(
        clock: () => baseTime.add(const Duration(minutes: 6)),
      );
      final local = makeLocal();
      final peer = makePeer();
      expect(
        expiredValidator
            .validateMutualHandshake(
              localConsent: local,
              peer: peer,
              expectedChallengeNonce: local.nonce,
              peerProof: proofFor(local, peer),
            )
            .rejectionReason,
        ConsentRejectionReason.consentExpired,
      );

      final activeValidator = BookConsentValidator(clock: () => baseTime);
      final revokedLocal = makeLocal(revokedAt: baseTime);
      expect(
        activeValidator
            .validateMutualHandshake(
              localConsent: revokedLocal,
              peer: peer,
              expectedChallengeNonce: revokedLocal.nonce,
              peerProof: proofFor(revokedLocal, peer),
            )
            .rejectionReason,
        ConsentRejectionReason.consentRevoked,
      );

      // First valid handshake consumes peer nonce; second attempt with same nonce is rejected.
      final first = activeValidator.validateMutualHandshake(
        localConsent: local,
        peer: peer,
        expectedChallengeNonce: local.nonce,
        peerProof: proofFor(local, peer),
      );
      expect(first.isValid, isTrue);

      final replay = activeValidator.validateMutualHandshake(
        localConsent: local,
        peer: peer,
        expectedChallengeNonce: local.nonce,
        peerProof: proofFor(local, peer),
      );
      expect(replay.isValid, isFalse);
      expect(replay.rejectionReason, ConsentRejectionReason.nonceReplayDetected);
    });
  });
}
