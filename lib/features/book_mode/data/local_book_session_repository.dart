import '../../../core/config/app_config.dart';
import '../domain/entities/book_session.dart';
import '../domain/repositories/book_session_repository.dart';
import '../protocol/book_consent_validator.dart';

/// In-memory G0 PoC repository for local Book Mode consent tickets.
class LocalBookSessionRepository implements BookSessionRepository {
  LocalBookSessionRepository({DateTime Function()? clock})
      : _clock = clock ?? _defaultClock;

  static DateTime _defaultClock() => DateTime.now().toUtc();

  final DateTime Function() _clock;
  final Map<String, BookConsentTicket> _tickets = <String, BookConsentTicket>{};

  @override
  Future<BookConsentTicket> createLocalConsent({
    required String sessionId,
    required String coupleId,
    required String albumId,
    required int albumVersion,
    required int membershipVersion,
    required String userId,
    required String deviceId,
    required String pairCode,
    Duration ttl = AppConfig.consentTtl,
  }) async {
    final now = _clock();
    final ticket = BookConsentTicket(
      sessionId: sessionId,
      coupleId: coupleId,
      albumId: albumId,
      albumVersion: albumVersion,
      membershipVersion: membershipVersion,
      userId: userId,
      deviceId: deviceId,
      pairCode: pairCode,
      nonce: BookConsentValidator.generateNonce(),
      consentedAtUtc: now,
      expiresAtUtc: now.add(ttl),
    );
    _tickets[sessionId] = ticket;
    return ticket;
  }

  @override
  Future<void> revokeConsent(String sessionId) async {
    final existing = _tickets[sessionId];
    if (existing == null) return;
    _tickets[sessionId] = BookConsentTicket(
      sessionId: existing.sessionId,
      coupleId: existing.coupleId,
      albumId: existing.albumId,
      albumVersion: existing.albumVersion,
      membershipVersion: existing.membershipVersion,
      userId: existing.userId,
      deviceId: existing.deviceId,
      pairCode: existing.pairCode,
      nonce: existing.nonce,
      consentedAtUtc: existing.consentedAtUtc,
      expiresAtUtc: existing.expiresAtUtc,
      revokedAtUtc: _clock(),
    );
  }
}
