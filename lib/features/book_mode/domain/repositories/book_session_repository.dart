import '../entities/book_session.dart';

/// Repository contract matching V1.1 ERD `book_sessions` and `book_consents` (PDF p.9).
/// In G0, backed locally in-memory; in G3, backed by Supabase RPC `begin_book_session` & `consent_book`.
abstract class BookSessionRepository {
  Future<BookConsentTicket> createLocalConsent({
    required String sessionId,
    required String coupleId,
    required String albumId,
    required int albumVersion,
    required int membershipVersion,
    required String userId,
    required String deviceId,
    required String pairCode,
    Duration ttl,
  });

  Future<void> revokeConsent(String sessionId);
}
