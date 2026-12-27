import 'package:material_ui/material_ui.dart';

import '../../../../shared/theme/album_theme.dart';
import '../../domain/entities/book_session.dart';
import '../../domain/entities/book_state.dart';

/// User-friendly Book Mode status strip (P0.1: free of raw internal protocol terms).
class BookStatusBar extends StatelessWidget {
  const BookStatusBar({
    super.key,
    required this.snapshot,
  });

  final BookSessionSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final (badgeLabel, badgeColor) = switch (snapshot.stage) {
      BookModeStage.ready => ('Sẵn sàng đọc', AlbumTheme.success),
      BookModeStage.closed => ('Đang úp sách', AlbumTheme.amberGold),
      BookModeStage.openFlipping => ('Đang lật trang', AlbumTheme.amberGold),
      BookModeStage.paused => ('Tạm dừng · Mất kết nối', AlbumTheme.danger),
      BookModeStage.reconnecting => ('Đang kết nối lại', AlbumTheme.amberGold),
      BookModeStage.calibrating => ('Chờ hiệu chỉnh', AlbumTheme.amberGold),
      BookModeStage.exited => ('Đã kết thúc', AlbumTheme.danger),
      _ => ('Đang ghép nối', AlbumTheme.recapStart),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AlbumTheme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AlbumTheme.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                key: const Key('book_stage_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: badgeColor == AlbumTheme.amberGold
                        ? AlbumTheme.amberGold
                        : Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (snapshot.lastRssiDbm != null)
                Text(
                  'Tín hiệu gần ~${snapshot.lastRssiDbm} dBm (ước lượng)',
                  style: const TextStyle(
                    color: AlbumTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            snapshot.errorMessage ?? snapshot.statusMessage,
            style: TextStyle(
              color: snapshot.errorMessage != null
                  ? const Color(0xFFFCA5A5)
                  : AlbumTheme.textPrimary,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
