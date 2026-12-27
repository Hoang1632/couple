import 'package:material_ui/material_ui.dart';

/// Exact Design Tokens matching `album_cap_doi_v1.3.html`:
/// - Obsidian `#0E0D0C`, Card `#1C1A18`, Control `#22201E`, Elevated `#25221F`
/// - Amber Gold `#FFB800`, Warm Recap Gradient `#F5B841 -> #D97757` (dark ink `#1E1410`)
/// - Soft Coral Danger `#FF6961` / `#FF453A`
class AlbumTheme {
  const AlbumTheme._();

  static const Color obsidian = Color(0xFF0E0D0C);
  static const Color card = Color(0xFF1C1A18);
  static const Color control = Color(0xFF22201E);
  static const Color cardElevated = Color(0xFF25221F);
  static const Color hairline = Color(0x1AFFFFFF); // rgba(255,255,255,0.10)

  static const Color amberGold = Color(0xFFFFB800);
  static const Color amberSoft = Color(0x26FFB800);
  static const Color recapStart = Color(0xFFF5B841);
  static const Color recapEnd = Color(0xFFD97757);
  static const Color recapInk = Color(0xFF1E1410);
  static const Color danger = Color(0xFFFF6961);
  static const Color dangerStrong = Color(0xFFFF453A);
  static const Color dangerSoft = Color(0x26FF453A);
  static const Color success = Color(0xFF22C55E);

  static const Color textPrimary = Color(0xFFF7F5F2);
  static const Color textSecondary = Color(0xFFB2ACA4);
  static const Color textMuted = Color(0xFF8E8982);

  // Physical book page paper tones
  static const Color bookPaper = Color(0xFFF7F2E9);
  static const Color bookLinen = Color(0xFFEBE3D5);
  static const Color bookInk = Color(0xFF1E1C1A);
  static const Color bookInkMuted = Color(0xFF5D574F);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: amberGold,
      brightness: Brightness.dark,
      surface: obsidian,
    ).copyWith(
      primary: amberGold,
      onPrimary: const Color(0xFF141210),
      secondary: recapEnd,
      onSecondary: recapInk,
      surface: obsidian,
      surfaceContainerHighest: cardElevated,
      onSurface: textPrimary,
      error: danger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: obsidian,
      appBarTheme: const AppBarTheme(
        backgroundColor: obsidian,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: amberGold,
          foregroundColor: const Color(0xFF141210),
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(48, 46),
          side: const BorderSide(color: Color(0x26FFFFFF)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: amberGold,
          minimumSize: const Size(44, 44),
        ),
      ),
      dividerColor: const Color(0x12FFFFFF),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF1A1816),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
    );
  }
}
