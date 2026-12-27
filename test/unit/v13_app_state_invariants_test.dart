import 'package:album_cap_doi/app/album_app_state.dart';
import 'package:album_cap_doi/features/album/data/repositories_impl/sample_album_repository.dart';
import 'package:album_cap_doi/features/burn_album/domain/burn_album_contracts.dart';
import 'package:album_cap_doi/features/recap/domain/recap_contracts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Album Cặp Đôi v1.3 Business Invariants (P0 & P1)', () {
    test(
        'P0.2 & P1-08: leaving couple isolates per-user personalMedia, empties sharedMedia, and decouples camera demo catalog',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();

      expect(state.isOfficiallyPaired, isTrue);
      expect(state.activeMedia.length, 32);
      expect(state.sharedMedia.length, 32);
      expect(state.reachedRecaps, isNotEmpty);

      state.leaveCouple();

      expect(state.relationshipStage, RelationshipStage.single);
      expect(state.sharedMedia, isEmpty);
      expect(state.activeMedia.length, state.personalMedia.length);
      expect(state.activeMedia.every((p) => p.albumId == 'album_personal_a'), isTrue);
      expect(state.reachedRecaps, isEmpty);
      expect(state.publicCoupleBadge, isFalse);

      // Switching to personB in single mode shows ONLY personB's personal album (zero A<->B leak)
      state.setQaRole(QaDeviceRole.personB);
      expect(state.activeMedia.every((p) => p.albumId == 'album_personal_b'), isTrue);
      expect(state.sharedMedia, isEmpty);

      // Camera demo catalog remains non-album demo previews
      expect(state.cameraSamplePool.every((c) => c.id.startsWith('cam_demo_')), isTrue);
    });

    test(
        'P0.3 & P1-11: Burn requires 2 distinct users, blocks domain publish after burn, and rejects stale/expired 2nd vote',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();
      expect(state.activeMedia.length, 32);

      // Person A confirms 2 steps -> pending 1/2, album stays intact
      state.setQaRole(QaDeviceRole.personA);
      final r1 = state.confirmBurnAfterTwoSteps();
      expect(r1, BurnRequestStatus.pending);
      expect(state.activeBurnVoteCount, 1);
      final firstReqId = state.effectivePendingBurnRequest!.id;
      final firstAlbumVer = state.albumVersion;
      final firstMemberVer = state.membershipVersion;

      // Posting a new photo bumps albumVersion -> pending burn becomes stale (P1-11)!
      state.publishPhoto(caption: 'Ảnh mới khi đang chờ');
      expect(state.effectivePendingBurnRequest, isNull);
      expect(state.activeBurnVoteCount, 0);

      // Stale 2nd vote from B with old snapshot MUST be rejected, never silently creating a new request!
      state.setQaRole(QaDeviceRole.personB);
      final staleRes = state.confirmBurnAfterTwoSteps(
        expectedRequestId: firstReqId,
        expectedAlbumVersion: firstAlbumVer,
        expectedMembershipVersion: firstMemberVer,
        expectingSecondVote: true,
      );
      expect(staleRes, BurnRequestStatus.rejected);
      expect(state.effectivePendingBurnRequest, isNull);
      expect(state.isSharedAlbumDeleted, isFalse);

      // Fresh valid 2-person burn flow
      state.setQaRole(QaDeviceRole.personA);
      expect(state.confirmBurnAfterTwoSteps(), BurnRequestStatus.pending);
      final freshReq = state.effectivePendingBurnRequest!;

      // Advance >24h -> expires cleanly
      state.advanceClockDays(2);
      expect(state.effectivePendingBurnRequest, isNull);
      state.setQaRole(QaDeviceRole.personB);
      expect(
        state.confirmBurnAfterTwoSteps(
          expectedRequestId: freshReq.id,
          expectedAlbumVersion: freshReq.albumVersion,
          expectedMembershipVersion: freshReq.membershipVersion,
          expectingSecondVote: true,
        ),
        BurnRequestStatus.expired,
      );

      // Now complete a non-expired 2-user burn -> locks & clears sharedMedia + blocks publishPhoto!
      state.setQaRole(QaDeviceRole.personA);
      expect(state.confirmBurnAfterTwoSteps(), BurnRequestStatus.pending);
      final validReq = state.effectivePendingBurnRequest!;
      state.setQaRole(QaDeviceRole.personB);
      final r2 = state.confirmBurnAfterTwoSteps(
        expectedRequestId: validReq.id,
        expectedAlbumVersion: validReq.albumVersion,
        expectedMembershipVersion: validReq.membershipVersion,
        expectingSecondVote: true,
      );
      expect(r2, BurnRequestStatus.deleted);
      expect(state.isSharedAlbumDeleted, isTrue);
      expect(state.activeMedia, isEmpty);
      expect(state.sharedMedia, isEmpty);
      expect(state.publishPhoto(caption: 'Không được lưu sau đốt'), isNull);

      // Only explicit QA reset restores sample fixture & UI controls
      state.toggleFlash();
      state.cycleTimer();
      state.cycleZoom();
      state.resetSampleDataFromQa();
      expect(state.isSharedAlbumDeleted, isFalse);
      expect(state.activeMedia.length, 32);
      expect(state.flashEnabled, isFalse);
      expect(state.timerSeconds, 0);
      expect(state.zoomLevel, 1.0);
    });

    test(
        'P1-09: VN timezone (UTC+7) midnight boundary, same-day idempotency, and personal posts never leak into couple streak',
        () async {
      // Exact boundary: 16:59:59 UTC = 23:59:59 VN (2026-12-27), 17:00:00 UTC = 00:00:00 VN (2026-12-28)
      expect(
        AlbumAppState.formatDayKey(DateTime.utc(2026, 12, 27, 16, 59, 59)),
        '2026-12-27',
      );
      expect(
        AlbumAppState.formatDayKey(DateTime.utc(2026, 12, 27, 17, 0, 0)),
        '2026-12-28',
      );

      final state = AlbumAppState(
        albumRepository: const SampleAlbumRepository(),
        initialClockUtc: DateTime.utc(2026, 12, 27, 10, 0),
      );
      await state.load();

      // Seeded: A has 24,25,26; B has 25,26 -> couple pending 2/3
      expect(state.streakSummary.personalCurrentDays, 3);
      expect(state.streakSummary.couplePendingDays, 2);
      expect(state.streakSummary.coupleCurrentDays, 0);

      // Two photos on 27/12 increment personal at most +1
      state.publishPhoto(caption: 'Ảnh 1');
      state.publishPhoto(caption: 'Ảnh 2');
      expect(state.streakSummary.personalCurrentDays, 4);

      // Partner posts on 27/12 -> couple unlocks at day 3
      state.qaPartnerPostToday();
      expect(state.streakSummary.coupleCurrentDays, 3);
      expect(state.streakSummary.isCoupleStreakUnlocked, isTrue);

      // Leave couple -> both post privately while single -> re-pair -> single posts MUST NOT unlock couple streak!
      state.leaveCouple();
      expect(state.streakSummary.coupleCurrentDays, 0);
      state.setQaRole(QaDeviceRole.personA);
      state.publishPhoto(caption: 'Ảnh riêng A');
      state.setQaRole(QaDeviceRole.personB);
      state.publishPhoto(caption: 'Ảnh riêng B');

      state.setQaRole(QaDeviceRole.personA);
      state.sendPairInvite();
      state.setQaRole(QaDeviceRole.personB);
      state.acceptPairInvite();

      expect(state.streakSummary.coupleCurrentDays, 0);
      expect(state.streakSummary.couplePendingDays, 0);
    });

    test(
        'P1-10: Recap clamps 31/01/2027 & leap 29/02/2024 accurately, preserves injected clock, and respects VN timezone',
        () async {
      // Exact anchor clamping: 31/01/2027 -> 30/04, 31/07, 31/10, 31/01/2028
      final y2027 = RecapCalendarCalculator.buildYearMilestones(
        anniversaryDate: DateTime.utc(2027, 1, 31),
        anchorVersion: 1,
      );
      expect(y2027.map((p) => p.periodEnd).toList(), [
        DateTime.utc(2027, 4, 30),
        DateTime.utc(2027, 7, 31),
        DateTime.utc(2027, 10, 31),
        DateTime.utc(2028, 1, 31),
      ]);

      // Leap year anchor: 29/02/2024 -> 29/05, 29/08, 29/11, 28/02/2025
      final leap2024 = RecapCalendarCalculator.buildYearMilestones(
        anniversaryDate: DateTime.utc(2024, 2, 29),
        anchorVersion: 1,
      );
      expect(leap2024.map((p) => p.periodEnd).toList(), [
        DateTime.utc(2024, 5, 29),
        DateTime.utc(2024, 8, 29),
        DateTime.utc(2024, 11, 29),
        DateTime.utc(2025, 2, 28),
      ]);

      // Injected clock preserved across load() and resetSampleDataFromQa()
      final injected = DateTime.utc(2026, 12, 27, 5, 0); // 12:00 VN
      final state = AlbumAppState(
        albumRepository: const SampleAlbumRepository(),
        initialClockUtc: injected,
      );
      await state.load();
      expect(state.nowUtc, injected);
      expect(state.activeReminderRecap?.period.milestoneMonths, 9);

      // 31/01 -> 30/04 clamp scenario + 72h hide + Archive retention
      state.applyQaClampScenarioJan31ToApr30();
      expect(state.activeReminderRecap?.period.milestoneMonths, 3);
      expect(state.activeReminderRecap?.period.periodEnd, DateTime.utc(2026, 4, 30));

      state.advanceClockDays(4);
      expect(state.activeReminderRecap, isNull);
      expect(state.reachedRecaps.length, 1);

      state.resetSampleDataFromQa();
      expect(state.nowUtc, injected);
    });

    test('P1.8: pairing requires 2-sided accept and publicCoupleBadge defaults to false',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();
      expect(state.publicCoupleBadge, isFalse);

      state.leaveCouple();
      expect(state.relationshipStage, RelationshipStage.single);

      state.setQaRole(QaDeviceRole.personA);
      state.sendPairInvite();
      expect(state.relationshipStage, RelationshipStage.invitePending);
      expect(state.canCurrentRoleRespondToInvite, isFalse);

      state.setQaRole(QaDeviceRole.personB);
      expect(state.canCurrentRoleRespondToInvite, isTrue);
      state.acceptPairInvite();
      expect(state.relationshipStage, RelationshipStage.official);
    });
  });
}
