import 'package:flutter/widgets.dart';

import '../config/app_config.dart';

/// Manages bounded image decoding & cache eviction for Book Mode.
/// Uses a generation token so async `syncWindow` calls never re-insert
/// textures after `clearAll()` or a newer page turn supersedes them.
class BookImagePrefetcher {
  BookImagePrefetcher({
    this.backwardPhotos = AppConfig.prefetchBackwardPhotos,
    this.forwardPhotos = AppConfig.prefetchForwardPhotos,
  });

  final int backwardPhotos;
  final int forwardPhotos;

  final Set<String> _cachedAssetPaths = <String>{};
  int _generation = 0;

  Set<String> get activeAssetPaths => Set<String>.unmodifiable(_cachedAssetPaths);
  int get currentGeneration => _generation;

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
  /// Any overlapping older invocation exits cleanly without re-adding stale paths.
  Future<void> syncWindow({
    required BuildContext context,
    required List<String> assetPaths,
    required int currentSpreadIndex,
    int? decodeTargetWidth,
  }) async {
    final gen = ++_generation;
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
      if (gen != _generation || !context.mounted) return;
      if (_cachedAssetPaths.contains(path)) continue;
      final provider = _buildProvider(path, decodeTargetWidth);
      try {
        await precacheImage(provider, context);
        if (gen != _generation || !context.mounted) {
          provider.evict();
          return;
        }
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
    _generation++;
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

  /// Releases all prefetched textures on Book Mode exit and cancels in-flight syncs.
  void clearAll({int? decodeTargetWidth}) {
    _generation++;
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
