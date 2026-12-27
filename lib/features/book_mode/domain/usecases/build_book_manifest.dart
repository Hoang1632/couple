import '../../../../core/config/app_config.dart';
import '../../../../core/error/app_failure.dart';
import '../../../album/domain/entities/album.dart';
import '../../../album/domain/entities/album_photo.dart';
import '../entities/book_session.dart';

/// Builds a Book Mode session manifest enforcing the 30-photo per-session rule (PDF p.12).
/// Never mutates or deletes photos in the underlying shared album.
class BuildBookManifestUseCase {
  const BuildBookManifestUseCase({
    this.maxPhotos = AppConfig.maxBookSessionPhotos,
  });

  final int maxPhotos;

  /// Strict validation: rejects any explicit selection exceeding [maxPhotos] (e.g. 31 photos).
  BookSessionManifest validateExplicitSelection({
    required SharedAlbum album,
    required List<AlbumPhoto> selectedPhotos,
  }) {
    if (selectedPhotos.isEmpty) {
      throw const AppFailure(
        code: 'EMPTY_MANIFEST',
        userMessage: 'Cần ít nhất 1 ảnh để mở phiên Book mode.',
      );
    }
    if (selectedPhotos.length > maxPhotos) {
      throw AppFailure(
        code: 'MANIFEST_LIMIT_EXCEEDED',
        userMessage:
            'Mỗi phiên Book chỉ hỗ trợ tối đa $maxPhotos ảnh '
            '(bạn đang chọn ${selectedPhotos.length} ảnh). '
            'Giới hạn này chỉ áp dụng cho phiên đọc, không ảnh hưởng ảnh gốc trong album.',
      );
    }
    return BookSessionManifest(
      albumId: album.id,
      albumVersion: album.version,
      photos: List<AlbumPhoto>.unmodifiable(selectedPhotos),
      wasTruncatedFromSource: false,
      sourceTotalCount: album.photos.length,
    );
  }

  /// Windowed selection: safely takes at most [maxPhotos] photos from [album]
  /// starting at [startIndex] without modifying the album.
  BookSessionManifest buildWindow({
    required SharedAlbum album,
    int startIndex = 0,
    int? desiredCount,
  }) {
    if (album.photos.isEmpty) {
      throw const AppFailure(
        code: 'EMPTY_ALBUM',
        userMessage: 'Album chưa có ảnh để mở.',
      );
    }
    final safeStart = startIndex.clamp(0, album.photos.length - 1);
    final available = album.photos.length - safeStart;
    if (desiredCount != null && desiredCount > maxPhotos) {
      throw AppFailure(
        code: 'MANIFEST_LIMIT_EXCEEDED',
        userMessage: 'Mỗi phiên Book chỉ cho phép tối đa $maxPhotos ảnh.',
      );
    }
    final upper = available < maxPhotos ? available : maxPhotos;
    final takeCount = (desiredCount ?? upper).clamp(1, upper);
    final sliced = album.photos.sublist(safeStart, safeStart + takeCount);
    return BookSessionManifest(
      albumId: album.id,
      albumVersion: album.version,
      photos: List<AlbumPhoto>.unmodifiable(sliced),
      wasTruncatedFromSource: available > maxPhotos && desiredCount == null,
      sourceTotalCount: album.photos.length,
    );
  }
}
