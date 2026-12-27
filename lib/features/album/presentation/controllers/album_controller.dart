import 'package:flutter/foundation.dart';

import '../../domain/entities/album.dart';
import '../../domain/usecases/load_shared_album.dart';

class AlbumController extends ChangeNotifier {
  AlbumController({required this.loadSharedAlbum});

  final LoadSharedAlbumUseCase loadSharedAlbum;

  SharedAlbum? _album;
  bool _isLoading = false;
  String? _errorMessage;

  SharedAlbum? get album => _album;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _album = await loadSharedAlbum();
    } catch (e) {
      _errorMessage = 'Không thể tải dữ liệu album mẫu: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
