import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/theme/album_theme.dart';
import '../widgets/history_sheet.dart';

/// Default Center Tab — Camera cloned 1-to-1 from the user's reference video (00:01–00:02, 00:16, 00:23):
/// - Pure black `#000000` canvas.
/// - Top bar: circular Megaphone button (`44×44`), dark capsule pill (`💛 276 ngày • ☕` / `👥 7 người bạn`),
///   circular photo avatar right.
/// - Huge squircle 1:1 viewfinder (`borderRadius: 46`) with borderless white Flash (top-left),
///   borderless white Timer (top-right), and circular frosted expand/zoom button (bottom-center).
/// - Shutter row: tilted 2-card gallery stack (left), 86px gold-ringed shutter (center),
///   clean borderless white flip-camera icon (right).
/// - Minimal centered `[thumb] Lịch sử ⌄` row right above the floating icon-only pill nav.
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
            'Cuốn album đã khép lại. Không thể thêm ảnh mới vào album chung.',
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
                                  'Ảnh chỉ lưu trong bản thử nghiệm.',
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
                        borderRadius: BorderRadius.circular(32),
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
                          labelText: 'Ghi chú',
                          hintText: 'Viết vài lời về khoảnh khắc này…',
                          filled: true,
                          fillColor: AlbumTheme.cardElevated,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Material(
                        color: AlbumTheme.cardElevated,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile(
                          value: attachGps,
                          onChanged: (v) => setSheetState(() {
                            attachGps = v;
                            locationCtrl.text = v ? 'Hải Phòng' : '';
                          }),
                          title: const Text(
                            'Thêm địa điểm (không bắt buộc)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            attachGps
                                ? 'Hiển thị: Hải Phòng (mẫu)'
                                : 'Không kèm vị trí',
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
                              ? 'Thêm vào album chung'
                              : 'Lưu riêng',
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
      final saved = widget.state.publishPhoto(
        caption: captionCtrl.text,
        locationLabel: attachGps ? locationCtrl.text : null,
      );
      if (saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Đã lưu ảnh ngày ${AlbumAppState.formatDdMmYyyy(widget.state.nowUtc, convertFromUtc: true)}',
            ),
          ),
        );
      }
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
                          'Chọn ảnh mẫu',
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
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AlbumTheme.cardElevated,
                            borderRadius: BorderRadius.circular(20),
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
      ('☕', 'Cà phê'),
      ('📚', 'Đang học'),
      ('🌙', 'Nhớ người ấy'),
      ('🎵', 'Nghe nhạc'),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Hôm nay bạn thế nào?',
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
                          colors: [Color(0x28FFB800), Color(0xF5211E1B)],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AlbumTheme.amberGold.withValues(alpha: 0.45),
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
                            'Từ ${AlbumAppState.formatDdMmYyyy(s.anniversaryDate)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFD9D4CC),
                            ),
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
                                    'Đã chọn',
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
      isScrollControlled: true,
      builder: (ctx) {
        final items = widget.state.notifications;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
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
                      'Bạn chưa có thông báo mới.',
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
    final stackFront = pool.isEmpty
        ? null
        : pool[(s.selectedCameraPhotoIdx + 1) % pool.length].assetPath;
    final stackBack = pool.length < 3
        ? stackFront
        : pool[(s.selectedCameraPhotoIdx + 2) % pool.length].assetPath;
    final activeCol = s.activeMedia;
    final latestThumb = activeCol.isNotEmpty ? activeCol.first.assetPath : null;
    final avatarAsset = s.currentUserAvatarAsset;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 94),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Bar matching video 00:01: Circular Megaphone · Dark Capsule Pill · Circular Avatar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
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
                          Icons.campaign_rounded,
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
                      onLongPress: widget.onOpenQaSheet,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AlbumTheme.control,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              s.isOfficiallyPaired
                                  ? Icons.people_alt_rounded
                                  : Icons.link_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                s.isOfficiallyPaired
                                    ? '${s.loveDaysCount} ngày · ${s.statusEmoji}'
                                    : 'Kết nối với người ấy',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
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
                      padding: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1.5,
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
          ),

          // Pending burn notice banner for partner B
          if (s.activeBurnVoteCount == 1 && !s.hasCurrentUserVotedBurn) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: InkWell(
                onTap: widget.onOpenProfile,
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2B1C1B),
                    borderRadius: BorderRadius.circular(18),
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
            ),
          ],

          const SizedBox(height: 22),

          // Giant 1:1 Squircle Viewfinder (borderRadius: 46, matching video 00:01)
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(46),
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
                    const Center(
                      child: Icon(Icons.camera_alt_outlined, size: 48),
                    ),

                  // Top-left borderless crisp Flash icon (video 00:01)
                  Positioned(
                    top: 18,
                    left: 20,
                    child: Semantics(
                      button: true,
                      label: s.flashEnabled
                          ? 'Đèn flash (thử nghiệm): Bật'
                          : 'Đèn flash (thử nghiệm): Tắt',
                      child: InkWell(
                        key: const Key('cam_flash_btn'),
                        onTap: s.toggleFlash,
                        customBorder: const CircleBorder(),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            Icons.bolt_rounded,
                            size: 28,
                            color: s.flashEnabled
                                ? AlbumTheme.amberGold
                                : Colors.white,
                            shadows: const [
                              Shadow(color: Colors.black54, blurRadius: 8),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Top-right borderless crisp Timer icon (video 00:01)
                  Positioned(
                    top: 18,
                    right: 20,
                    child: Semantics(
                      button: true,
                      label: s.timerSeconds > 0
                          ? 'Hẹn giờ: ${s.timerSeconds} giây'
                          : 'Hẹn giờ: Tắt',
                      child: InkWell(
                        key: const Key('cam_timer_btn'),
                        onTap: s.cycleTimer,
                        customBorder: const CircleBorder(),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (s.timerSeconds > 0)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Text(
                                    '${s.timerSeconds}s',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AlbumTheme.amberGold,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black87,
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Icon(
                                Icons.timer_outlined,
                                size: 26,
                                color: s.timerSeconds > 0
                                    ? AlbumTheme.amberGold
                                    : Colors.white,
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Bottom-center circular expand/zoom toggle button (video 00:01)
                  Positioned(
                    bottom: 16,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: InkWell(
                        key: const Key('cam_zoom_btn'),
                        onTap: s.cycleZoom,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.48),
                          ),
                          alignment: Alignment.center,
                          child: s.zoomLevel > 1.0
                              ? Text(
                                  '${s.zoomLevel == 1.5 ? '1.5' : s.zoomLevel.toInt()}x',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AlbumTheme.amberGold,
                                  ),
                                )
                              : const Icon(
                                  Icons.open_in_full_rounded,
                                  size: 19,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                  ),

                  // Countdown overlay when timer active
                  if (_countdownRemaining > 0)
                    Container(
                      color: Colors.black.withValues(alpha: 0.45),
                      alignment: Alignment.center,
                      child: Text(
                        '$_countdownRemaining',
                        style: const TextStyle(
                          fontSize: 74,
                          fontWeight: FontWeight.w800,
                          color: AlbumTheme.amberGold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),

          // Shutter Row: Tilted Gallery Stack · 86px Gold-Ringed Shutter · Borderless White Flip
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Tilted 2-card Gallery Stack (video 00:01)
                InkWell(
                  key: const Key('cam_gallery_btn'),
                  onTap: _openGalleryPicker,
                  borderRadius: BorderRadius.circular(16),
                  child: Semantics(
                    button: true,
                    label: 'Chọn ảnh mẫu từ thư viện',
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.rotate(
                            angle: -0.18,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                color: AlbumTheme.cardElevated,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: stackBack != null
                                  ? Image.asset(
                                      stackBack,
                                      fit: BoxFit.cover,
                                      cacheWidth: 100,
                                    )
                                  : null,
                            ),
                          ),
                          Transform.translate(
                            offset: const Offset(3, 1),
                            child: Transform.rotate(
                              angle: 0.08 * math.pi / 4,
                              child: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: AlbumTheme.card,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    width: 1.5,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: stackFront != null
                                    ? Image.asset(
                                        stackFront,
                                        fit: BoxFit.cover,
                                        cacheWidth: 120,
                                      )
                                    : const Icon(
                                        Icons.photo_library_outlined,
                                        size: 20,
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 86×86 Gold-Ringed Shutter Button (video 00:01)
                Semantics(
                  button: true,
                  label: 'Chụp ảnh',
                  child: InkWell(
                    key: const Key('cam_shutter_btn'),
                    onTap: _triggerCapture,
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 86,
                      height: 86,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AlbumTheme.amberGold,
                          width: 4.5,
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

                // Clean borderless white Flip Camera icon (video 00:01)
                InkWell(
                  key: const Key('cam_flip_btn'),
                  onTap: s.toggleFrontCamera,
                  customBorder: const CircleBorder(),
                  child: Semantics(
                    button: true,
                    label: 'Đổi góc chụp (thử nghiệm)',
                    child: const SizedBox(
                      width: 52,
                      height: 52,
                      child: Center(
                        child: Icon(
                          Icons.sync_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Centered Minimal History Row (`[thumb] Ảnh gần đây (N) ⌄`)
          Center(
            child: InkWell(
              key: const Key('camera_history_bar'),
              onTap: _openHistorySheet,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: AlbumTheme.cardElevated,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: latestThumb != null
                            ? Image.asset(
                                latestThumb,
                                fit: BoxFit.cover,
                                cacheWidth: 96,
                              )
                            : const Icon(
                                Icons.photo_outlined,
                                size: 16,
                                color: AlbumTheme.textSecondary,
                              ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Ảnh gần đây (${activeCol.length})',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: Color(0xFF9C968F),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
