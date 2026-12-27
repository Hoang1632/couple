import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/i18n/vi_strings.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../../burn_album/domain/burn_album_contracts.dart';

/// Profile & Settings screen matching `album_cap_doi_v1.3.html` 1-to-1:
/// - Sticky dark header with circular `<` back button + centered `Hồ sơ & Cài đặt` + `QA · Máy A/B`.
/// - Centered 80×80 photo avatar hero (`3px solid #FFB800`) + name + `Tài khoản mô phỏng`.
/// - Clickable `Danh sách bạn bè (7)` card opening dedicated Friends Bottom Sheet
///   (own couple `.gold-card` prioritized at top + `Tất cả / Cặp đôi / Cá nhân` filters).
/// - Grouped `#1C1A18` card `Cài đặt cặp đôi & Riêng tư` (switch default OFF, `DD/MM/YYYY`, `~803 MB/năm`).
/// - Grouped `#1C1A18` card `Quản lý album chung` (independent Leave + 2-step × 2-person Burn).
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
    var filter = 'all'; // 'all' | 'couples' | 'singles'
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
                            // Priority Own Couple Gold Card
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
                                      Color(0x24FFB800),
                                      Color(0xF51C1A18),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: AlbumTheme.amberGold
                                        .withValues(alpha: 0.42),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    _overlappingPhotoAvatars(
                                      pool.length >= 2 ? pool[0].assetPath : null,
                                      pool.length >= 2 ? pool[1].assetPath : null,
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

                            // Filter header: Bạn bè khác | Tất cả / Cặp đôi / Cá nhân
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
                                      border: Border.all(
                                        color:
                                            Colors.white.withValues(alpha: 0.06),
                                      ),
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

  /// Independent 2-step confirmation flow for the currently active device role (P0.3).
  /// Cancel is ALWAYS the prominent default option on both steps.
  Future<void> _startTwoStepBurnFlow(BuildContext context) async {
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AlbumTheme.card,
        title: Text('Khép lại cuốn album? · Bước 1/2 (${state.currentUserDisplay})'),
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
        title: Text('Xác nhận lần cuối · Bước 2/2 (${state.currentUserDisplay})'),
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
              isSecondVote ? 'Đồng ý khép lại album (2/2)' : 'Gửi phiếu xác nhận (1/2)',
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
        final displayName =
            state.qaRole == QaDeviceRole.personA ? 'Bạn (Máy A)' : 'Người ấy (Máy B)';

        return Scaffold(
          backgroundColor: AlbumTheme.obsidian,
          body: SafeArea(
            child: Column(
              children: [
                // Sticky Header matching HTML (circular #22201E back button + centered title + QA)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: const BoxDecoration(
                    color: AlbumTheme.obsidian,
                    border: Border(bottom: BorderSide(color: AlbumTheme.hairline)),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        key: const Key('profile_back_btn'),
                        onTap: () => Navigator.of(context).pop(),
                        customBorder: const CircleBorder(),
                        child: Semantics(
                          button: true,
                          label: 'Quay lại',
                          child: Container(
                            width: 40,
                            height: 40,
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
                      const Expanded(
                        child: Text(
                          'Hồ sơ & Cài đặt',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: onOpenQaSheet,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AlbumTheme.control,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AlbumTheme.amberGold.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            state.qaRole == QaDeviceRole.personA
                                ? 'QA · A'
                                : 'QA · B',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AlbumTheme.amberGold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Body
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 36),
                    children: [
                      // 1. Centered 80×80 Photo Avatar Hero (matching HTML)
                      Center(
                        child: Column(
                          children: [
                            Container(
                              width: 82,
                              height: 82,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AlbumTheme.amberGold,
                                  width: 3,
                                ),
                              ),
                              child: ClipOval(
                                child: avatarAsset != null
                                    ? Image.asset(
                                        avatarAsset,
                                        fit: BoxFit.cover,
                                        cacheWidth: 200,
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
                              displayName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              state.isOfficiallyPaired
                                  ? 'Tài khoản mô phỏng • 💛 ${state.loveDaysCount} ngày'
                                  : 'Tài khoản mô phỏng • Chế độ cá nhân',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AlbumTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // 2. Clickable Friends Entry Card (ONLY inside Profile)
                      InkWell(
                        key: const Key('open_friends_sheet_btn'),
                        onTap: () => _openFriendsSheet(context),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 60),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AlbumTheme.card,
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
                                      'Danh sách bạn bè (${state.totalFriendsCount})',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'Ưu tiên cặp đôi ở trên • Có chế độ đôi cho bạn bè',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AlbumTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: AlbumTheme.amberGold,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Two-sided pairing card when not yet paired
                      if (stage != RelationshipStage.official) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AlbumTheme.card,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AlbumTheme.hairline),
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
                              const SizedBox(height: 8),
                              if (stage == RelationshipStage.single)
                                FilledButton.icon(
                                  key: const Key('profile_send_invite_btn'),
                                  onPressed: state.sendPairInvite,
                                  icon: const Icon(Icons.favorite_outline_rounded),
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
                        const SizedBox(height: 18),
                      ],

                      // 3. Grouped Card: Cài đặt cặp đôi & Riêng tư
                      const Padding(
                        padding: EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Cài đặt cặp đôi & Riêng tư',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ),
                      Material(
                        color: AlbumTheme.card,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: const BorderSide(color: AlbumTheme.hairline),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            SwitchListTile(
                              key: const Key('public_couple_badge_switch'),
                              value: state.publicCoupleBadge,
                              onChanged: state.isOfficiallyPaired
                                  ? state.setPublicCoupleBadge
                                  : null,
                              title: const Text(
                                'Hiện Chế độ đôi với bạn bè',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'Mặc định tắt • Không chia sẻ ảnh hay Recap',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AlbumTheme.textSecondary,
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                            InkWell(
                              key: const Key('profile_anniversary_btn'),
                              onTap: state.isOfficiallyPaired
                                  ? () => _pickAnniversaryDate(context)
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 15,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Ngày bắt đầu yêu',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      AlbumAppState.formatDdMmYyyy(
                                        state.anniversaryDate,
                                      ),
                                      maxLines: 1,
                                      softWrap: false,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: AlbumTheme.amberGold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(height: 1),
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 15,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Dung lượng ước tính',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      ViStrings.storageEstimateLabel,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AlbumTheme.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 4. Grouped Card: Quản lý album chung (Separate Leave vs 2-Vote Burn)
                      if (state.isOfficiallyPaired) ...[
                        const SizedBox(height: 20),
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'Quản lý album chung',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AlbumTheme.textSecondary,
                            ),
                          ),
                        ),
                        Material(
                          color: AlbumTheme.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: const BorderSide(color: AlbumTheme.hairline),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              InkWell(
                                key: const Key('profile_leave_couple_btn'),
                                onTap: () => _confirmLeaveCouple(context),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 15,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Rời cặp & Thu hồi chia sẻ',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'Độc lập',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AlbumTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              InkWell(
                                key: const Key('profile_burn_btn'),
                                onTap: state.isSharedAlbumDeleted
                                    ? null
                                    : () => _startTwoStepBurnFlow(context),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 15,
                                  ),
                                  child: Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Đốt album chung',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: AlbumTheme.danger,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        state.isSharedAlbumDeleted
                                            ? 'Đã khóa (2/2)'
                                            : state.activeBurnVoteCount == 1
                                                ? 'Đang chờ (1/2)'
                                                : 'Cần 2 người',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AlbumTheme.danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
}
