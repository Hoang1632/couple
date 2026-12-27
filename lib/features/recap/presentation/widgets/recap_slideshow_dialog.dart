import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../app/album_app_state.dart';
import '../../../../shared/theme/album_theme.dart';

/// Interactive Recap slideshow dialog (P1.6):
/// - Displays strictly photos belonging to `[periodStart, periodEnd)`.
/// - Supports Pause / Resume, Previous, Next, and cleans up auto-play timer on close.
class RecapSlideshowDialog extends StatefulWidget {
  const RecapSlideshowDialog({
    super.key,
    required this.recap,
  });

  final ReachedRecap recap;

  @override
  State<RecapSlideshowDialog> createState() => _RecapSlideshowDialogState();
}

class _RecapSlideshowDialogState extends State<RecapSlideshowDialog> {
  int _index = 0;
  bool _isPaused = false;
  Timer? _autoPlayTimer;

  @override
  void initState() {
    super.initState();
    _startAutoPlay();
  }

  void _startAutoPlay() {
    _autoPlayTimer?.cancel();
    if (widget.recap.photos.length <= 1) return;
    _autoPlayTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || _isPaused) return;
      if (_index + 1 < widget.recap.photos.length) {
        setState(() => _index++);
      } else {
        setState(() => _isPaused = true);
      }
    });
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.recap.photos;
    final periodText =
        '${AlbumAppState.formatDdMmYyyy(widget.recap.period.periodStart)} – ${AlbumAppState.formatDdMmYyyy(widget.recap.period.periodEnd)}';

    return Dialog.fullscreen(
      backgroundColor: AlbumTheme.obsidian,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Xem lại · ${widget.recap.milestoneLabel}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AlbumTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '$periodText · ${photos.length} ảnh trong kỳ',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AlbumTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('recap_close_btn'),
                    tooltip: 'Đóng xem lại',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: photos.isEmpty
                    ? Center(
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: AlbumTheme.card,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AlbumTheme.hairline),
                          ),
                          child: const Text(
                            'Kỳ kỷ niệm này chưa có ảnh nào được đăng. '
                            'Recap không ép đăng ảnh và không lặp lại ảnh của kỳ khác.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: AlbumTheme.textSecondary,
                              height: 1.45,
                            ),
                          ),
                        ),
                      )
                    : Container(
                        decoration: BoxDecoration(
                          color: AlbumTheme.card,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AlbumTheme.hairline),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Image.asset(
                                photos[_index].assetPath,
                                fit: BoxFit.cover,
                                cacheWidth: 960,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          photos[_index].title,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: AlbumTheme.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${_index + 1} / ${photos.length}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AlbumTheme.amberGold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    photos[_index].caption,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: AlbumTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${photos[_index].uploaderLabel} · ${photos[_index].formattedLocalDateTime()}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AlbumTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              if (photos.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('recap_prev_btn'),
                        onPressed: _index > 0
                            ? () => setState(() => _index--)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                        label: const Text('Trước'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('recap_pause_btn'),
                        onPressed: () =>
                            setState(() => _isPaused = !_isPaused),
                        icon: Icon(
                          _isPaused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                        ),
                        label: Text(_isPaused ? 'Tiếp tục' : 'Tạm dừng'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('recap_next_btn'),
                        onPressed: _index + 1 < photos.length
                            ? () => setState(() => _index++)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                        label: const Text('Sau'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
