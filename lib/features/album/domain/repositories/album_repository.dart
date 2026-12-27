import '../entities/album.dart';

/// Repository contract kept decoupled from Flutter UI so G1/G2 can swap in
/// Supabase PostgreSQL + Private Storage without touching domain or UI.
abstract class AlbumRepository {
  Future<SharedAlbum> loadPrimaryAlbum();
}
