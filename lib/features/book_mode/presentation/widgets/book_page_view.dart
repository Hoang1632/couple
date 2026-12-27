import 'package:material_ui/material_ui.dart';

import '../../../../shared/theme/album_theme.dart';
import '../../../album/domain/entities/album_photo.dart';
import '../../domain/entities/book_state.dart';

/// Physical-book single-page frame displaying one large page (Left or Right)
/// with realistic book spine/gutter shadow and reduced-motion accessibility support (P2.11).
class BookPageView extends StatelessWidget {
  const BookPageView({
    super.key,
    required this.side,
    required this.photo,
    required this.spreadIndex,
    required this.totalSpreads,
    required this.totalPhotos,
    required this.isClosedGesture,
  });

  final BookPageSide side;
  final AlbumPhoto? photo;
  final int spreadIndex;
  final int totalSpreads;
  final int totalPhotos;
  final bool isClosedGesture;

  @override
  Widget build(BuildContext context) {
    final isLeft = side == BookPageSide.left;
    final pageNumber = isLeft ? spreadIndex * 2 + 1 : spreadIndex * 2 + 2;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

    return AnimatedScale(
      duration: animDuration,
      scale: isClosedGesture ? 0.95 : 1.0,
      child: AnimatedOpacity(
        duration: animDuration,
        opacity: isClosedGesture ? 0.68 : 1.0,
        child: Container(
          decoration: BoxDecoration(
            color: AlbumTheme.bookPaper,
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(isLeft ? 20 : 5),
              right: Radius.circular(isLeft ? 5 : 20),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (photo != null)
                _buildPhotoContent(photo!, pageNumber)
              else
                _buildClosingEndpaper(),

              // Realistic physical book spine & gutter crease on the inner hinge edge
              Positioned(
                top: 0,
                bottom: 0,
                right: isLeft ? 0 : null,
                left: isLeft ? null : 0,
                width: 30,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: isLeft
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        end: isLeft
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.08),
                          Colors.black.withValues(alpha: 0.22),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoContent(AlbumPhoto item, int pageNumber) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                side.labelVi.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w800,
                  color: AlbumTheme.recapStart,
                ),
              ),
              const Spacer(),
              Text(
                'Trang $pageNumber / $totalPhotos',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AlbumTheme.bookInkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: AlbumTheme.bookLinen,
                child: Image.asset(
                  item.assetPath,
                  key: ValueKey<String>(item.id),
                  fit: BoxFit.contain,
                  cacheWidth: 1080,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: 36,
                          color: AlbumTheme.bookInkMuted,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Không thể tải trang ảnh này.',
                          style: TextStyle(color: AlbumTheme.bookInkMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AlbumTheme.bookInk,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              color: AlbumTheme.bookInkMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.schedule_outlined,
                size: 14,
                color: AlbumTheme.bookInkMuted,
              ),
              const SizedBox(width: 4),
              Text(
                item.formattedLocalDateTime(),
                style: const TextStyle(
                  fontSize: 12,
                  color: AlbumTheme.bookInkMuted,
                ),
              ),
              if (item.locationLabel != null) ...[
                const SizedBox(width: 10),
                const Icon(
                  Icons.place_outlined,
                  size: 14,
                  color: AlbumTheme.recapStart,
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    item.locationLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AlbumTheme.recapStart,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildClosingEndpaper() {
    return Container(
      color: AlbumTheme.bookLinen,
      padding: const EdgeInsets.all(28),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.menu_book_rounded,
              size: 46,
              color: AlbumTheme.recapStart,
            ),
            const SizedBox(height: 14),
            const Text(
              'Trang gấp cuối phiên',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AlbumTheme.bookInk,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Phiên đọc có $totalPhotos ảnh (số lẻ nên trang phải cuối là tờ lót giấy vải trống, không lặp hay cắt ảnh).',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: AlbumTheme.bookInkMuted,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
