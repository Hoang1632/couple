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
  manifestMismatch,
  sameSideNotAllowed,
  peerIdentityChanged,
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
      : this._(isValid: true, message: 'Hai máy đã kết nối thử thành công.');

  const ConsentValidationResult.rejected(
    ConsentRejectionReason reason,
    String message,
  ) : this._(isValid: false, rejectionReason: reason, message: message);

  final bool isValid;
  final ConsentRejectionReason? rejectionReason;
  final String message;
}

/// Peer handshake hello/challenge payload transmitted over GATT (never in BLE advertising).
/// Never carries the raw pair code.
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
    this.manifestHash,
    this.photoCount,
    this.pageSide,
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
  final String? manifestHash;
  final int? photoCount;
  final String? pageSide;
}

/// Validates V1.1 P0 pairing & mutual consent invariants:
/// - Both people must have actively pressed "Mở album cùng nhau".
/// - Rejects single-sided attempt, wrong couple, same account on two devices,
///   same device ID, wrong album/version, mismatched manifest/order, same page side,
///   peer substitution on reconnect, expired consent, invalid proof, and nonce replay.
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

  /// Generates a random opaque session ID completely independent of the pair code.
  static String generateRandomSessionId([Random? random]) {
    final rng = random ?? Random.secure();
    final hex = List<String>.generate(
      12,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return 'sess_$hex';
  }

  /// Computes a challenge-response proof bound to the ephemeral pair code, opaque session,
  /// album/version, optional manifest hash, responder identity, and fresh challenger nonce.
  /// The pair code itself is never serialized into wire packets or session IDs.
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
    String manifestHash = '',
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
      manifestHash,
      challengeNonce,
      responderUserId,
      responderDeviceId,
    ].join('|');
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  /// Validates mutual consent, manifest agreement, opposite side, peer binding,
  /// and challenge-response proof, recording the peer nonce against replay.
  ConsentValidationResult validateMutualHandshake({
    required BookConsentTicket? localConsent,
    required PeerConsentAnnouncement? peer,
    required String expectedChallengeNonce,
    required String peerProof,
    String? expectedManifestHash,
    String? localPageSide,
    String? expectedPeerUserId,
    String? expectedPeerDeviceId,
  }) {
    final now = _clock();

    if (localConsent == null) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.localConsentMissing,
        'Bạn cần bấm "Mở album cùng nhau" trước khi kết nối.',
      );
    }
    if (localConsent.revokedAtUtc != null) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.consentRevoked,
        'Yêu cầu mở album trên máy này đã được hủy.',
      );
    }
    if (!localConsent.isActiveAt(now)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.consentExpired,
        'Yêu cầu mở album đã hết hạn. Hãy bấm mở lại nhé.',
      );
    }
    if (peer == null || !peer.hasActivelyConsented) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.peerConsentMissing,
        'Người ấy chưa bấm "Mở album cùng nhau".',
      );
    }
    final peerExpiresAt =
        DateTime.fromMillisecondsSinceEpoch(peer.expiresAtUtcMs, isUtc: true);
    if (now.isAfter(peerExpiresAt)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.consentExpired,
        'Yêu cầu mở album từ máy kia đã hết hạn. Hãy thử lại.',
      );
    }
    if (peer.sessionId != localConsent.sessionId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sessionIdMismatch,
        'Hai máy chưa ở cùng một lượt kết nối. Hãy thử kết nối lại.',
      );
    }
    if (peer.coupleId != localConsent.coupleId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.coupleMismatch,
        'Hai máy chưa thuộc cùng một kết nối cặp đôi.',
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
        'Album trên hai máy chưa cùng bản cập nhật. Hãy mở lại để đồng bộ.',
      );
    }
    if (peer.membershipVersion != localConsent.membershipVersion) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.membershipVersionMismatch,
        'Trạng thái kết nối của hai bạn đã thay đổi.',
      );
    }
    if (peer.userId == localConsent.userId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sameUserNotAllowed,
        'Cần hai tài khoản khác nhau trên hai máy để mở cuốn album.',
      );
    }
    if (peer.deviceId == localConsent.deviceId) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sameDeviceNotAllowed,
        'Cần hai điện thoại riêng biệt để mở cuốn album.',
      );
    }
    if ((expectedPeerUserId != null && peer.userId != expectedPeerUserId) ||
        (expectedPeerDeviceId != null &&
            peer.deviceId != expectedPeerDeviceId)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.peerIdentityChanged,
        'Thiết bị vừa kết nối lại không khớp với máy đã ghép trước đó.',
      );
    }
    if (expectedManifestHash != null &&
        expectedManifestHash.isNotEmpty &&
        peer.manifestHash != expectedManifestHash) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.manifestMismatch,
        'Hai máy đang chọn danh sách ảnh khác nhau. Hãy chọn cùng số ảnh và thử lại.',
      );
    }
    if (localPageSide != null &&
        peer.pageSide != null &&
        peer.pageSide == localPageSide) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.sameSideNotAllowed,
        'Hai máy đang chọn cùng một phía trang. Hãy chọn một máy Trang trái, máy còn lại Trang phải.',
      );
    }
    if (peer.nonce.isEmpty || _consumedNonces.contains(peer.nonce)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.nonceReplayDetected,
        'Yêu cầu kết nối không hợp lệ hoặc đã được dùng trước đó.',
      );
    }

    final expectedProof = computeChallengeProof(
      pairCode: localConsent.pairCode,
      sessionId: localConsent.sessionId,
      coupleId: localConsent.coupleId,
      albumId: localConsent.albumId,
      albumVersion: localConsent.albumVersion,
      membershipVersion: localConsent.membershipVersion,
      manifestHash: expectedManifestHash ?? '',
      challengeNonce: expectedChallengeNonce,
      responderUserId: peer.userId,
      responderDeviceId: peer.deviceId,
    );

    if (!_constantTimeEquals(peerProof, expectedProof)) {
      return const ConsentValidationResult.rejected(
        ConsentRejectionReason.invalidChallengeProof,
        'Mã ghép thử giữa hai máy chưa khớp. Hãy kiểm tra lại mã và thử lại.',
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
