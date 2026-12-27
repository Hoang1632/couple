import 'package:meta/meta.dart';

/// V1.1 Burn Album contracts & pure validation rules (G5 milestone).
/// IMPORTANT FOR G0:
/// - NO real deletion or burn execution exists in G0.
/// - Server is the single authority for atomic dual-vote commit.
/// - Leaving a couple / revoking own media is independent and never blocked by partner's vote.

enum BurnRequestStatus {
  pending,
  rejected,
  canceled,
  expired,
  committed,
  deleting,
  deleted,
}

@immutable
class BurnVote {
  const BurnVote({
    required this.requestId,
    required this.userId,
    required this.confirmedAtUtc,
    this.revokedAtUtc,
  });

  final String requestId;
  final String userId;
  final DateTime confirmedAtUtc;
  final DateTime? revokedAtUtc;

  bool get isActive => revokedAtUtc == null;
}

@immutable
class BurnRequest {
  const BurnRequest({
    required this.id,
    required this.albumId,
    required this.membershipVersion,
    required this.albumVersion,
    required this.status,
    required this.expiresAtUtc,
    required this.createdByUserId,
    required this.votes,
  });

  final String id;
  final String albumId;
  final int membershipVersion;
  final int albumVersion;
  final BurnRequestStatus status;
  final DateTime expiresAtUtc;
  final String createdByUserId;
  final List<BurnVote> votes;
}

/// Pure V1.1 commit eligibility rule kept testable ahead of G5 server RPC implementation.
class BurnCommitRule {
  const BurnCommitRule._();

  static bool canCommitAtomically({
    required BurnRequest request,
    required int currentMembershipVersion,
    required int currentAlbumVersion,
    required Set<String> activeMemberIds,
    required DateTime nowUtc,
  }) {
    if (request.status != BurnRequestStatus.pending) return false;
    if (nowUtc.isAfter(request.expiresAtUtc)) return false;
    if (request.membershipVersion != currentMembershipVersion) return false;
    if (request.albumVersion != currentAlbumVersion) return false;
    if (activeMemberIds.length != 2) return false;

    final validVoters = request.votes
        .where((v) => v.requestId == request.id && v.isActive)
        .map((v) => v.userId)
        .where(activeMemberIds.contains)
        .toSet();
    return validVoters.length == 2;
  }
}

/// Repository interface to be implemented via Supabase transactional RPC in G5.
abstract class BurnAlbumRepository {
  Future<BurnRequest?> getActiveBurnRequest(String albumId);
}
