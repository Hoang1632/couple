import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../../album/domain/entities/album_photo.dart';
import '../widgets/recap_slideshow_dialog.dart';

/// Left Tab — Kỷ niệm matching `album_cap_doi_v1.3.html` 1-to-1:
/// - Centered `Kỷ niệm` header + circular photo avatar (`#FFB800` border) on right.
/// - Calendar card FIRST (`#1C1A18`, rounded-28, `< Tháng M / YYYY >`, `T2..CN`,
///   rounded-xl photo tiles with bottom `N ảnh` amber strip).
/// - Warm Amber-Terracotta Recap card (`#F5B841 -> #D97757`, dark text `#1E1410`,
///   dark `#1E1410` `Xem lại` CTA + Kho Recap archive).
/// - Dual Streak summary bar (`💛 Cá nhân: X ngày | 🔥 Chuỗi đôi: ...`) opening
///   the `Chuỗi giữ kỷ niệm` sheet with `Nhắc giữ chuỗi` toggle.
class MemoriesTabScreen extends StatefulWidget {
  const MemoriesTabScreen({
    super.key,
    required this.state,
    required this.onOpenProfile,
  });

  final AlbumAppState state;
  final VoidCallback onOpenProfile;

  @override
  State<MemoriesTabScreen> createState() => _MemoriesTabScreenState();
}

class _MemoriesTabScreenState extends State<MemoriesTabScreen> {
  late int _year;
  late int _month;

  @override
  void initState() {
    super.initState();
    _year = widget.state.nowUtc.year;
    _month = widget.state.nowUtc.month;
  }

  @override
  void didUpdateWidget(covariant MemoriesTabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep calendar synced if QA clock jumped to a different year/month scenario
    if (oldWidget.state.nowUtc.year != widget.state.nowUtc.year ||
        oldWidget.state.nowUtc.month != widget.state.nowUtc.month) {
      _year = widget.state.nowUtc.year;
      _month = widget.state.nowUtc.month;
    }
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
                        'Kho kỷ niệm đã mở',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng Kho Recap',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Các kỳ 3 / 6 / 9 / 12 tháng đã đạt luôn được lưu tại đây ngay cả sau khi thẻ gợi nhắc 72 giờ ẩn đi.',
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
                      'Chưa có mốc Recap nào được tạo.',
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
                                'Xem lại',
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
                ? 'Chưa ghép'
                : st.isCoupleStreakUnlocked
                    ? '${st.coupleCurrentDays} ngày'
                    : st.couplePendingDays > 0
                        ? 'Chờ ${st.couplePendingDays}/3'
                        : '0 ngày';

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
                            'Chuỗi giữ kỷ niệm',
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
                                Text(
                                  'Cá nhân (${s.qaRole == QaDeviceRole.personA ? 'Bạn' : 'Người ấy'})',
                                  style: const TextStyle(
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
                                  '1 ảnh/ngày là đủ',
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
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Mở sau 3 ngày cùng đăng',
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
                          'Nhắc giữ chuỗi',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Có thể tắt để không áp lực',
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

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final photos = s.activeMedia;
    final pool = s.cameraSamplePool;
    final avatarAsset = pool.length >= 2
        ? pool[s.qaRole == QaDeviceRole.personA ? 0 : 1].assetPath
        : null;

    final Map<int, List<AlbumPhoto>> byDay = <int, List<AlbumPhoto>>{};
    for (final p in photos) {
      if (p.capturedAtUtc.year == _year && p.capturedAtUtc.month == _month) {
        byDay.putIfAbsent(p.capturedAtUtc.day, () => <AlbumPhoto>[]).add(p);
      }
    }

    final firstOfMonth = DateTime.utc(_year, _month, 1);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final daysInMonth =
        DateTime.utc(_year, _month + 1, 1).subtract(const Duration(days: 1)).day;
    final totalCells = leadingBlanks + daysInMonth;

    final activeReminder = s.activeReminderRecap;
    final upcoming = s.nextUpcomingRecap;
    final allRecaps = s.reachedRecaps;
    final st = s.streakSummary;
    final coupleStreakLabel = !s.isOfficiallyPaired
        ? 'Chưa ghép đôi'
        : s.isSharedAlbumDeleted
            ? 'Album đã đóng'
            : st.isCoupleStreakUnlocked
                ? '${st.coupleCurrentDays} ngày'
                : st.couplePendingDays > 0
                    ? 'Chờ ${st.couplePendingDays}/3'
                    : 'Chưa bắt đầu';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 98),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Header: Centered "Kỷ niệm" + Circular Photo Avatar on Right
          Row(
            children: [
              const SizedBox(width: 42),
              const Expanded(
                child: Text(
                  'Kỷ niệm',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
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
                    width: 42,
                    height: 42,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AlbumTheme.amberGold, width: 2),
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
          const SizedBox(height: 14),

          if (s.isOfficiallyPaired && s.isSharedAlbumDeleted)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AlbumTheme.hairline),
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
                    'Dữ liệu mẫu của album chung đã bị khóa. Dùng Bảng QA ở góc trên để khôi phục dữ liệu mẫu nếu muốn thử lại.',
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
            // 1. Real Calendar Card FIRST (matching HTML rounded-[28px] #1C1A18)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AlbumTheme.hairline),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _calNavBtn(
                        key: const Key('calendar_prev_month_btn'),
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Tháng trước',
                        onTap: () => _shiftMonth(-1),
                      ),
                      Expanded(
                        child: Text(
                          'Tháng $_month / $_year',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      _calNavBtn(
                        key: const Key('calendar_next_month_btn'),
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'Tháng sau',
                        onTap: () => _shiftMonth(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      _WeekdayLabel('T2'),
                      _WeekdayLabel('T3'),
                      _WeekdayLabel('T4'),
                      _WeekdayLabel('T5'),
                      _WeekdayLabel('T6'),
                      _WeekdayLabel('T7'),
                      _WeekdayLabel('CN'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: totalCells,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 8,
                      childAspectRatio:
                          MediaQuery.textScalerOf(context).scale(1.0) > 1.15
                              ? 0.74
                              : 0.96,
                    ),
                    itemBuilder: (context, cellIdx) {
                      if (cellIdx < leadingBlanks) {
                        return const SizedBox.shrink();
                      }
                      final dayNum = cellIdx - leadingBlanks + 1;
                      final dayPhotos = byDay[dayNum] ?? const <AlbumPhoto>[];
                      final isToday = _year == s.nowUtc.year &&
                          _month == s.nowUtc.month &&
                          dayNum == s.nowUtc.day;

                      if (dayPhotos.isEmpty) {
                        return InkWell(
                          onTap: () => _openDayPhotosSheet(
                            DateTime.utc(_year, _month, dayNum),
                            dayPhotos,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isToday
                                  ? Colors.white.withValues(alpha: 0.15)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '$dayNum',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isToday
                                      ? Colors.white
                                      : AlbumTheme.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      final cover = dayPhotos.first;
                      return InkWell(
                        key: Key('calendar_day_${_year}_${_month}_$dayNum'),
                        onTap: () => _openDayPhotosSheet(
                          DateTime.utc(_year, _month, dayNum),
                          dayPhotos,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isToday
                                  ? Colors.white
                                  : AlbumTheme.amberGold.withValues(alpha: 0.72),
                              width: 2,
                            ),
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
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  color: Colors.black.withValues(alpha: 0.76),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 1.5,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${dayPhotos.length} ảnh',
                                      maxLines: 1,
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: AlbumTheme.amberGold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 2. Warm Amber-Terracotta Recap Card (matching .recap-warm-card in HTML)
            if (activeReminder != null) ...[
              Container(
                key: const Key('recap_reminder_card'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AlbumTheme.recapStart, AlbumTheme.recapEnd],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AlbumTheme.recapEnd.withValues(alpha: 0.36),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Còn ${(activeReminder.hoursRemainingInReminder / 24).ceil()} ngày hiển thị',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AlbumTheme.recapInk,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Kỷ niệm ${activeReminder.period.milestoneMonths} THÁNG',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AlbumTheme.recapInk,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${activeReminder.photos.length} ảnh từ ${AlbumAppState.formatDdMmYyyy(activeReminder.period.periodStart)} đến ${AlbumAppState.formatDdMmYyyy(activeReminder.period.periodEnd)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AlbumTheme.recapInk.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('recap_watch_btn'),
                      onPressed: () => _openRecapSlideshow(activeReminder),
                      style: FilledButton.styleFrom(
                        backgroundColor: AlbumTheme.recapInk,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: const Text(
                        'Xem lại',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ] else if (upcoming != null) ...[
              Container(
                key: const Key('recap_upcoming_card'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AlbumTheme.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AlbumTheme.hairline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mốc kỷ niệm tiếp theo: ${upcoming.milestoneMonths} tháng',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Tự gợi nhắc vào ${AlbumAppState.formatDdMmYyyy(upcoming.targetDate)} (hiển thị 3 ngày)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AlbumTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (allRecaps.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        key: const Key('recap_archive_btn'),
                        onPressed: _openRecapArchive,
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          foregroundColor: AlbumTheme.amberGold,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Kho (${allRecaps.length})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 3. Bottom Dual Streak Summary Bar (matching HTML bottom bar)
            InkWell(
              key: const Key('memories_streak_bar'),
              onTap: _openStreakSheet,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AlbumTheme.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AlbumTheme.hairline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '💛 Cá nhân: ${st.personalCurrentDays} ngày',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFEAE5DD),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        '|',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.2),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '🔥 Chuỗi đôi: $coupleStreakLabel',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFEAE5DD),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Subtle Kho Recap link when reminder banner is active so Archive is always 1 tap away
            if (activeReminder != null && allRecaps.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('recap_archive_btn'),
                  onPressed: _openRecapArchive,
                  icon: const Icon(Icons.auto_awesome_motion_outlined, size: 16),
                  label: Text('Kho Recap (${allRecaps.length})'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _calNavBtn({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Semantics(
        button: true,
        label: tooltip,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  const _WeekdayLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF9A958E),
        ),
      ),
    );
  }
}
