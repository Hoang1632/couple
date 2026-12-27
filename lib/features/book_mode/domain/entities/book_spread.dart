import 'package:meta/meta.dart';

import '../../../album/domain/entities/album_photo.dart';
import 'book_state.dart';

/// Represents a two-page book spread (left photo + optional right photo).
/// Never forces 15 photos per phone: an odd manifest naturally ends with a photo
/// on the left page and a calm linen closing endpaper on the right page.
@immutable
class BookSpread {
  const BookSpread({
    required this.spreadIndex,
    required this.totalSpreads,
    required this.leftPhoto,
    required this.rightPhoto,
  });

  final int spreadIndex;
  final int totalSpreads;
  final AlbumPhoto? leftPhoto;
  final AlbumPhoto? rightPhoto;

  AlbumPhoto? photoForSide(BookPageSide side) =>
      side == BookPageSide.left ? leftPhoto : rightPhoto;

  bool get hasNext => spreadIndex + 1 < totalSpreads;
  bool get hasPrevious => spreadIndex > 0;

  /// Human-readable 1-based page numbers for this spread (e.g. "1 – 2" or "29 – cuối").
  String pageNumberLabel(int totalPhotos) {
    final leftNum = spreadIndex * 2 + 1;
    final rightNum = leftNum + 1;
    if (leftNum > totalPhotos) return '';
    if (rightNum > totalPhotos) return 'Trang $leftNum / $totalPhotos';
    return 'Trang $leftNum – $rightNum / $totalPhotos';
  }

  static int computeTotalSpreads(int photoCount) {
    if (photoCount <= 0) return 0;
    return (photoCount + 1) ~/ 2;
  }

  static BookSpread at({
    required List<AlbumPhoto> manifestPhotos,
    required int spreadIndex,
  }) {
    final total = computeTotalSpreads(manifestPhotos.length);
    if (total == 0) {
      return const BookSpread(
        spreadIndex: 0,
        totalSpreads: 0,
        leftPhoto: null,
        rightPhoto: null,
      );
    }
    final safeIdx = spreadIndex.clamp(0, total - 1);
    final leftIdx = safeIdx * 2;
    final rightIdx = leftIdx + 1;
    return BookSpread(
      spreadIndex: safeIdx,
      totalSpreads: total,
      leftPhoto: leftIdx < manifestPhotos.length ? manifestPhotos[leftIdx] : null,
      rightPhoto:
          rightIdx < manifestPhotos.length ? manifestPhotos[rightIdx] : null,
    );
  }
}
