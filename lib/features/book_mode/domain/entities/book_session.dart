import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../../../album/domain/entities/album_photo.dart';
import 'book_spread.dart';
import 'book_state.dart';

/// Immutable Book Mode photo manifest (max 30 photos per session).
@immutable
class BookSessionManifest {
  const BookSessionManifest({
    required this.albumId,
    required this.albumVersion,
    required this.photos,
    required this.wasTruncatedFromSource,
    required this.sourceTotalCount,
  });

  final String albumId;
  final int albumVersion;
  final List<AlbumPhoto> photos;
  final bool wasTruncatedFromSource;
  final int sourceTotalCount;

  int get totalPhotos => photos.length;
  int get totalSpreads => BookSpread.computeTotalSpreads(photos.length);

  List<String> get mediaIds =>
      photos.map((p) => p.id).toList(growable: false);

  /// Deterministic SHA-256 fingerprint of (albumId, albumVersion, ordered mediaIds).
  /// Guarantees two devices cannot pair on mismatched counts or ordering.
  String get manifestHash {
    final canonical = <String>[
      'MANIFEST_V1',
      albumId,
      '$albumVersion',
      ...mediaIds,
    ].join('|');
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  BookSpread spreadAt(int spreadIndex) => BookSpread.at(
        manifestPhotos: photos,
        spreadIndex: spreadIndex,
      );
}

/// Active consent ticket representing a user's explicit press of "Mở album cùng nhau".
@immutable
class BookConsentTicket {
  const BookConsentTicket({
    required this.sessionId,
    required this.coupleId,
    required this.albumId,
    required this.albumVersion,
    required this.membershipVersion,
    required this.userId,
    required this.deviceId,
    required this.pairCode,
    required this.nonce,
    required this.consentedAtUtc,
    required this.expiresAtUtc,
    this.revokedAtUtc,
  });

  final String sessionId;
  final String coupleId;
  final String albumId;
  final int albumVersion;
  final int membershipVersion;
  final String userId;
  final String deviceId;
  final String pairCode;
  final String nonce;
  final DateTime consentedAtUtc;
  final DateTime expiresAtUtc;
  final DateTime? revokedAtUtc;

  bool isActiveAt(DateTime nowUtc) =>
      revokedAtUtc == null && !nowUtc.isAfter(expiresAtUtc);

  BookConsentTicket copyWith({
    String? sessionId,
    String? nonce,
    DateTime? revokedAtUtc,
  }) {
    return BookConsentTicket(
      sessionId: sessionId ?? this.sessionId,
      coupleId: coupleId,
      albumId: albumId,
      albumVersion: albumVersion,
      membershipVersion: membershipVersion,
      userId: userId,
      deviceId: deviceId,
      pairCode: pairCode,
      nonce: nonce ?? this.nonce,
      consentedAtUtc: consentedAtUtc,
      expiresAtUtc: expiresAtUtc,
      revokedAtUtc: revokedAtUtc ?? this.revokedAtUtc,
    );
  }
}

/// Snapshot emitted by [BookModeController] for UI and tests.
@immutable
class BookSessionSnapshot {
  const BookSessionSnapshot({
    required this.mode,
    required this.stage,
    required this.side,
    required this.sessionId,
    required this.manifest,
    required this.committedSpreadIndex,
    required this.committedSeq,
    required this.isLeader,
    required this.isCalibrated,
    required this.peerConnected,
    required this.lastRssiDbm,
    required this.clockOffsetMs,
    required this.statusMessage,
    this.sensorAvailable = true,
    this.errorMessage,
    this.pendingSeq,
    this.pendingSpreadIndex,
  });

  final BookSessionMode mode;
  final BookModeStage stage;
  final BookPageSide side;
  final String sessionId;
  final BookSessionManifest manifest;
  final int committedSpreadIndex;
  final int committedSeq;
  final bool isLeader;
  final bool isCalibrated;
  final bool peerConnected;
  final int? lastRssiDbm;
  final int clockOffsetMs;
  final String statusMessage;
  final bool sensorAvailable;
  final String? errorMessage;
  final int? pendingSeq;
  final int? pendingSpreadIndex;

  BookSpread get currentSpread => manifest.spreadAt(committedSpreadIndex);

  bool get canFlipByGesture =>
      stage == BookModeStage.ready &&
      isCalibrated &&
      sensorAvailable &&
      peerConnected;

  bool get canFlipManually =>
      (stage == BookModeStage.ready ||
          stage == BookModeStage.closed ||
          stage == BookModeStage.openFlipping) &&
      peerConnected;
}
