import 'dart:async';
import 'dart:typed_data';

import 'package:album_cap_doi/core/logging/privacy_safe_logger.dart';
import 'package:album_cap_doi/core/permissions/ble_permission_service.dart';
import 'package:album_cap_doi/features/burn_album/domain/burn_album_contracts.dart';
import 'package:album_cap_doi/features/recap/domain/recap_contracts.dart';
import 'package:album_cap_doi/features/streak/domain/streak_contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearby_book/nearby_book.dart';

class _FakePlatform implements NearbyBookPlatform {
  _FakePlatform(this.status);

  BleCapabilityStatus status;
  bool requestCalled = false;

  @override
  Stream<NearbyBleEvent> get bleEvents => const Stream<NearbyBleEvent>.empty();

  @override
  Stream<MotionSampleEvent> get motionEvents =>
      const Stream<MotionSampleEvent>.empty();

  @override
  Future<BleCapabilityStatus> checkCapabilities() async => status;

  @override
  Future<BleCapabilityStatus> requestBlePermissions() async {
    requestCalled = true;
    return status;
  }

  @override
  Future<bool> connectToPeer({
    required String peerHandle,
    required String serviceUuid,
    required String charUuid,
  }) async =>
      false;

  @override
  Future<bool> requestRssi() async => false;

  @override
  Future<bool> sendPacket(Uint8List payload) async => false;

  @override
  Future<bool> startAdvertising({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      false;

  @override
  Future<bool> startMotionSensors({int samplingPeriodUs = 20000}) async => false;

  @override
  Future<bool> startScanning({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      false;

  @override
  Future<void> stopAll() async {}

  @override
  Future<void> stopBle() async {}

  @override
  Future<void> stopMotionSensors() async {}
}

void main() {
  group('BlePermissionService', () {
    test('returns safe guidance when permission denied on Android 12+', () async {
      final fake = _FakePlatform(
        const BleCapabilityStatus(
          bluetoothSupported: true,
          bluetoothEnabled: true,
          bleSupported: true,
          canScan: false,
          canAdvertise: false,
          androidSdkInt: 34,
          permissionGranted: false,
          missingPermissions: ['android.permission.BLUETOOTH_SCAN'],
        ),
      );
      final service = BlePermissionService(fake);
      final res = await service.requestForBookMode();
      expect(fake.requestCalled, isTrue);
      expect(res.canProceed, isFalse);
      expect(res.guidanceMessage, contains('Android 12+'));
    });

    test('returns safe guidance when BLE hardware is unsupported', () async {
      final fake = _FakePlatform(
        const BleCapabilityStatus(
          bluetoothSupported: false,
          bluetoothEnabled: false,
          bleSupported: false,
          canScan: false,
          canAdvertise: false,
          androidSdkInt: 33,
          permissionGranted: false,
          missingPermissions: [],
        ),
      );
      final service = BlePermissionService(fake);
      final res = await service.requestForBookMode();
      expect(fake.requestCalled, isFalse);
      expect(res.canProceed, isFalse);
      expect(res.guidanceMessage, contains('không hỗ trợ'));
    });
  });

  group('V1.1 Forward-Compatible Domain Rules (Recap, Streak, Burn)', () {
    test('RecapCalendarCalculator clamps month-end dates (Jan 31 -> Apr 30) & leap years', () {
      expect(
        RecapCalendarCalculator.addCalendarMonths(DateTime.utc(2025, 1, 31), 3),
        DateTime.utc(2025, 4, 30),
      );
      expect(
        RecapCalendarCalculator.addCalendarMonths(DateTime.utc(2024, 2, 29), 12),
        DateTime.utc(2025, 2, 28),
      );
      final milestones = RecapCalendarCalculator.buildYearMilestones(
        anniversaryDate: DateTime.utc(2025, 1, 31),
        anchorVersion: 1,
      );
      expect(milestones.map((m) => m.milestoneMonths).toList(), [3, 6, 9, 12]);
      expect(milestones[0].periodEnd, DateTime.utc(2025, 4, 30));
      expect(milestones[3].isAnnualSummaryOption, isTrue);
    });

    test('StreakCalculator opens couple streak at day 3 and breaks independently', () {
      final d1 = DateTime.utc(2026, 12, 1);
      final d2 = DateTime.utc(2026, 12, 2);
      final d3 = DateTime.utc(2026, 12, 3);
      final d4 = DateTime.utc(2026, 12, 4);

      // Day 2: couple streak still waiting (2/3), personal is 2
      final day2 = StreakCalculator.evaluate(
        userADays: {d1, d2},
        userBDays: {d1, d2},
        todayKey: d2,
      );
      expect(day2.personalCurrentDays, 2);
      expect(day2.couplePendingDays, 2);
      expect(day2.coupleCurrentDays, 0);

      // Day 3: couple streak unlocks at 3
      final day3 = StreakCalculator.evaluate(
        userADays: {d1, d2, d3},
        userBDays: {d1, d2, d3},
        todayKey: d3,
      );
      expect(day3.isCoupleStreakUnlocked, isTrue);
      expect(day3.coupleCurrentDays, 3);

      // Day 4: B misses day 4 (finished day 5 check) -> couple breaks, A keeps personal streak!
      final day5 = DateTime.utc(2026, 12, 5);
      final afterMiss = StreakCalculator.evaluate(
        userADays: {d1, d2, d3, d4, day5},
        userBDays: {d1, d2, d3, day5},
        todayKey: day5,
      );
      expect(afterMiss.personalCurrentDays, 5);
      expect(afterMiss.coupleCurrentDays, 0);
      expect(afterMiss.couplePendingDays, 1);
      expect(afterMiss.coupleLongestDays, 3);
    });

    test('BurnCommitRule requires 2 distinct active members on matching versions', () {
      final now = DateTime.utc(2026, 12, 27, 10, 0);
      final oneVoteReq = BurnRequest(
        id: 'req_1',
        albumId: 'alb_1',
        membershipVersion: 1,
        albumVersion: 1,
        status: BurnRequestStatus.pending,
        expiresAtUtc: now.add(const Duration(hours: 24)),
        createdByUserId: 'user_a',
        votes: [
          BurnVote(requestId: 'req_1', userId: 'user_a', confirmedAtUtc: now),
        ],
      );
      expect(
        BurnCommitRule.canCommitAtomically(
          request: oneVoteReq,
          currentMembershipVersion: 1,
          currentAlbumVersion: 1,
          activeMemberIds: {'user_a', 'user_b'},
          nowUtc: now,
        ),
        isFalse,
      );

      final twoDistinctReq = BurnRequest(
        id: 'req_1',
        albumId: 'alb_1',
        membershipVersion: 1,
        albumVersion: 1,
        status: BurnRequestStatus.pending,
        expiresAtUtc: now.add(const Duration(hours: 24)),
        createdByUserId: 'user_a',
        votes: [
          BurnVote(requestId: 'req_1', userId: 'user_a', confirmedAtUtc: now),
          BurnVote(requestId: 'req_1', userId: 'user_b', confirmedAtUtc: now),
        ],
      );
      expect(
        BurnCommitRule.canCommitAtomically(
          request: twoDistinctReq,
          currentMembershipVersion: 1,
          currentAlbumVersion: 1,
          activeMemberIds: {'user_a', 'user_b'},
          nowUtc: now,
        ),
        isTrue,
      );
      expect(
        BurnCommitRule.canCommitAtomically(
          request: twoDistinctReq,
          currentMembershipVersion: 2,
          currentAlbumVersion: 1,
          activeMemberIds: {'user_a', 'user_b'},
          nowUtc: now,
        ),
        isFalse,
      );
    });

    test('PrivacySafeLogger redacts sensitive tokens/GPS without mangling normal words', () {
      final logger = PrivacySafeLogger();
      logger.info('sync', 'Leader sent PREPARE (simulated_gesture)');
      logger.info('auth', 'nonce=abcd1234');
      logger.info('geo', 'lat=10.77 lng=106.70');

      expect(logger.entries[0], contains('simulated_gesture'));
      expect(logger.entries[1], contains('[redacted-sensitive-field]'));
      expect(logger.entries[2], contains('[redacted-sensitive-field]'));
    });
  });
}
