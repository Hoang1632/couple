import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../domain/entities/album_photo.dart';

/// Chronological photo history sheet strictly scoped to `state.activeMedia`
/// (isolates `personalMedia` when single/left-couple and empties when burned).
class HistorySheet extends StatelessWidget {
  const HistorySheet({
    super.key,
    required this.state,
  });

  final AlbumAppState state;

  @override
  Widget build(BuildContext context) {
    final photos = state.activeMedia;
    final scopeLabel = !state.isOfficiallyPaired
        ? 'Lịch sử album cá nhân (${photos.length} ảnh)'
        : state.isSharedAlbumDeleted
            ? 'Album chung đã bị khóa & xóa'
            : 'Lịch sử album chung (${photos.length} ảnh)';

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          scopeLabel,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AlbumTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.isOfficiallyPaired
                              ? 'Chỉ hai thành viên cặp đôi mới thấy ảnh trong phạm vi này.'
                              : 'Đang ở chế độ cá nhân — không hiển thị ảnh chung.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng lịch sử',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: photos.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              state.isSharedAlbumDeleted
                                  ? Icons.local_fire_department_outlined
                                  : Icons.photo_library_outlined,
                              size: 42,
                              color: AlbumTheme.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              state.isSharedAlbumDeleted
                                  ? 'Album chung đã được khép lại sau khi cả hai xác nhận.'
                                  : 'Chưa có ảnh nào trong lịch sử.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AlbumTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      itemCount: photos.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 14),
                      itemBuilder: (context, index) => _HistoryPhotoTile(
                        photo: photos[index],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _HistoryPhotoTile extends StatelessWidget {
  const _HistoryPhotoTile({required this.photo});

  final AlbumPhoto photo;

  @override
  Widget build(BuildContext context) {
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
          AspectRatio(
            aspectRatio: 1,
            child: Image.asset(
              photo.assetPath,
              fit: BoxFit.cover,
              cacheWidth: 800,
              errorBuilder: (_, _, _) => Container(
                color: AlbumTheme.card,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  photo.caption,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AlbumTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      photo.uploaderLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AlbumTheme.amberGold,
                      ),
                    ),
                    Text(
                      photo.formattedLocalDateTime(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AlbumTheme.textSecondary,
                      ),
                    ),
                    if (photo.locationLabel != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.place_outlined,
                            size: 13,
                            color: AlbumTheme.textSecondary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            photo.locationLabel!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AlbumTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
