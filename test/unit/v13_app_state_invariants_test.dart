import 'package:album_cap_doi/app/album_app_state.dart';
import 'package:album_cap_doi/features/album/data/repositories_impl/sample_album_repository.dart';
import 'package:album_cap_doi/features/burn_album/domain/burn_album_contracts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Album Cặp Đôi v1.3 Business Invariants (P0 & P1)', () {
    test('P0.2: leaving couple / single mode isolates personalMedia with zero shared leakage',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();

      expect(state.isOfficiallyPaired, isTrue);
      expect(state.activeMedia.length, 32);
      expect(state.reachedRecaps, isNotEmpty);

      state.leaveCouple();

      expect(state.relationshipStage, RelationshipStage.single);
      expect(state.activeMedia.length, state.personalMedia.length);
      expect(state.activeMedia.every((p) => p.albumId == 'album_personal_only'), isTrue);
      expect(state.reachedRecaps, isEmpty);
      expect(state.publicCoupleBadge, isFalse);
    });

    test('P0.3: Burn album requires 2 distinct users; 1 vote keeps album, 2nd locks & clears until QA reset',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();
      expect(state.activeMedia.length, 32);

      // Machine A confirms 2 steps -> pending 1/2, album stays intact
      state.setQaRole(QaDeviceRole.personA);
      final r1 = state.confirmBurnAfterTwoSteps();
      expect(r1, BurnRequestStatus.pending);
      expect(state.activeBurnVoteCount, 1);
      expect(state.isSharedAlbumDeleted, isFalse);
      expect(state.activeMedia.length, 32);

      // Same user A voting again cannot commit
      final r1Dup = state.confirmBurnAfterTwoSteps();
      expect(r1Dup, BurnRequestStatus.pending);
      expect(state.isSharedAlbumDeleted, isFalse);

      // Switch to Machine B -> confirms 2 steps -> commits & clears sharedMedia permanently
      state.setQaRole(QaDeviceRole.personB);
      final r2 = state.confirmBurnAfterTwoSteps();
      expect(r2, BurnRequestStatus.deleted);
      expect(state.isSharedAlbumDeleted, isTrue);
      expect(state.activeMedia, isEmpty);
      expect(state.reachedRecaps, isEmpty);

      // Only explicit QA reset restores sample fixture
      state.resetSampleDataFromQa();
      expect(state.isSharedAlbumDeleted, isFalse);
      expect(state.activeMedia.length, 32);
    });

    test('P1.5: posting 2+ photos same day increments personal streak at most +1; couple unlocks at day 3',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();

      // Seeded: A has 24,25,26 (3 days); B has 25,26 (2 days) -> couple pending 2/3
      expect(state.streakSummary.personalCurrentDays, 3);
      expect(state.streakSummary.couplePendingDays, 2);
      expect(state.streakSummary.coupleCurrentDays, 0);

      // Person A posts 2 photos on 27/12 -> personal becomes 4 (NOT 5!)
      state.publishPhoto(caption: 'Ảnh 1 sáng 27/12');
      state.publishPhoto(caption: 'Ảnh 2 chiều 27/12');
      expect(state.streakSummary.personalCurrentDays, 4);
      expect(state.streakSummary.coupleCurrentDays, 0);

      // Person B also posts on 27/12 -> couple streak unlocks at 3!
      state.qaPartnerPostToday();
      expect(state.streakSummary.coupleCurrentDays, 3);
      expect(state.streakSummary.isCoupleStreakUnlocked, isTrue);

      // Advance 2 days (skipping day 28 for B while A posts on 28 & 29) -> couple breaks, A keeps personal!
      state.advanceClockDays(1); // 28/12
      state.publishPhoto(caption: 'A giữ chuỗi 28/12');
      state.advanceClockDays(1); // 29/12
      state.publishPhoto(caption: 'A giữ chuỗi 29/12');
      expect(state.streakSummary.personalCurrentDays, 6);
      expect(state.streakSummary.coupleCurrentDays, 0);
    });

    test('P1.6: Recap recalculates on anniversary change, clamps 31/1 -> 30/4, hides banner after 72h but keeps Archive',
        () async {
      final state = AlbumAppState(albumRepository: const SampleAlbumRepository());
      await state.load();

      // Initial: anniversary 27/03/2026, today 27/12/2026 -> 9-month reminder active
      expect(state.activeReminderRecap?.period.milestoneMonths, 9);

      // Change anniversary to 7 days ago -> 9-month recap disappears immediately
      state.setAnniversaryDate(DateTime.utc(2026, 12, 20));
      expect(state.activeReminderRecap, isNull);
      expect(state.reachedRecaps, isEmpty);
      expect(state.nextUpcomingRecap?.milestoneMonths, 3);

      // Test calendar-month end clamping: 31/01 -> 30/04
      state.applyQaClampScenarioJan31ToApr30();
      expect(state.activeReminderRecap?.period.milestoneMonths, 3);
      expect(state.activeReminderRecap?.period.periodEnd, DateTime.utc(2026, 4, 30));

      // Advance 4 days (> 72h) -> reminder banner auto-hides, still archived in Kho Recap
      state.advanceClockDays(4);
      expect(state.activeReminderRecap, isNull);
      expect(state.reachedRecaps.length, 1);
      expect(state.reachedRecaps.first.period.milestoneMonths, 3);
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

      // Switch to Machine B -> accept
      state.setQaRole(QaDeviceRole.personB);
      expect(state.canCurrentRoleRespondToInvite, isTrue);
      state.acceptPairInvite();
      expect(state.relationshipStage, RelationshipStage.official);
    });
  });
}
