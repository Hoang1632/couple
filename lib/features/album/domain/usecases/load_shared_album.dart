import '../entities/album.dart';
import '../repositories/album_repository.dart';

class LoadSharedAlbumUseCase {
  const LoadSharedAlbumUseCase(this._repository);

  final AlbumRepository _repository;

  Future<SharedAlbum> call() => _repository.loadPrimaryAlbum();
}
