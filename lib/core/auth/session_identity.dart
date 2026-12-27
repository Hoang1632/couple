import 'package:meta/meta.dart';

/// Ephemeral PoC participant identity used ONLY for G0 two-phone testing.
/// Explicitly NOT production authentication (Supabase Auth belongs to G1).
@immutable
class PocDeviceIdentity {
  const PocDeviceIdentity({
    required this.userId,
    required this.deviceId,
    required this.displayLabel,
    required this.coupleId,
    required this.membershipVersion,
  });

  final String userId;
  final String deviceId;
  final String displayLabel;
  final String coupleId;
  final int membershipVersion;

  PocDeviceIdentity copyWith({
    String? userId,
    String? deviceId,
    String? displayLabel,
    String? coupleId,
    int? membershipVersion,
  }) {
    return PocDeviceIdentity(
      userId: userId ?? this.userId,
      deviceId: deviceId ?? this.deviceId,
      displayLabel: displayLabel ?? this.displayLabel,
      coupleId: coupleId ?? this.coupleId,
      membershipVersion: membershipVersion ?? this.membershipVersion,
    );
  }
}
