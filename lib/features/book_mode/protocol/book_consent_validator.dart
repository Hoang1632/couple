import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../domain/entities/book_session.dart';

enum ConsentRejectionReason {
  localConsentMissing,
  peerConsentMissing,
  consentExpired,
  consentRevoked,
  sameUserNotAllowed,
  sameDeviceNotAllowed,
  coupleMismatch,
  albumMismatch,
  albumVersionMismatch,
  membershipVersionMismatch,
  sessionIdMismatch,
  invalidChallengeProof,
  nonceReplayDetected,
}

@immutable
class ConsentValidationResult {
  const ConsentValidationResult._({
    required this.isValid,
    this.rejectionReason,
    this.message = '',
  });

  const ConsentValidationResult.valid()
      : this._(isValid: true, message: 'Xác thực hai máy hợp lệ.');

  const ConsentValidationResult.rejected(
    ConsentRejectionReason reason,
    String message,
  ) : this._(isValid: false, rejectionReason: reason, message: message);

  final bool isValid;
  final ConsentRejectionReason? rejectionReason;
  final String message;
}

/// Peer handshake hello/challenge payload transmitted over GATT (never in BLE advertising).
@immutable
class PeerConsentAnnouncement {
  const PeerConsentAnnouncement({
    required this.sessionId,
    required this.coupleId,
    required this.albumId,
    required this.albumVersion,
    required this.membershipVersion,
    required this.userId,
    required this.deviceId,
    required this.nonce,
    required this.expiresAtUtcMs,
    required this.hasActivelyConsented,
  });

  final String sessionId;
  final String coupleId;
  final String albumId;
  final int albumVersion;
  final int membershipVersion;
  final String userId;
  final String deviceId;
  final String nonce;
  final int expiresAtUtcMs;
  final bool hasActivelyConsented;
}

/// Validates V1.1 P0 pairing & mutual consent invariants (PDF p.5 & p.13):
/// - Both A and B must have actively pressed "Mở album cùng nhau".
/// - Rejects single-sided attempt, user C / wrong couple, same user on two devices,
///   same device ID, wrong album/version, expired consent, invalid challenge proof,
///   and nonce replay.
class BookConsentValidator {
  BookConsentValidator({DateTime Function()? clock})
      : _clock = clock ?? _defaultClock;

  static DateTime _defaultClock() => DateTime.now().toUtc();

  final DateTime Function() _clock;
  final Set<String> _consumedNonces = <String>{};

  static String generateNonce([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64Url.encode(bytes);
  }

  /// Computes a challenge-response proof bound to the ephemeral pair code, session,
  /// album/version, responder identity, and the challenger's fresh nonce.
  /// The pair code itself is never sent in cleartext over BLE.
  static String computeChallengeProof({
    required String pairCode,
    required String sessionId,
    required String coupleId,
    required String albumId,
    required int albumVersion,
    required int membershipVersion,
    required String challengeNonce,
    required String responderUserId,
    required String responderDeviceId,
  }) {
    final normalizedCode = pairCode.trim().toUpperCase();
    final canonical = [
      'BOOK_V1',
      normalizedCode,
      sessionId,
      coupleId,
      albumId,
      '$albumVersion',
      '$membershipVersion',
      challengeNonce,
      responderUserId,
      responderDeviceId,
    ].join('|');
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  /// Validates mutual consent and challenge-response proof, recording the peer nonce
  /// to prevent replay attacks within this session lifecycle.
  ConsentValidationResult validateMutualHandshake({
    required BookConsentTicket? localConsent,
    required PeerConsentAnnouncement? peer,
    required String expectedChallengeNonce,
    required String peerProof,
  }) {
    final now = _clock();

    if (localConsent == null) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.localConsentMissing,
        'Bạn cần bấm "Mở album cùng nhau" trước khi ghép.',
      );
    }
    if (localConsent.revokedAtUtc != null) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.consentRevoked,
        'Yêu cầu mở album trên máy này đã bị hủy.',
      );
    }
    if (!localConsent.isActiveAt(now)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.consentExpired,
        'Đồng ý mở album trên máy này đã hết hạn. Vui lòng bấm mở lại.',
      );
    }
    if (peer == null || !peer.hasActivelyConsented) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.peerConsentMissing,
        'Người kia chưa bấm "Mở album cùng nhau".',
      );
    }
    final peerExpiresAt =
        DateTime.fromMillisecondsSinceEpoch(peer.expiresAtUtcMs, isUtc: true);
    if (now.isAfter(peerExpiresAt)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.consentExpired,
        'Đồng ý từ máy đối phương đã hết hạn.',
      );
    }
    if (peer.sessionId != localConsent.sessionId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sessionIdMismatch,
        'Sai mã phiên ghép đôi (session ID không khớp).',
      );
    }
    if (peer.coupleId != localConsent.coupleId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.coupleMismatch,
        'Thiết bị không thuộc cùng một cặp đôi hợp lệ.',
      );
    }
    if (peer.albumId != localConsent.albumId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.albumMismatch,
        'Hai máy đang mở hai album khác nhau.',
      );
    }
    if (peer.albumVersion != localConsent.albumVersion) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.albumVersionMismatch,
        'Phiên bản album giữa hai máy không khớp.',
      );
    }
    if (peer.membershipVersion != localConsent.membershipVersion) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.membershipVersionMismatch,
        'Trạng thái thành viên cặp đôi đã thay đổi.',
      );
    }
    if (peer.userId == localConsent.userId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sameUserNotAllowed,
        'Không thể ghép hai máy đang dùng cùng một tài khoản/định danh người dùng.',
      );
    }
    if (peer.deviceId == localConsent.deviceId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sameDeviceNotAllowed,
        'Không thể ghép cùng một định danh thiết bị.',
      );
    }
    if (peer.nonce.isEmpty || _consumedNonces.contains(peer.nonce)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.nonceReplayDetected,
        'Phát hiện nonce bị lặp lại (chống replay). Phiên bị từ chối.',
      );
    }

    final expectedProof = computeChallengeProof(
      pairCode: localConsent.pairCode,
      sessionId: localConsent.sessionId,
      coupleId: localConsent.coupleId,
      albumId: localConsent.albumId,
      albumVersion: localConsent.albumVersion,
      membershipVersion: localConsent.membershipVersion,
      challengeNonce: expectedChallengeNonce,
      responderUserId: peer.userId,
      responderDeviceId: peer.deviceId,
    );

    if (!_constantTimeEquals(peerProof, expectedProof)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.invalidChallengeProof,
        'Mã cặp thử hoặc chữ ký challenge-response không khớp.',
      );
    }

    _consumedNonces.add(peer.nonce);
    return const ConsentValidationResult.valid();
  }

  void clearReplayCache() => _consumedNonces.clear();

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
