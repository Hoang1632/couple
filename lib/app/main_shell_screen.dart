import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

import '../core/logging/privacy_safe_logger.dart';
import '../features/album/presentation/screens/camera_tab_screen.dart';
import '../features/book_mode/presentation/screens/book_tab_screen.dart';
import '../features/profile/presentation/screens/profile_settings_screen.dart';
import '../features/qa/presentation/qa_control_sheet.dart';
import '../features/recap/presentation/screens/memories_tab_screen.dart';
import '../shared/theme/album_theme.dart';
import 'album_app_state.dart';

/// Main 3-Tab Shell cloned 1-to-1 from the user's reference video:
/// - Clean edge-to-edge full screen (Pure Black `#000000` on Camera, Warm Espresso `#12100E` on Kỷ niệm & Book).
/// - Compact floating icon-only frosted pill navigation (`Kỷ niệm` | `Camera` | `Book`).
/// - Default center tab: Camera (index 1).
class MainShellScreen extends StatefulWidget {
  const MainShellScreen({
    super.key,
    required this.appState,
    required this.nearbyBookPlatform,
    required this.logger,
  });

  final AlbumAppState appState;
  final NearbyBookPlatform nearbyBookPlatform;
  final PrivacySafeLogger logger;

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _tabIndex = 1; // Center default: Camera

  void _openProfile() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileSettingsScreen(
          state: widget.appState,
          onOpenQaSheet: _openQaSheet,
        ),
      ),
    );
  }

  void _openQaSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => QaControlSheet(state: widget.appState),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        if (widget.appState.isLoading) {
          return const Scaffold(
            backgroundColor: AlbumTheme.pureBlack,
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final bgColor =
            _tabIndex == 1 ? AlbumTheme.pureBlack : AlbumTheme.obsidian;

        return Scaffold(
          backgroundColor: bgColor,
          body: SafeArea(
            child: Stack(
              children: [
                // Full-height active tab content
                Positioned.fill(
                  child: switch (_tabIndex) {
                    0 => MemoriesTabScreen(
                        state: widget.appState,
                        onOpenProfile: _openProfile,
                        onGoCameraTab: () => setState(() => _tabIndex = 1),
                      ),
                    1 => CameraTabScreen(
                        state: widget.appState,
                        onOpenProfile: _openProfile,
                        onOpenQaSheet: _openQaSheet,
                        onGoBookTab: () => setState(() => _tabIndex = 2),
                      ),
                    _ => BookTabScreen(
                        state: widget.appState,
                        nearbyBookPlatform: widget.nearbyBookPlatform,
                        logger: widget.logger,
                        onOpenQaSheet: _openQaSheet,
                        onOpenProfile: _openProfile,
                      ),
                  },
                ),

                // Compact Floating Icon-Only Frosted Pill Nav (matching video 00:01..00:24)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          key: const Key('main_bottom_nav'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xEB22201D),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.6),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _iconPillItem(
                                  key: const Key('nav_memories_tab'),
                                  icon: Icons.calendar_view_month_rounded,
                                  semanticLabel: 'Kỷ niệm',
                                  active: _tabIndex == 0,
                                  onTap: () => setState(() => _tabIndex = 0),
                                ),
                                const SizedBox(width: 6),
                                _iconPillItem(
                                  key: const Key('nav_camera_tab'),
                                  icon: Icons.home_rounded,
                                  semanticLabel: 'Camera',
                                  active: _tabIndex == 1,
                                  onTap: () => setState(() => _tabIndex = 1),
                                ),
                                const SizedBox(width: 6),
                                _iconPillItem(
                                  key: const Key('nav_book_tab'),
                                  icon: Icons.chat_bubble_rounded,
                                  semanticLabel: 'Book Mode',
                                  active: _tabIndex == 2,
                                  onTap: () => setState(() => _tabIndex = 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _iconPillItem({
    required Key key,
    required IconData icon,
    required String semanticLabel,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: active,
      label: semanticLabel,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 58,
          height: 44,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF3E3B37) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Icon(
            icon,
            size: 23,
            color: active ? Colors.white : const Color(0xFF8C8780),
          ),
        ),
      ),
    );
  }
}
