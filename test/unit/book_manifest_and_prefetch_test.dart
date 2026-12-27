import 'package:album_cap_doi/core/error/app_failure.dart';
import 'package:album_cap_doi/core/secure_cache/book_image_prefetcher.dart';
import 'package:album_cap_doi/features/album/data/repositories_impl/sample_album_repository.dart';
import 'package:album_cap_doi/features/book_mode/domain/entities/book_state.dart';
import 'package:album_cap_doi/features/book_mode/domain/usecases/build_book_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const repo = SampleAlbumRepository();
  const builder = BuildBookManifestUseCase();

  group('Book Manifest 30-photo limit & odd spread handling', () {
    test('accepts 30 photos and rejects 31 explicit photos', () async {
      final album = await repo.loadPrimaryAlbum();
      expect(album.photos.length, 32);

      final manifest30 = builder.validateExplicitSelection(
        album: album,
        selectedPhotos: album.photos.take(30).toList(),
      );
      expect(manifest30.totalPhotos, 30);
      expect(manifest30.totalSpreads, 15);

      expect(
        () => builder.validateExplicitSelection(
          album: album,
          selectedPhotos: album.photos.take(31).toList(),
        ),
        throwsA(
          isA<AppFailure>().having((e) => e.code, 'code', 'MANIFEST_LIMIT_EXCEEDED'),
        ),
      );
    });

    test('windowed build caps 32-photo album to 30 without mutating source album', () async {
      final album = await repo.loadPrimaryAlbum();
      final manifest = builder.buildWindow(album: album);

      expect(manifest.totalPhotos, 30);
      expect(manifest.wasTruncatedFromSource, isTrue);
      expect(album.photos.length, 32);
    });

    test('handles odd photo counts cleanly without forcing 15 photos per phone', () async {
      final album = await repo.loadPrimaryAlbum();

      final manifest29 = builder.buildWindow(album: album, desiredCount: 29);
      expect(manifest29.totalPhotos, 29);
      expect(manifest29.totalSpreads, 15);

      final lastSpread = manifest29.spreadAt(14);
      expect(lastSpread.leftPhoto?.id, album.photos[28].id);
      expect(lastSpread.rightPhoto, isNull);
      expect(lastSpread.photoForSide(BookPageSide.left), isNotNull);
      expect(lastSpread.photoForSide(BookPageSide.right), isNull);
      expect(lastSpread.hasNext, isFalse);

      final manifest1 = builder.buildWindow(album: album, desiredCount: 1);
      expect(manifest1.totalSpreads, 1);
      expect(manifest1.spreadAt(0).leftPhoto?.id, album.photos[0].id);
      expect(manifest1.spreadAt(0).rightPhoto, isNull);
    });

    test('BookImagePrefetcher keeps bounded window and never decodes all 30 images', () async {
      final album = await repo.loadPrimaryAlbum();
      final paths = album.photos.take(30).map((p) => p.assetPath).toList();
      final prefetcher = BookImagePrefetcher(backwardPhotos: 2, forwardPhotos: 4);

      final win0 = prefetcher.computeAndTrackWindowForTest(
        assetPaths: paths,
        currentSpreadIndex: 0,
      );
      expect(win0.length, lessThanOrEqualTo(6));
      expect(win0.contains(paths[0]), isTrue);
      expect(win0.contains(paths[29]), isFalse);

      final win8 = prefetcher.computeAndTrackWindowForTest(
        assetPaths: paths,
        currentSpreadIndex: 8,
      );
      expect(win8.length, lessThanOrEqualTo(8));
      expect(win8.contains(paths[0]), isFalse);
      expect(win8.contains(paths[16]), isTrue);
      expect(win8.contains(paths[17]), isTrue);
    });
  });
}
