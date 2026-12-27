import 'package:flutter/widgets.dart';

import '../config/app_config.dart';

/// Manages bounded image decoding & cache eviction for Book Mode (PDF p.12).
/// Guarantees we only prefetch current spread + small neighbor window and evict
/// distant pages so 30 full-resolution bitmaps are never held in RAM at once.
class BookImagePrefetcher {
  BookImagePrefetcher({
    this.backwardPhotos = AppConfig.prefetchBackwardPhotos,
    this.forwardPhotos = AppConfig.prefetchForwardPhotos,
  });

  final int backwardPhotos;
  final int forwardPhotos;

  final Set<String> _cachedAssetPaths = <String>{};

  Set<String> get activeAssetPaths => Set<String>.unmodifiable(_cachedAssetPaths);

  /// Computes exact photo indices that should stay decoded for [currentSpreadIndex].
  Set<int> computeWindowIndices({
    required int currentSpreadIndex,
    required int totalPhotos,
  }) {
    if (totalPhotos <= 0) return const <int>{};
    final spreadLeft = (currentSpreadIndex * 2).clamp(0, totalPhotos - 1);
    final spreadRight = (spreadLeft + 1).clamp(0, totalPhotos - 1);

    final minIdx = (spreadLeft - backwardPhotos).clamp(0, totalPhotos - 1);
    final maxIdx = (spreadRight + forwardPhotos).clamp(0, totalPhotos - 1);

    final indices = <int>{};
    for (var i = minIdx; i <= maxIdx; i++) {
      indices.add(i);
    }
    return indices;
  }

  /// Prefetches neighbors around [currentSpreadIndex] and evicts out-of-window textures.
  Future<void> syncWindow({
    required BuildContext context,
    required List<String> assetPaths,
    required int currentSpreadIndex,
    int? decodeTargetWidth,
  }) async {
    final keepIndices = computeWindowIndices(
      currentSpreadIndex: currentSpreadIndex,
      totalPhotos: assetPaths.length,
    );
    final keepPaths = <String>{
      for (final i in keepIndices) assetPaths[i],
    };

    // Evict textures outside active window first to keep RAM flat.
    final toEvict = _cachedAssetPaths.difference(keepPaths).toList();
    for (final path in toEvict) {
      _evictProvider(path, decodeTargetWidth);
      _cachedAssetPaths.remove(path);
    }

    // Prefetch missing entries inside the small active window.
    for (final path in keepPaths) {
      if (_cachedAssetPaths.contains(path)) continue;
      if (!context.mounted) return;
      final provider = _buildProvider(path, decodeTargetWidth);
      try {
        await precacheImage(provider, context);
        _cachedAssetPaths.add(path);
      } catch (_) {
        // Individual page load failure is handled gracefully by page widget.
      }
    }
  }

  /// Pure state-only synchronization used in unit tests without needing a widget tree.
  Set<String> computeAndTrackWindowForTest({
    required List<String> assetPaths,
    required int currentSpreadIndex,
  }) {
    final keepIndices = computeWindowIndices(
      currentSpreadIndex: currentSpreadIndex,
      totalPhotos: assetPaths.length,
    );
    final keepPaths = <String>{
      for (final i in keepIndices) assetPaths[i],
    };
    _cachedAssetPaths
      ..removeWhere((p) => !keepPaths.contains(p))
      ..addAll(keepPaths);
    return activeAssetPaths;
  }

  /// Releases all prefetched textures on Book Mode exit without touching originals.
  void clearAll({int? decodeTargetWidth}) {
    for (final path in _cachedAssetPaths) {
      _evictProvider(path, decodeTargetWidth);
    }
    _cachedAssetPaths.clear();
  }

  ImageProvider _buildProvider(String assetPath, int? decodeTargetWidth) {
    final base = AssetImage(assetPath);
    if (decodeTargetWidth != null && decodeTargetWidth > 0) {
      return ResizeImage(base, width: decodeTargetWidth);
    }
    return base;
  }

  void _evictProvider(String assetPath, int? decodeTargetWidth) {
    _buildProvider(assetPath, decodeTargetWidth).evict();
  }
}
