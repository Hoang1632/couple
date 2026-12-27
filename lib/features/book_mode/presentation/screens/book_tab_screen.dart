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

/// Right Tab — Book Mode matching `album_cap_doi_v1.3.html` 1-to-1:
/// - Centered `Book Mode` (or `Ghép đôi` when single) header + circular photo avatar on right.
/// - Clean `#1C1A18` rounded-28 card with amber book badge, `Mở album cùng nhau`,
///   partner consent status row, and full-width `#FFB800` CTA opening `BookEntrySheet` ->
///   `BookReaderScreen` (supports BOTH real Android BLE/GATT + Motion & Single-Device Simulation).
/// - When `single` / `invitePending`: inline 2-sided pairing invite card just like HTML.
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
            'Chưa có ảnh trong phiên Book (0 ảnh). Hãy đăng ảnh hoặc chỉnh số ảnh QA.',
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
            'Người kia chưa bấm "Mở album cùng nhau". Chỉ một bên bấm sẽ không thể vào Book Mode.',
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
    final pool = state.cameraSamplePool;
    final avatarAsset = pool.length >= 2
        ? pool[state.qaRole == QaDeviceRole.personA ? 0 : 1].assetPath
        : null;
    final totalAvailable = state.activeMedia.length;
    final effectiveSessionPhotos = state.qaBookPhotoCountCap == 0
        ? 0
        : (state.qaBookPhotoCountCap > AppConfig.maxBookSessionPhotos
                ? AppConfig.maxBookSessionPhotos
                : state.qaBookPhotoCountCap)
            .clamp(0, totalAvailable);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 98),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Header: Centered "Book Mode" / "Ghép đôi" + Circular Photo Avatar
          Row(
            children: [
              const SizedBox(width: 42),
              Expanded(
                child: Text(
                  paired ? 'Book Mode' : 'Ghép đôi',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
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
          const SizedBox(height: 16),

          if (!paired)
            // Inline 2-sided Pairing Invite Card (matching HTML single-stage Book tab)
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AlbumTheme.hairline),
              ),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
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
                    'Kết nối hai tài khoản',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (stage == RelationshipStage.single) ...[
                    const Text(
                      'Gửi lời mời ghép đôi. Chỉ khi người kia chấp nhận, hai bạn mới mở album kết hợp và Book Mode.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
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
                        child: const Text('Gửi lời mời ghép đôi'),
                      ),
                    ),
                  ] else if (state.canCurrentRoleRespondToInvite) ...[
                    Text(
                      '${state.partnerUserDisplay} muốn ghép đôi cùng bạn',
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
                            child: const Text('Đồng ý ghép đôi'),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Text(
                      'Đã gửi lời mời — Đang chờ ${state.partnerUserDisplay} xác nhận',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AlbumTheme.amberGold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Chuyển sang vai trò máy còn lại ở Bảng QA để chấp nhận hoặc từ chối.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AlbumTheme.textSecondary,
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
                border: Border.all(color: AlbumTheme.hairline),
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
            // Main Book Mode Entry Card (matching HTML rounded-[28px] #1C1A18)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: AlbumTheme.hairline),
              ),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AlbumTheme.amberSoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: AlbumTheme.amberGold,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Mở album cùng nhau',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    state.qaBookPhotoCountCap > AppConfig.maxBookSessionPhotos
                        ? 'Đang chọn biên thử 31 ảnh — hệ thống tự đóng băng tối đa 30 ảnh cho phiên đọc mà không thay đổi ảnh gốc.'
                        : 'Cần cả hai người tự bấm mở trên máy của mình. Mỗi phiên tải tối đa ${AppConfig.maxBookSessionPhotos} ảnh từ album cặp đôi.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AlbumTheme.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Partner consent status row (#25221F rounded-2xl)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AlbumTheme.cardElevated,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Trạng thái ${state.qaRole == QaDeviceRole.personA ? 'Người ấy' : 'Bạn kia'}:',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AlbumTheme.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          state.qaPeerBookConsent ? 'Đã bấm mở' : 'Chưa bấm',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: state.qaPeerBookConsent
                                ? AlbumTheme.amberGold
                                : const Color(0xFF9A958E),
                          ),
                        ),
                      ],
                    ),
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
            const SizedBox(height: 12),

            // Compact session readiness & 2-phone rules card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AlbumTheme.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AlbumTheme.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Chế độ 2 điện thoại & Mô phỏng',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AlbumTheme.amberSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Sẵn sàng: $effectiveSessionPhotos ảnh',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AlbumTheme.amberGold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• Bấm "Mở album cùng nhau" để chọn ghép 2 máy Android (Bluetooth + cảm biến úp–mở) hoặc Mô phỏng 1 máy.\n'
                    '• Luôn có nút lật thủ công dự phòng; mất kết nối sẽ giữ nguyên trang đã chốt.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AlbumTheme.textSecondary,
                      height: 1.48,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
