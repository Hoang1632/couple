import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

import '../../../../app/album_app_state.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/error/app_failure.dart';
import '../../../../core/logging/privacy_safe_logger.dart';
import '../../../../core/permissions/ble_permission_service.dart';
import '../../../../shared/i18n/vi_strings.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../data/local_book_session_repository.dart';
import '../../domain/entities/book_state.dart';
import '../../domain/usecases/build_book_manifest.dart';
import '../controllers/book_mode_controller.dart';
import '../screens/book_entry_sheet.dart';
import '../screens/book_reader_screen.dart';

/// Right Tab — Book Mode & Activity styled to match video frames 00:13–00:15:
/// - Warm espresso-black `#12100E`, centered header + circular photo avatar top-right.
/// - Clean `#211E1B` Book Mode launch card + sleek list rows of recent shared album moments
///   (circular photo thumbnail + bold title + muted date + preview + chevron `>`).
/// - Signature `#FFB800` circular Floating Action Button at bottom-right above the pill nav.
class BookTabScreen extends StatelessWidget {
  const BookTabScreen({
    super.key,
    required this.state,
    required this.nearbyBookPlatform,
    required this.logger,
    required this.onOpenQaSheet,
    required this.onOpenProfile,
  });

  final AlbumAppState state;
  final NearbyBookPlatform nearbyBookPlatform;
  final PrivacySafeLogger logger;
  final VoidCallback onOpenQaSheet;
  final VoidCallback onOpenProfile;

  Future<void> _openBookSession(BuildContext context) async {
    final album = state.currentSharedAlbumSnapshot;
    final qaCount = state.qaBookPhotoCountCap;

    if (qaCount == 0 || album.photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Album chưa có ảnh. Hãy thêm một khoảnh khắc trước nhé.',
          ),
        ),
      );
      return;
    }

    final config = await showModalBottomSheet<BookEntryConfig>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BookEntrySheet(
        album: album,
        defaultPhotoCount: qaCount > AppConfig.maxBookSessionPhotos
            ? AppConfig.maxBookSessionPhotos
            : qaCount,
      ),
    );
    if (config == null || !context.mounted) return;

    if (config.mode == BookSessionMode.singleDeviceSimulation &&
        !state.qaPeerBookConsent &&
        config.requireQaPeerConsent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Người ấy chưa bấm "Mở album cùng nhau". Hai bạn cùng bấm để bắt đầu nhé.',
          ),
        ),
      );
      return;
    }

    try {
      final cappedDesired =
          config.photoCount.clamp(1, AppConfig.maxBookSessionPhotos);
      final manifest = const BuildBookManifestUseCase().buildWindow(
        album: album,
        startIndex: 0,
        desiredCount: cappedDesired,
      );

      final controller = BookModeController(
        platform: nearbyBookPlatform,
        permissionService: BlePermissionService(nearbyBookPlatform),
        sessionRepository: LocalBookSessionRepository(),
        logger: logger,
        identity: config.identity,
        manifest: manifest,
        mode: config.mode,
        initialSide: config.side,
        bleRole: config.bleRole,
        pairCode: config.pairCode,
      );

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => BookReaderScreen(
            controller: controller,
            initialSimulateDisconnected: !state.qaBleConnected,
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.userMessage)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final stage = state.relationshipStage;
    final paired = state.isOfficiallyPaired;
    final deleted = state.isSharedAlbumDeleted;
    final avatarAsset = state.currentUserAvatarAsset;
    final recentMoments = state.activeMedia.take(8).toList(growable: false);

    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Centered Title + Circular Avatar (matching video 00:13)
              Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      paired ? ViStrings.tabBook : 'Kết nối với người ấy',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onOpenProfile,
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

              if (!paired)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: AlbumTheme.card,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: AlbumTheme.amberSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.favorite_outline_rounded,
                          color: AlbumTheme.amberGold,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Kết nối với người ấy',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (stage == RelationshipStage.single) ...[
                        Text(
                          'Gửi lời mời kết nối tới ${state.partnerUserName}. Khi cả hai cùng đồng ý, hai bạn sẽ mở album chung và cuốn album hai màn hình.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AlbumTheme.textSecondary,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: state.sendPairInvite,
                            child: const Text('Gửi lời mời kết nối'),
                          ),
                        ),
                      ] else if (state.canCurrentRoleRespondToInvite) ...[
                        Text(
                          '${state.partnerUserName} muốn kết nối album chung cùng bạn',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: state.rejectOrCancelPairInvite,
                                child: const Text('Từ chối'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: state.acceptPairInvite,
                                child: const Text('Đồng ý'),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        Text(
                          'Đã gửi lời mời — Đang chờ ${state.partnerUserName} đồng ý',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AlbumTheme.amberGold,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: state.rejectOrCancelPairInvite,
                            child: const Text('Hủy lời mời'),
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else if (deleted)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AlbumTheme.card,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.local_fire_department_outlined,
                        size: 42,
                        color: AlbumTheme.danger,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Cuốn album đã khép lại',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Không thể mở Book Mode khi album chung không còn hoạt động.',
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
                // Book Mode Launch Card (clean espresso surface matching video aesthetic)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AlbumTheme.card,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: AlbumTheme.amberGold.withValues(alpha: 0.32),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: AlbumTheme.amberSoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.menu_book_rounded,
                              color: AlbumTheme.amberGold,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Cuốn album hai màn hình',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  state.qaPeerBookConsent
                                      ? 'Người ấy đã sẵn sàng · tối đa ${AppConfig.maxBookSessionPhotos} ảnh'
                                      : 'Hai bạn cùng bấm mở album trên điện thoại của mình.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('open_book_together_btn'),
                          onPressed: () => _openBookSession(context),
                          child: const Text(ViStrings.openBookTogether),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Activity feed rows styled identically to video 00:13..00:15
                ...recentMoments.map((photo) {
                  return InkWell(
                    onTap: () => _openBookSession(context),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AlbumTheme.cardElevated,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset(
                              photo.assetPath,
                              fit: BoxFit.cover,
                              cacheWidth: 140,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        photo.uploaderLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      () {
                                        final d = AlbumAppState.toCoupleDateOnly(
                                          photo.capturedAtUtc,
                                        );
                                        return '${d.day} thg ${d.month}';
                                      }(),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AlbumTheme.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  photo.caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: AlbumTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AlbumTheme.textMuted,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),

        // Signature Yellow Circular FAB bottom-right (matching video 00:13..00:15)
        if (paired && !deleted)
          Positioned(
            right: 20,
            bottom: 84,
            child: InkWell(
              onTap: () => _openBookSession(context),
              customBorder: const CircleBorder(),
              child: Semantics(
                button: true,
                label: 'Mở cuốn album',
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AlbumTheme.amberGold,
                    boxShadow: [
                      BoxShadow(
                        color: AlbumTheme.amberGold.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    color: Color(0xFF141210),
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
