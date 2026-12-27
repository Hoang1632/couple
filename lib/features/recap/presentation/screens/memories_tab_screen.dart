import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../../album/domain/entities/album_photo.dart';
import '../widgets/recap_slideshow_dialog.dart';

/// Left Tab — Kỷ niệm cloned 1-to-1 from the user's reference video (00:03–00:12):
/// - Warm espresso dark `#12100E`, centered `Kỷ niệm` header + circular photo avatar right.
/// - Dot-matrix calendar card (`tháng 12 2026`, soft circular dots `#3F3A35` for empty days,
///   rounded-square photo tiles popping out of the matrix, cute gift box on milestone day,
///   and bottom `[+]` gold-bordered square + 4 muted rounded slots).
/// - Vibrant Magenta-Pink `REWIND` banner (`#FF62DC -> #C222D9`) with dark plum typography
///   and frosted `▶ Chơi` button opening the Recap slideshow.
/// - Dotted vertical trail connecting to minimal borderless stats row (`💛 X ảnh | 🔥 chuỗi X ngày`)
///   and previous months' dot-matrix cards below (`tháng 11`, `tháng 10`).
class MemoriesTabScreen extends StatefulWidget {
  const MemoriesTabScreen({
    super.key,
    required this.state,
    required this.onOpenProfile,
    required this.onGoCameraTab,
  });

  final AlbumAppState state;
  final VoidCallback onOpenProfile;
  final VoidCallback onGoCameraTab;

  @override
  State<MemoriesTabScreen> createState() => _MemoriesTabScreenState();
}

class _MemoriesTabScreenState extends State<MemoriesTabScreen> {
  late int _year;
  late int _month;
  late int _lastClockYear;
  late int _lastClockMonth;

  @override
  void initState() {
    super.initState();
    final localNow = widget.state.nowCoupleLocal;
    _year = localNow.year;
    _month = localNow.month;
    _lastClockYear = localNow.year;
    _lastClockMonth = localNow.month;
    widget.state.addListener(_syncMonthFromClock);
  }

  void _syncMonthFromClock() {
    final localNow = widget.state.nowCoupleLocal;
    if (localNow.year != _lastClockYear || localNow.month != _lastClockMonth) {
      _lastClockYear = localNow.year;
      _lastClockMonth = localNow.month;
      if (mounted) {
        setState(() {
          _year = localNow.year;
          _month = localNow.month;
        });
      }
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_syncMonthFromClock);
    super.dispose();
  }

  void _shiftMonth(int delta) {
    final next = DateTime.utc(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
    });
  }

  void _openRecapSlideshow(ReachedRecap recap) {
    showDialog<void>(
      context: context,
      builder: (_) => RecapSlideshowDialog(recap: recap),
    );
  }

  void _openRecapArchive() {
    final recaps = widget.state.reachedRecaps;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Xem lại kỷ niệm',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Các mốc 3, 6, 9, 12 tháng đã qua luôn được lưu tại đây để hai bạn xem lại bất cứ lúc nào.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AlbumTheme.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                if (recaps.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Chưa đến mốc kỷ niệm nào.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AlbumTheme.textSecondary),
                    ),
                  )
                else
                  ...recaps.map((recap) {
                    final range =
                        '${AlbumAppState.formatDdMmYyyy(recap.period.periodStart)} – ${AlbumAppState.formatDdMmYyyy(recap.period.periodEnd)}';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AlbumTheme.cardElevated,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AlbumTheme.hairline),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    recap.milestoneLabel,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${recap.photos.length} ảnh • $range',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AlbumTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                _openRecapSlideshow(recap);
                              },
                              child: const Text(
                                'Chơi',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AlbumTheme.amberGold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openStreakSheet() {
    final s = widget.state;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return AnimatedBuilder(
          animation: s,
          builder: (ctx, _) {
            final st = s.streakSummary;
            final coupleText = !s.isOfficiallyPaired
                ? 'Chưa kết nối'
                : st.isCoupleStreakUnlocked
                    ? '${st.coupleCurrentDays} ngày'
                    : st.couplePendingDays > 0
                        ? '${st.couplePendingDays}/3 ngày'
                        : 'Bắt đầu hôm nay';

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Giữ chuỗi',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đóng',
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AlbumTheme.cardElevated,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Chuỗi của bạn',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${st.personalCurrentDays} ngày',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    color: AlbumTheme.amberGold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Mỗi ngày lưu một ảnh là đủ.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AlbumTheme.cardElevated,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Chuỗi cặp đôi',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  coupleText,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Cả hai cùng lưu ảnh trong 3 ngày liên tiếp để bắt đầu chuỗi chung.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: AlbumTheme.cardElevated,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: SwitchListTile(
                        key: const Key('streak_reminder_switch'),
                        value: s.streakReminderEnabled,
                        onChanged: s.setStreakReminderEnabled,
                        title: const Text(
                          'Nhắc lưu kỷ niệm',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Bạn có thể tắt bất cứ lúc nào.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openDayPhotosSheet(DateTime day, List<AlbumPhoto> dayPhotos) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: dayPhotos.isEmpty ? 0.35 : 0.7,
          maxChildSize: 0.92,
          builder: (_, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ngày ${AlbumAppState.formatDdMmYyyy(day)}',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              dayPhotos.isEmpty
                                  ? 'Chưa có ảnh trong ngày này'
                                  : '${dayPhotos.length} ảnh đã đăng',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AlbumTheme.amberGold,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng danh sách ngày',
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: dayPhotos.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Ngày này chưa có khoảnh khắc nào được lưu.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AlbumTheme.textSecondary,
                              ),
                            ),
                          ),
                        )
                      : GridView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.all(14),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 0.78,
                          ),
                          itemCount: dayPhotos.length,
                          itemBuilder: (_, idx) {
                            final photo = dayPhotos[idx];
                            return Container(
                              decoration: BoxDecoration(
                                color: AlbumTheme.cardElevated,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AlbumTheme.hairline),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: Image.asset(
                                      photo.assetPath,
                                      fit: BoxFit.cover,
                                      cacheWidth: 420,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          photo.caption,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          photo.uploaderLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AlbumTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildDotMatrixMonthCard({
    required int year,
    required int month,
    required List<AlbumPhoto> allPhotos,
    required bool isPrimaryMonth,
  }) {
    final s = widget.state;
    final localToday = s.nowCoupleLocal;
    final Map<int, List<AlbumPhoto>> byDay = <int, List<AlbumPhoto>>{};
    for (final p in allPhotos) {
      final d = AlbumAppState.toCoupleDateOnly(p.capturedAtUtc);
      if (d.year == year && d.month == month) {
        byDay.putIfAbsent(d.day, () => <AlbumPhoto>[]).add(p);
      }
    }

    final firstOfMonth = DateTime.utc(year, month, 1);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final daysInMonth =
        DateTime.utc(year, month + 1, 1).subtract(const Duration(days: 1)).day;
    final totalCells = leadingBlanks + daysInMonth;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: AlbumTheme.card,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top header matching video 00:03 ("tháng 12 2026")
          Row(
            children: [
              Expanded(
                child: Text(
                  'tháng $month $year',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              if (isPrimaryMonth) ...[
                InkWell(
                  key: const Key('calendar_prev_month_btn'),
                  onTap: () => _shiftMonth(-1),
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 20,
                      color: AlbumTheme.textSecondary,
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('calendar_next_month_btn'),
                  onTap: () => _shiftMonth(1),
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AlbumTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // Dot-Matrix 7-Column Calendar Grid (video 00:03..00:12)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 6,
              mainAxisSpacing: 10,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, cellIdx) {
              if (cellIdx < leadingBlanks) {
                return const SizedBox.shrink();
              }
              final dayNum = cellIdx - leadingBlanks + 1;
              final dayPhotos = byDay[dayNum] ?? const <AlbumPhoto>[];
              final isToday = year == localToday.year &&
                  month == localToday.month &&
                  dayNum == localToday.day;
              final isMilestoneGift = isPrimaryMonth &&
                  dayPhotos.isEmpty &&
                  dayNum == s.anniversaryDate.day;

              if (dayPhotos.isNotEmpty) {
                final cover = dayPhotos.first;
                return InkWell(
                  key: Key('calendar_day_${year}_${month}_$dayNum'),
                  onTap: () => _openDayPhotosSheet(
                    DateTime.utc(year, month, dayNum),
                    dayPhotos,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: isToday
                          ? Border.all(color: AlbumTheme.amberGold, width: 2)
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          cover.assetPath,
                          fit: BoxFit.cover,
                          cacheWidth: 140,
                        ),
                        if (dayPhotos.length > 1)
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${dayPhotos.length}',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: AlbumTheme.amberGold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              if (isMilestoneGift) {
                return InkWell(
                  onTap: () => _openDayPhotosSheet(
                    DateTime.utc(year, month, dayNum),
                    dayPhotos,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: const Center(
                    child: Text('🎁', style: TextStyle(fontSize: 20)),
                  ),
                );
              }

              // Soft circular dot for empty days (exact match to video 00:03)
              return InkWell(
                onTap: () => _openDayPhotosSheet(
                  DateTime.utc(year, month, dayNum),
                  dayPhotos,
                ),
                customBorder: const CircleBorder(),
                child: Center(
                  child: Container(
                    width: isToday ? 13 : 9.5,
                    height: isToday ? 13 : 9.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isToday
                          ? AlbumTheme.amberGold
                          : AlbumTheme.dotMuted,
                    ),
                  ),
                ),
              );
            },
          ),

          // Signature bottom quick-add row on primary month card (video 00:03)
          if (isPrimaryMonth) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: InkWell(
                      key: const Key('memories_quick_add_btn'),
                      onTap: widget.onGoCameraTab,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AlbumTheme.amberGold,
                            width: 2,
                          ),
                          color: AlbumTheme.amberSoft.withValues(alpha: 0.14),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: AlbumTheme.amberGold,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),
                ...List<Widget>.generate(4, (_) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: const Color(0xFF2D2926),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const Expanded(child: SizedBox.shrink()),
                const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final photos = s.activeMedia;
    final avatarAsset = s.currentUserAvatarAsset;

    final activeReminder = s.activeReminderRecap;
    final upcoming = s.nextUpcomingRecap;
    final allRecaps = s.reachedRecaps;
    final st = s.streakSummary;

    final prev1 = DateTime.utc(_year, _month - 1, 1);
    final prev2 = DateTime.utc(_year, _month - 2, 1);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Bar: Centered "Kỷ niệm" + Circular Photo Avatar on Right (video 00:03)
          Row(
            children: [
              const SizedBox(width: 42),
              const Expanded(
                child: Text(
                  'Kỷ niệm',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              InkWell(
                onTap: widget.onOpenProfile,
                customBorder: const CircleBorder(),
                child: Semantics(
                  button: true,
                  label: 'Mở Hồ sơ',
                  child: Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(1.8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AlbumTheme.amberGold.withValues(alpha: 0.75),
                        width: 1.8,
                      ),
                    ),
                    child: ClipOval(
                      child: avatarAsset != null
                          ? Image.asset(
                              avatarAsset,
                              fit: BoxFit.cover,
                              cacheWidth: 120,
                            )
                          : Container(
                              color: AlbumTheme.control,
                              alignment: Alignment.center,
                              child: const Text('A'),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (s.isOfficiallyPaired && s.isSharedAlbumDeleted)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Column(
                children: [
                  Text(
                    'Cuốn album chung đã khép lại',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Cuốn album đã khép lại.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AlbumTheme.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // 1. Primary Dot-Matrix Month Card (video 00:03)
            _buildDotMatrixMonthCard(
              year: _year,
              month: _month,
              allPhotos: photos,
              isPrimaryMonth: true,
            ),
            const SizedBox(height: 14),

            // 2. Vibrant Magenta-Pink REWIND / RECAP Card (video 00:03, 00:06)
            if (activeReminder != null) ...[
              Container(
                key: const Key('recap_reminder_card'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AlbumTheme.recapStart,
                      AlbumTheme.recapMid,
                      AlbumTheme.recapEnd,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: AlbumTheme.recapMid.withValues(alpha: 0.42),
                      blurRadius: 26,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${activeReminder.period.milestoneMonths} tháng bên nhau · Gợi nhắc còn ${(activeReminder.hoursRemainingInReminder / 24).ceil()} ngày',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AlbumTheme.recapInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Text(
                                  '2',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    color: AlbumTheme.recapInk,
                                    height: 1.05,
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 2),
                                  child: Icon(
                                    Icons.favorite_rounded,
                                    size: 26,
                                    color: AlbumTheme.recapInk,
                                  ),
                                ),
                                Text(
                                  '${s.nowUtc.year % 100}',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    color: AlbumTheme.recapInk,
                                    height: 1.05,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      key: const Key('recap_watch_btn'),
                      onTap: () => _openRecapSlideshow(activeReminder),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Chơi',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (upcoming != null) ...[
              Container(
                key: const Key('recap_upcoming_card'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AlbumTheme.card,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Text(
                              'Kỷ niệm tiếp theo vào ${AlbumAppState.formatDdMmYyyy(upcoming.targetDate)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Mốc ${upcoming.milestoneMonths} tháng bên nhau',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AlbumTheme.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (allRecaps.isNotEmpty)
                      TextButton(
                        key: const Key('recap_archive_btn'),
                        onPressed: _openRecapArchive,
                        child: Text('Kho (${allRecaps.length})'),
                      ),
                  ],
                ),
              ),
            ],

            // Cute dotted vertical squiggle trail (video 00:03)
            const SizedBox(height: 10),
            const Center(child: _DottedSquiggleTrail()),
            const SizedBox(height: 6),

            // 3. Minimal Borderless Bottom Stats Line (`💛 32 ảnh  |  🔥 chuỗi 3 ngày`, video 00:03)
            Center(
              child: InkWell(
                key: const Key('memories_streak_bar'),
                onTap: _openStreakSheet,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('💛', style: TextStyle(fontSize: 15)),
                        const SizedBox(width: 6),
                        Text(
                          '${photos.length}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'ảnh',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Container(
                            width: 1,
                            height: 16,
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        const Text('🔥', style: TextStyle(fontSize: 15)),
                        const SizedBox(width: 5),
                        Text(
                          'chuỗi ${st.personalCurrentDays} ngày',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            if (activeReminder != null && allRecaps.isNotEmpty) ...[
              Center(
                child: TextButton(
                  key: const Key('recap_archive_btn'),
                  onPressed: _openRecapArchive,
                  child: Text(
                    'Xem lại kỷ niệm (${allRecaps.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AlbumTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            ],

            // 4. Connected Previous Month Cards below (matching video scroll 00:05..00:12)
            const Center(child: _DottedSquiggleTrail()),
            const SizedBox(height: 10),
            _buildDotMatrixMonthCard(
              year: prev1.year,
              month: prev1.month,
              allPhotos: photos,
              isPrimaryMonth: false,
            ),
            const SizedBox(height: 10),
            const Center(child: _DottedSquiggleTrail()),
            const SizedBox(height: 10),
            _buildDotMatrixMonthCard(
              year: prev2.year,
              month: prev2.month,
              allPhotos: photos,
              isPrimaryMonth: false,
            ),
          ],
        ],
      ),
    );
  }
}

class _DottedSquiggleTrail extends StatelessWidget {
  const _DottedSquiggleTrail();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: CustomPaint(painter: _TrailPainter()),
    );
  }
}

class _TrailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF423D38)
      ..style = PaintingStyle.fill;
    const pts = <Offset>[
      Offset(12, 3),
      Offset(15, 9),
      Offset(11, 15),
      Offset(15, 21),
      Offset(13, 26),
    ];
    for (final p in pts) {
      canvas.drawCircle(p, 2.0, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
