import 'package:meta/meta.dart';

/// V1.1 Pairing domain contracts (G1 milestone, kept ready in G0).
/// Invariant (PDF p.4): an active couple has at most 2 distinct active members,
/// and each account belongs to at most 1 active couple (MVP proposal).

enum CoupleState { active, dissolved }

enum InviteState { pending, accepted, expired, revoked }

@immutable
class CoupleMember {
  const CoupleMember({
    required this.coupleId,
    required this.userId,
    required this.role,
    required this.joinedAtUtc,
    this.leftAtUtc,
  });

  final String coupleId;
  final String userId;
  final String role;
  final DateTime joinedAtUtc;
  final DateTime? leftAtUtc;

  bool get isActive => leftAtUtc == null;
}

@immutable
class Couple {
  const Couple({
    required this.id,
    required this.state,
    required this.membershipVersion,
    required this.anniversaryDate,
    required this.timezoneId,
    required this.anchorVersion,
    required this.members,
  });

  final String id;
  final CoupleState state;
  final int membershipVersion;
  final DateTime anniversaryDate;
  final String timezoneId;
  final int anchorVersion;
  final List<CoupleMember> members;

  bool get satisfiesTwoMemberInvariant {
    final activeUsers =
        members.where((m) => m.isActive).map((m) => m.userId).toSet();
    return state == CoupleState.active ? activeUsers.length == 2 : true;
  }
}

@immutable
class PairInvite {
  const PairInvite({
    required this.id,
    required this.inviterId,
    this.inviteeId,
    required this.tokenHash,
    required this.expiresAtUtc,
    required this.state,
  });

  final String id;
  final String inviterId;
  final String? inviteeId;
  final String tokenHash;
  final DateTime expiresAtUtc;
  final InviteState state;
}

/// Repository interface to be implemented with Supabase/PostgreSQL in G1.
abstract class PairingRepository {
  Future<Couple?> getActiveCouple();
  Future<PairInvite> createInvite();
  Future<Couple> acceptInvite(String token);
  Future<void> leaveCouple();
}
