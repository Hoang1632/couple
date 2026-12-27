import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/i18n/vi_strings.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../../burn_album/domain/burn_album_contracts.dart';

/// Profile & Settings screen cloned 1-to-1 from video frames 00:17–00:22:
/// - Warm espresso-black sheet `#141210` with top drag handle & circular `<` back button.
/// - Centered 94×94 circular photo avatar with thick `#FFB800` ring + mood emojis + handle link.
/// - 4-column circular quick actions row (`7 người bạn`, `Bảng QA`, `Ngày yêu`, `Chế độ đôi`).
/// - Gold-bordered feature banner card (`💛 Album Cặp Đôi · 276 ngày >`).
/// - `Tiện ích` section (`Mới +`) with dark rounded card and gold-bordered `+ Tạo` preview.
/// - Grouped iOS-style dark settings lists (`Cài đặt cặp đôi` with gold switches,
///   `Tổng quát & Quyền riêng tư`, and `Vùng nguy hiểm` in coral red `#FF5A52`).
class ProfileSettingsScreen extends StatelessWidget {
  const ProfileSettingsScreen({
    super.key,
    required this.state,
    required this.onOpenQaSheet,
  });

  final AlbumAppState state;
  final VoidCallback onOpenQaSheet;

  Future<void> _pickAnniversaryDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: state.anniversaryDate,
      firstDate: DateTime(2015, 1, 1),
      lastDate: state.nowUtc,
      helpText: 'Chọn ngày bắt đầu yêu',
      cancelText: 'Hủy',
      confirmText: 'Lưu thay đổi',
    );
    if (picked != null) {
      state.setAnniversaryDate(picked);
    }
  }

  void _openFriendsSheet(BuildContext context) {
    var filter = 'all';
    final pool = state.cameraSamplePool;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final coupleFriends =
                state.friends.where((f) => f.isInCoupleMode).toList();
            final singleFriends =
                state.friends.where((f) => !f.isInCoupleMode).toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              maxChildSize: 0.92,
              builder: (_, scrollController) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Danh sách bạn bè (${state.totalFriendsCount})',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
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
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          children: [
                            if (state.isOfficiallyPaired) ...[
                              const Text(
                                'Hai người đang yêu nhau (Ưu tiên)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AlbumTheme.amberGold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0x28FFB800),
                                      Color(0xF5211E1B),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: AlbumTheme.amberGold
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    _overlappingPhotoAvatars(
                                      pool.length >= 2
                                          ? pool[0].assetPath
                                          : null,
                                      pool.length >= 2
                                          ? pool[1].assetPath
                                          : null,
                                      'A',
                                      'M',
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Bạn & Người ấy',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${state.loveDaysCount} ngày • ${state.publicCoupleBadge ? 'Đang hiện với bạn bè' : 'Đang ẩn chế độ đôi'}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFFD9D4CC),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Divider(height: 1),
                              const SizedBox(height: 12),
                            ],

                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  'Bạn bè khác',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _filterPill(
                                          label: 'Tất cả',
                                          active: filter == 'all',
                                          onTap: () => setSheetState(
                                              () => filter = 'all'),
                                        ),
                                        _filterPill(
                                          label: 'Cặp đôi',
                                          active: filter == 'couples',
                                          onTap: () => setSheetState(
                                              () => filter = 'couples'),
                                        ),
                                        _filterPill(
                                          label: 'Cá nhân',
                                          active: filter == 'singles',
                                          onTap: () => setSheetState(
                                              () => filter = 'singles'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            if (filter == 'all' || filter == 'couples')
                              ...coupleFriends.asMap().entries.map((entry) {
                                final i = entry.key;
                                final cf = entry.value;
                                final p1 = pool.length > (i * 2 + 2)
                                    ? pool[i * 2 + 2].assetPath
                                    : null;
                                final p2 = pool.length > (i * 2 + 3)
                                    ? pool[i * 2 + 3].assetPath
                                    : null;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AlbumTheme.cardElevated,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: AlbumTheme.amberGold
                                            .withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        _overlappingPhotoAvatars(
                                          p1,
                                          p2,
                                          cf.initials,
                                          cf.partnerInitials ?? '',
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${cf.name} & ${cf.partnerName}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              Text(
                                                cf.note ??
                                                    'Không có quyền xem album của bạn',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color:
                                                      AlbumTheme.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AlbumTheme.amberSoft,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            'Đôi • ${cf.daysTogether ?? 90}n',
                                            style: const TextStyle(
                                              fontSize: 11,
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

                            if (filter == 'all' || filter == 'singles')
                              ...singleFriends.map((sf) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AlbumTheme.control,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              Color(sf.accentColorValue),
                                          child: Text(
                                            sf.initials,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                sf.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              Text(
                                                sf.note ??
                                                    'Tách biệt hoàn toàn khỏi album chung',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color:
                                                      AlbumTheme.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Text(
                                          'Cá nhân',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: AlbumTheme.textSecondary,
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
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _filterPill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AlbumTheme.amberGold : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active ? AlbumTheme.recapInk : AlbumTheme.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _overlappingPhotoAvatars(
    String? assetA,
    String? assetB,
    String fallbackA,
    String fallbackB,
  ) {
    Widget circle(String? asset, String fb) {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AlbumTheme.amberGold, width: 2),
          color: AlbumTheme.cardElevated,
        ),
        clipBehavior: Clip.antiAlias,
        child: asset != null
            ? Image.asset(asset, fit: BoxFit.cover, cacheWidth: 96)
            : Center(
                child: Text(
                  fb,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
      );
    }

    return SizedBox(
      width: 62,
      height: 38,
      child: Stack(
        children: [
          circle(assetA, fallbackA),
          Positioned(left: 24, child: circle(assetB, fallbackB)),
        ],
      ),
    );
  }

  Future<void> _confirmLeaveCouple(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AlbumTheme.card,
        title: const Text('Rời cặp & Thu hồi chia sẻ'),
        content: const Text(
          'Thao tác này không phụ thuộc phiếu của đối phương. '
          'Khi rời cặp, bạn chuyển về album cá nhân riêng và không còn xem album chung.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy (Mặc định)'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AlbumTheme.danger),
            child: const Text('Xác nhận rời cặp'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      state.leaveCouple();
    }
  }

  Future<void> _startTwoStepBurnFlow(BuildContext context) async {
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AlbumTheme.card,
        title: Text(
          'Khép lại cuốn album? · Bước 1/2 (${state.currentUserDisplay})',
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ViStrings.burnWarningPrompt,
              style: TextStyle(fontSize: 13.5, height: 1.45),
            ),
            SizedBox(height: 10),
            Text(
              ViStrings.burnHonestLimit,
              style: TextStyle(
                fontSize: 12.5,
                color: AlbumTheme.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            key: const Key('burn_step1_cancel_btn'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy (Mặc định)'),
          ),
          TextButton(
            key: const Key('burn_step1_continue_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AlbumTheme.danger),
            child: const Text('Tiếp tục bước 2/2'),
          ),
        ],
      ),
    );
    if (step1 != true || !context.mounted) return;

    final isSecondVote =
        state.activeBurnVoteCount == 1 && !state.hasCurrentUserVotedBurn;
    final step2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AlbumTheme.card,
        title: Text(
          'Xác nhận lần cuối · Bước 2/2 (${state.currentUserDisplay})',
        ),
        content: Text(
          isSecondVote
              ? 'Người kia đã xác nhận trước đó (1/2 phiếu). Nếu bạn xác nhận lần 2 này, '
                  'yêu cầu sẽ đủ 2/2 phiếu và khóa/xóa sạch album chung ngay lập tức.'
              : 'Chỉ 1 phiếu sẽ không xóa ảnh. Bạn có thể hủy yêu cầu bất cứ lúc nào '
                  'trước khi đối phương tự xác nhận 2 bước trên máy của họ.',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          FilledButton(
            key: const Key('burn_step2_cancel_btn'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy (Mặc định)'),
          ),
          TextButton(
            key: const Key('burn_step2_confirm_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AlbumTheme.danger),
            child: Text(
              isSecondVote
                  ? 'Đồng ý khép lại album (2/2)'
                  : 'Gửi phiếu xác nhận (1/2)',
            ),
          ),
        ],
      ),
    );

    if (step2 != true || !context.mounted) return;

    final result = state.confirmBurnAfterTwoSteps();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result == BurnRequestStatus.deleted
              ? 'Đủ 2/2 phiếu xác nhận. Album chung mẫu đã bị khóa & xóa trên mọi màn hình.'
              : 'Đã ghi nhận phiếu 1/2 của ${state.currentUserDisplay}. Album vẫn nguyên vẹn chờ người kia xác nhận 2 bước.',
        ),
      ),
    );
  }

  void _showPrivacyInfo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AlbumTheme.card,
        title: const Text('Quyền riêng tư & Dữ liệu'),
        content: const Text(
          '${ViStrings.mockHeaderLabel}.\n\n'
          '• Album cá nhân và Album cặp đôi tách biệt hoàn toàn.\n'
          '• Chế độ hiển thị đôi với bạn bè mặc định TẮT.\n'
          '• Đốt album chung luôn yêu cầu 2 bước xác nhận độc lập từ cả 2 người.',
          style: TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final stage = state.relationshipStage;
        final pool = state.cameraSamplePool;
        final avatarAsset = pool.length >= 2
            ? pool[state.qaRole == QaDeviceRole.personA ? 0 : 1].assetPath
            : null;
        final roleHandle = state.qaRole == QaDeviceRole.personA
            ? 'album.capdoi/an-minh'
            : 'album.capdoi/minh-an';

        return Scaffold(
          backgroundColor: const Color(0xFF141210),
          body: SafeArea(
            child: Column(
              children: [
                // Top sheet drag handle + subtle back button (matching video 00:17)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          key: const Key('profile_back_btn'),
                          onTap: () => Navigator.of(context).pop(),
                          customBorder: const CircleBorder(),
                          child: Semantics(
                            button: true,
                            label: 'Quay lại',
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AlbumTheme.control,
                              ),
                              child: const Icon(
                                Icons.chevron_left_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Body matching video 00:17..00:22
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                    children: [
                      // 1. 94×94 Centered Gold-Ringed Avatar Hero (video 00:17)
                      Center(
                        child: Column(
                          children: [
                            Container(
                              width: 96,
                              height: 96,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AlbumTheme.amberGold,
                                  width: 3.5,
                                ),
                              ),
                              child: ClipOval(
                                child: avatarAsset != null
                                    ? Image.asset(
                                        avatarAsset,
                                        fit: BoxFit.cover,
                                        cacheWidth: 220,
                                      )
                                    : Container(
                                        color: AlbumTheme.control,
                                        alignment: Alignment.center,
                                        child: const Text('A'),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '💛 ${state.statusEmoji}',
                              style: const TextStyle(fontSize: 18),
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    roleHandle,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AlbumTheme.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.link_rounded,
                                    size: 14,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // 2. 4-Column Circular Quick Actions Row (video 00:17, 00:22)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _quickCircleAction(
                            key: const Key('open_friends_sheet_btn'),
                            icon: Icons.people_alt_rounded,
                            label: '${state.totalFriendsCount} người bạn',
                            onTap: () => _openFriendsSheet(context),
                          ),
                          _quickCircleAction(
                            key: const Key('open_qa_sheet_btn'),
                            icon: Icons.qr_code_2_rounded,
                            label: state.qaRole == QaDeviceRole.personA
                                ? 'QA · Máy A'
                                : 'QA · Máy B',
                            onTap: onOpenQaSheet,
                          ),
                          _quickCircleAction(
                            icon: Icons.calendar_today_rounded,
                            label: 'Ngày yêu',
                            onTap: state.isOfficiallyPaired
                                ? () => _pickAnniversaryDate(context)
                                : null,
                          ),
                          _quickCircleAction(
                            icon: Icons.ios_share_rounded,
                            label: 'Quyền riêng tư',
                            onTap: () => _showPrivacyInfo(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // 3. Gold-Bordered Feature Highlight Card (video 00:17)
                      InkWell(
                        onTap: state.isOfficiallyPaired
                            ? () => _pickAnniversaryDate(context)
                            : state.sendPairInvite,
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 16,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Color(0x22FFB800),
                                Color(0xFF1F1C18),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: AlbumTheme.amberGold.withValues(alpha: 0.65),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.favorite_rounded,
                                color: AlbumTheme.amberGold,
                                size: 30,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      state.isOfficiallyPaired
                                          ? 'Album cặp đôi · ${state.loveDaysCount} ngày'
                                          : 'Bắt đầu ghép đôi 2 chiều',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      state.isOfficiallyPaired
                                          ? 'Từ ${AlbumAppState.formatDdMmYyyy(state.anniversaryDate)} · Khám phá tính năng đôi'
                                          : 'Chỉ kích hoạt khi cả hai đồng ý xác nhận',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AlbumTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: AlbumTheme.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Two-sided pairing actions when not yet officially paired
                      if (stage != RelationshipStage.official) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AlbumTheme.card,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Ghép đôi 2 chiều',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (stage == RelationshipStage.single)
                                FilledButton.icon(
                                  key: const Key('profile_send_invite_btn'),
                                  onPressed: state.sendPairInvite,
                                  icon:
                                      const Icon(Icons.favorite_outline_rounded),
                                  label: const Text('Gửi lời mời ghép đôi'),
                                )
                              else if (state.canCurrentRoleRespondToInvite)
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        key: const Key(
                                            'profile_reject_invite_btn'),
                                        onPressed:
                                            state.rejectOrCancelPairInvite,
                                        child: const Text('Từ chối'),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: FilledButton(
                                        key: const Key(
                                            'profile_accept_invite_btn'),
                                        onPressed: state.acceptPairInvite,
                                        child: const Text('Chấp nhận'),
                                      ),
                                    ),
                                  ],
                                )
                              else
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Đã gửi lời mời — chờ máy kia xác nhận.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: AlbumTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: state.rejectOrCancelPairInvite,
                                      child: const Text('Hủy'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // 4. Tiện ích Section (matching video 00:17–00:18)
                      Row(
                        children: [
                          const Icon(
                            Icons.widgets_outlined,
                            size: 18,
                            color: AlbumTheme.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Tiện ích',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _openFriendsSheet(context),
                            borderRadius: BorderRadius.circular(12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Mới',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AlbumTheme.amberGold,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: AlbumTheme.amberGold,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: Color(0xFF141210),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AlbumTheme.card,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Row(
                          children: [
                            InkWell(
                              onTap: onOpenQaSheet,
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                width: 106,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AlbumTheme.cardElevated,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 54,
                                      height: 54,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AlbumTheme.amberGold,
                                          width: 2.2,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.add_rounded,
                                        color: AlbumTheme.amberGold,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Tạo',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Widget màn hình chính',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Xem ảnh mới nhất của người ấy ngay ngoài màn hình chính (dự kiến G2).',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AlbumTheme.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // 5. Grouped iOS-style Settings: Cài đặt cặp đôi (video 00:18..00:20)
                      const Padding(
                        padding: EdgeInsets.only(left: 6, bottom: 8),
                        child: Text(
                          'Cài đặt cặp đôi',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ),
                      Material(
                        color: AlbumTheme.card,
                        borderRadius: BorderRadius.circular(22),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            SwitchListTile(
                              key: const Key('public_couple_badge_switch'),
                              secondary: const Icon(
                                Icons.favorite_rounded,
                                color: AlbumTheme.amberGold,
                                size: 22,
                              ),
                              value: state.publicCoupleBadge,
                              onChanged: state.isOfficiallyPaired
                                  ? state.setPublicCoupleBadge
                                  : null,
                              title: const Text(
                                'Hiện Chế độ đôi với bạn bè',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Divider(height: 1, indent: 52),
                            SwitchListTile(
                              secondary: const Icon(
                                Icons.local_fire_department_rounded,
                                color: AlbumTheme.amberGold,
                                size: 22,
                              ),
                              value: state.streakReminderEnabled,
                              onChanged: state.setStreakReminderEnabled,
                              title: const Text(
                                'Nhắc giữ chuỗi mỗi ngày',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Divider(height: 1, indent: 52),
                            _settingsRow(
                              key: const Key('profile_anniversary_btn'),
                              icon: Icons.cake_outlined,
                              label: 'Ngày bắt đầu yêu',
                              trailingText: AlbumAppState.formatDdMmYyyy(
                                state.anniversaryDate,
                              ),
                              trailingColor: AlbumTheme.amberGold,
                              onTap: state.isOfficiallyPaired
                                  ? () => _pickAnniversaryDate(context)
                                  : null,
                            ),
                            const Divider(height: 1, indent: 52),
                            _settingsRow(
                              icon: Icons.cloud_outlined,
                              label: 'Dung lượng ước tính',
                              trailingText: ViStrings.storageEstimateLabel,
                              showChevron: false,
                              onTap: null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // 6. Grouped Settings: Tổng quát (video 00:19..00:20)
                      const Padding(
                        padding: EdgeInsets.only(left: 6, bottom: 8),
                        child: Text(
                          'Tổng quát',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ),
                      Material(
                        color: AlbumTheme.card,
                        borderRadius: BorderRadius.circular(22),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            _settingsRow(
                              icon: Icons.tune_rounded,
                              label: 'Bảng điều khiển QA (Máy A / B)',
                              trailingText: state.qaRole == QaDeviceRole.personA
                                  ? 'Máy A'
                                  : 'Máy B',
                              trailingColor: AlbumTheme.amberGold,
                              onTap: onOpenQaSheet,
                            ),
                            const Divider(height: 1, indent: 52),
                            _settingsRow(
                              icon: Icons.privacy_tip_outlined,
                              label: 'Quyền riêng tư và dữ liệu',
                              onTap: () => _showPrivacyInfo(context),
                            ),
                          ],
                        ),
                      ),

                      // 7. Vùng nguy hiểm (matching video 00:21!)
                      if (state.isOfficiallyPaired) ...[
                        const SizedBox(height: 22),
                        const Padding(
                          padding: EdgeInsets.only(left: 6, bottom: 8),
                          child: Text(
                            'Vùng nguy hiểm',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AlbumTheme.textSecondary,
                            ),
                          ),
                        ),
                        Material(
                          color: AlbumTheme.card,
                          borderRadius: BorderRadius.circular(22),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              _settingsRow(
                                key: const Key('profile_leave_couple_btn'),
                                icon: Icons.logout_rounded,
                                label: 'Rời cặp & Thu hồi chia sẻ',
                                trailingText: 'Độc lập',
                                onTap: () => _confirmLeaveCouple(context),
                              ),
                              const Divider(height: 1, indent: 52),
                              _settingsRow(
                                key: const Key('profile_burn_btn'),
                                icon: Icons.delete_forever_outlined,
                                iconColor: AlbumTheme.danger,
                                label: 'Đốt album chung',
                                labelColor: AlbumTheme.danger,
                                trailingText: state.isSharedAlbumDeleted
                                    ? 'Đã khóa (2/2)'
                                    : state.activeBurnVoteCount == 1
                                        ? 'Đang chờ (1/2)'
                                        : 'Cần 2 người',
                                trailingColor: AlbumTheme.danger,
                                onTap: state.isSharedAlbumDeleted
                                    ? null
                                    : () => _startTwoStepBurnFlow(context),
                              ),
                              if (!state.isSharedAlbumDeleted &&
                                  state.activeBurnVoteCount == 1) ...[
                                const Divider(height: 1),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      key: const Key('profile_cancel_burn_btn'),
                                      onPressed: state.cancelOrRejectBurnRequest,
                                      child: const Text('Hủy yêu cầu đốt album'),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _quickCircleAction({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AlbumTheme.control,
              ),
              child: Icon(
                icon,
                color: onTap != null ? Colors.white : AlbumTheme.textMuted,
                size: 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AlbumTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsRow({
    Key? key,
    required IconData icon,
    required String label,
    Color? iconColor,
    Color? labelColor,
    String? trailingText,
    Color? trailingColor,
    bool showChevron = true,
    VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: iconColor ?? Colors.white,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: labelColor ?? Colors.white,
                ),
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  trailingText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: trailingColor ?? AlbumTheme.textSecondary,
                  ),
                ),
              ),
            ],
            if (showChevron) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AlbumTheme.textMuted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
