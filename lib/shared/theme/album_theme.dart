import 'package:material_ui/material_ui.dart';

/// Exact Design Tokens cloned from the user's reference video (Locket-style dark espresso + gold + magenta Rewind):
/// - Pure Black `#000000` on Camera; Warm Espresso `#12100E` on Memories/Book/Profile
/// - Warm Charcoal Cards `#211E1B`, Controls `#282522`, Muted Dots `#3F3A35`
/// - Amber Gold `#FFB800` for shutter ring, active switches, avatar ring, and FAB
/// - Vibrant Magenta-Pink Rewind Banner (`#FF5AD9 -> #DF2EE5 -> #C424DB`) with dark plum ink `#240527`
/// - Soft Coral Red `#FF5A52` for Vùng nguy hiểm
class AlbumTheme {
  const AlbumTheme._();

  static const Color pureBlack = Color(0xFF000000);
  static const Color obsidian = Color(0xFF12100E);
  static const Color card = Color(0xFF211E1B);
  static const Color control = Color(0xFF282522);
  static const Color cardElevated = Color(0xFF2E2A26);
  static const Color dotMuted = Color(0xFF3F3A35);
  static const Color hairline = Color(0x16FFFFFF);

  static const Color amberGold = Color(0xFFFFB800);
  static const Color amberSoft = Color(0x26FFB800);

  // Vibrant magenta-pink Rewind banner matching video frames 00:03..00:09
  static const Color recapStart = Color(0xFFFF62DC);
  static const Color recapMid = Color(0xFFE538E6);
  static const Color recapEnd = Color(0xFFC222D9);
  static const Color recapInk = Color(0xFF240527);

  static const Color danger = Color(0xFFFF5A52);
  static const Color dangerStrong = Color(0xFFFF453A);
  static const Color dangerSoft = Color(0x26FF453A);
  static const Color success = Color(0xFF22C55E);

  static const Color textPrimary = Color(0xFFF7F5F2);
  static const Color textSecondary = Color(0xFFA6A098);
  static const Color textMuted = Color(0xFF7D7770);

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
      secondary: recapMid,
      onSecondary: Colors.white,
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
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return amberGold;
          }
          return const Color(0xFF3E3A36);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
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
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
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
            borderRadius: BorderRadius.circular(18),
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
      dividerColor: const Color(0x14FFFFFF),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF181513),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
    );
  }
}
