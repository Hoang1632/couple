import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/theme/album_theme.dart';
import '../widgets/history_sheet.dart';

/// Default Center Tab — Camera matching `album_cap_doi_v1.3.html` 1-to-1:
/// - Top bar: circular Bell, compact `💛 X ngày • ☕` pill, photo avatar with `#FFB800` border.
/// - Clean `1:1` rounded-[38] viewfinder with circular Flash (top-left), Timer (top-right),
///   and compact `1x / 2x` pill (bottom-center).
/// - Shutter row: rounded-square photo thumbnail picker (left), 80px gold-ringed shutter (center),
///   circular flip camera button (right).
/// - Clean centered `Lịch sử (N)` button with latest thumbnail right above the floating pill nav.
class CameraTabScreen extends StatefulWidget {
  const CameraTabScreen({
    super.key,
    required this.state,
    required this.onOpenProfile,
    required this.onOpenQaSheet,
    required this.onGoBookTab,
  });

  final AlbumAppState state;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenQaSheet;
  final VoidCallback onGoBookTab;

  @override
  State<CameraTabScreen> createState() => _CameraTabScreenState();
}

class _CameraTabScreenState extends State<CameraTabScreen> {
  Timer? _countdownTimer;
  int _countdownRemaining = 0;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _triggerCapture() {
    if (_countdownRemaining > 0) return;
    if (widget.state.isOfficiallyPaired && widget.state.isSharedAlbumDeleted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Album chung đã khép lại. Dùng nút Khôi phục dữ liệu mẫu ở Bảng QA để thử lại.',
          ),
        ),
      );
      return;
    }

    if (widget.state.timerSeconds > 0) {
      setState(() => _countdownRemaining = widget.state.timerSeconds);
      _countdownTimer?.cancel();
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_countdownRemaining <= 1) {
          timer.cancel();
          setState(() => _countdownRemaining = 0);
          _openComposeSheet();
        } else {
          setState(() => _countdownRemaining--);
        }
      });
    } else {
      _openComposeSheet();
    }
  }

  Future<void> _openComposeSheet() async {
    final preview = widget.state.selectedCameraPhoto;
    if (preview == null || !mounted) return;
    final captionCtrl = TextEditingController();
    final locationCtrl = TextEditingController();
    var attachGps = false;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  20 + MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Xem trước ảnh',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: AlbumTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Lưu mô phỏng cục bộ (chưa tải lên máy chủ)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Đóng',
                            onPressed: () => Navigator.of(ctx).pop(false),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Image.asset(
                            preview.assetPath,
                            fit: BoxFit.cover,
                            cacheWidth: 720,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('camera_caption_input'),
                        controller: captionCtrl,
                        maxLength: 100,
                        decoration: InputDecoration(
                          labelText: 'Ghi chú ngắn',
                          hintText: 'Viết vài chữ cho khoảnh khắc này...',
                          filled: true,
                          fillColor: AlbumTheme.cardElevated,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Material(
                        color: AlbumTheme.cardElevated,
                        borderRadius: BorderRadius.circular(14),
                        child: SwitchListTile(
                          value: attachGps,
                          onChanged: (v) => setSheetState(() {
                            attachGps = v;
                            locationCtrl.text = v ? 'Hải Phòng' : '';
                          }),
                          title: const Text(
                            'Gắn địa điểm (tùy chọn)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            attachGps
                                ? 'Hiển thị: Hải Phòng (mẫu)'
                                : 'Tắt — không đính kèm vị trí',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AlbumTheme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        key: const Key('camera_confirm_upload_btn'),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: Text(
                          widget.state.isOfficiallyPaired
                              ? 'Đăng vào Album cặp đôi'
                              : 'Lưu vào Album cá nhân',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed == true && mounted) {
      widget.state.publishPhoto(
        caption: captionCtrl.text,
        locationLabel: attachGps ? locationCtrl.text : null,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã lưu ảnh mẫu cho ngày ${AlbumAppState.formatDdMmYyyy(widget.state.nowUtc)}',
          ),
        ),
      );
    }
    captionCtrl.dispose();
    locationCtrl.dispose();
  }

  void _openGalleryPicker() {
    final pool = widget.state.cameraSamplePool;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.88,
          builder: (_, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chọn ảnh mẫu (Photo Picker)',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng thư viện',
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: GridView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.all(14),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 0.86,
                    ),
                    itemCount: pool.length,
                    itemBuilder: (_, idx) {
                      final selected = idx == widget.state.selectedCameraPhotoIdx;
                      return InkWell(
                        onTap: () {
                          widget.state.selectCameraPhotoIndex(idx);
                          Navigator.of(ctx).pop();
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AlbumTheme.cardElevated,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected
                                  ? AlbumTheme.amberGold
                                  : AlbumTheme.hairline,
                              width: selected ? 2.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Image.asset(
                                  pool[idx].assetPath,
                                  fit: BoxFit.cover,
                                  cacheWidth: 360,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  pool[idx].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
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

  void _openStatusDetailSheet() {
    final s = widget.state;
    const statuses = <(String emoji, String text)>[
      ('☕', 'Đang uống cà phê'),
      ('📚', 'Đang bận học'),
      ('🌙', 'Đang nhớ người ấy'),
      ('🎵', 'Đang nghe nhạc'),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Trạng thái bản thân',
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
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0x24FFB800), Color(0xF51C1A18)],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AlbumTheme.amberGold.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '${s.loveDaysCount} ngày bên nhau',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Từ ${AlbumAppState.formatDdMmYyyy(s.anniversaryDate)} • Đang yêu nhau',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFD9D4CC),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              widget.onOpenProfile();
                            },
                            child: const Text('Chỉnh ngày bắt đầu yêu trong Cài đặt'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    ...statuses.map((item) {
                      final active = s.statusEmoji == item.$1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () {
                            s.updateStatus(emoji: item.$1, text: item.$2);
                            setSheetState(() {});
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AlbumTheme.amberSoft
                                  : AlbumTheme.cardElevated,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: active
                                    ? AlbumTheme.amberGold
                                    : AlbumTheme.hairline,
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(item.$1, style: const TextStyle(fontSize: 18)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    item.$2,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (active)
                                  const Text(
                                    'Đang hiện',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AlbumTheme.amberGold,
                                    ),
                                  ),
                              ],
                            ),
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
      },
    );
  }

  void _openNotificationsSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final items = widget.state.notifications;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Thông báo',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng thông báo',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Không có thông báo mới.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AlbumTheme.textSecondary),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 16),
                      itemBuilder: (_, i) => Text(
                        items[i],
                        style: const TextStyle(fontSize: 13.5, height: 1.4),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => HistorySheet(state: widget.state),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final preview = s.selectedCameraPhoto;
    final pool = s.cameraSamplePool;
    final nextPickerPhoto = pool.isEmpty
        ? null
        : pool[(s.selectedCameraPhotoIdx + 1) % pool.length];
    final activeCol = s.activeMedia;
    final latestThumb = activeCol.isNotEmpty ? activeCol.first.assetPath : null;
    final avatarAsset = pool.length >= 2
        ? pool[s.qaRole == QaDeviceRole.personA ? 0 : 1].assetPath
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 94),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top bar: Circular Bell · Compact Gold Pill · Photo Avatar with Gold Ring
          Row(
            children: [
              InkWell(
                key: const Key('camera_notifications_btn'),
                onTap: _openNotificationsSheet,
                customBorder: const CircleBorder(),
                child: Semantics(
                  button: true,
                  label: 'Thông báo',
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AlbumTheme.control,
                    ),
                    child: Badge(
                      isLabelVisible: s.activeBurnVoteCount > 0 ||
                          s.canCurrentRoleRespondToInvite,
                      backgroundColor: AlbumTheme.dangerStrong,
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Center(
                  child: InkWell(
                    key: const Key('camera_status_pill'),
                    onTap: s.isOfficiallyPaired
                        ? _openStatusDetailSheet
                        : widget.onGoBookTab,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AlbumTheme.control,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: s.isOfficiallyPaired
                              ? AlbumTheme.amberGold.withValues(alpha: 0.45)
                              : AlbumTheme.hairline,
                        ),
                      ),
                      child: s.isOfficiallyPaired
                          ? Text(
                              '💛 ${s.loveDaysCount} ngày  •  ${s.statusEmoji}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AlbumTheme.amberGold,
                              ),
                            )
                          : const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.link_rounded,
                                  size: 16,
                                  color: AlbumTheme.amberGold,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Ghép đôi',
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
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                key: const Key('open_profile_btn'),
                onTap: widget.onOpenProfile,
                customBorder: const CircleBorder(),
                child: Semantics(
                  button: true,
                  label: 'Mở Hồ sơ và Cài đặt',
                  child: Container(
                    width: 44,
                    height: 44,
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

          // Pending burn notice banner for partner B
          if (s.activeBurnVoteCount == 1 && !s.hasCurrentUserVotedBurn) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: widget.onOpenProfile,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2A1F1E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AlbumTheme.danger.withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Có yêu cầu khép lại album đang chờ bạn',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Text(
                      'Xem',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AlbumTheme.amberGold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Clean 1:1 Viewfinder (rounded-[38]) matching album_cap_doi_v1.3.html
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: AlbumTheme.hairline),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (preview != null)
                    Transform.scale(
                      scale: s.zoomLevel,
                      child: Transform.flip(
                        flipX: s.isFrontCamera,
                        child: Image.asset(
                          preview.assetPath,
                          fit: BoxFit.cover,
                          cacheWidth: 960,
                        ),
                      ),
                    )
                  else
                    const Center(child: Icon(Icons.camera_alt_outlined, size: 48)),

                  // Top-left circular Flash button
                  Positioned(
                    top: 14,
                    left: 14,
                    child: _circleCamOverlayBtn(
                      key: const Key('cam_flash_btn'),
                      icon: Icons.bolt_rounded,
                      active: s.flashEnabled,
                      tooltip: 'Bật tắt đèn flash mô phỏng',
                      onTap: s.toggleFlash,
                    ),
                  ),

                  // Top-right circular Timer button
                  Positioned(
                    top: 14,
                    right: 14,
                    child: _circleCamOverlayBtn(
                      key: const Key('cam_timer_btn'),
                      icon: Icons.timer_outlined,
                      active: s.timerSeconds > 0,
                      tooltip: 'Hẹn giờ chụp mô phỏng',
                      onTap: s.cycleTimer,
                    ),
                  ),

                  // Bottom-center compact Zoom pill (`1x` / `1.5x` / `2x`)
                  Positioned(
                    bottom: 14,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: InkWell(
                        key: const Key('cam_zoom_btn'),
                        onTap: s.cycleZoom,
                        borderRadius: BorderRadius.circular(99),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${s.zoomLevel.toStringAsFixed(s.zoomLevel == 1.5 ? 1 : 0)}x',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (_countdownRemaining > 0)
                    Container(
                      color: Colors.black54,
                      alignment: Alignment.center,
                      child: Text(
                        '$_countdownRemaining',
                        style: const TextStyle(
                          fontSize: 64,
                          fontWeight: FontWeight.w800,
                          color: AlbumTheme.amberGold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 22),

          // Shutter row: Thumbnail Picker (left) · 80px Gold Shutter (center) · Flip (right)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              InkWell(
                key: const Key('cam_gallery_btn'),
                onTap: _openGalleryPicker,
                borderRadius: BorderRadius.circular(16),
                child: Semantics(
                  button: true,
                  label: 'Chọn ảnh từ thư viện mẫu',
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                        width: 2,
                      ),
                      color: AlbumTheme.control,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: nextPickerPhoto != null
                        ? Image.asset(
                            nextPickerPhoto.assetPath,
                            fit: BoxFit.cover,
                            cacheWidth: 140,
                          )
                        : const Icon(Icons.photo_library_outlined),
                  ),
                ),
              ),
              InkWell(
                key: const Key('cam_shutter_btn'),
                onTap: _triggerCapture,
                customBorder: const CircleBorder(),
                child: Semantics(
                  button: true,
                  label: 'Chụp ảnh',
                  child: Container(
                    width: 80,
                    height: 80,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AlbumTheme.amberGold,
                        width: 4,
                      ),
                    ),
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              InkWell(
                key: const Key('cam_flip_btn'),
                onTap: s.toggleFrontCamera,
                customBorder: const CircleBorder(),
                child: Semantics(
                  button: true,
                  label: 'Đổi góc chụp mẫu',
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AlbumTheme.control,
                    ),
                    child: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Centered clean History pill button (matching HTML)
          Center(
            child: InkWell(
              key: const Key('camera_history_bar'),
              onTap: _openHistorySheet,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (latestThumb != null)
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.asset(
                          latestThumb,
                          fit: BoxFit.cover,
                          cacheWidth: 80,
                        ),
                      )
                    else
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: Colors.white10,
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '0',
                          style: TextStyle(
                            fontSize: 12,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Text(
                      'Lịch sử (${activeCol.length})',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: AlbumTheme.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleCamOverlayBtn({
    required Key key,
    required IconData icon,
    required bool active,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? AlbumTheme.amberGold
                : Colors.black.withValues(alpha: 0.45),
          ),
          child: Icon(
            icon,
            size: 20,
            color: active ? const Color(0xFF141210) : Colors.white,
          ),
        ),
      ),
    );
  }
}
