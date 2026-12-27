import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

import '../core/logging/privacy_safe_logger.dart';
import '../features/album/presentation/screens/camera_tab_screen.dart';
import '../features/book_mode/presentation/screens/book_tab_screen.dart';
import '../features/profile/presentation/screens/profile_settings_screen.dart';
import '../features/qa/presentation/qa_control_sheet.dart';
import '../features/recap/presentation/screens/memories_tab_screen.dart';
import '../shared/i18n/vi_strings.dart';
import '../shared/theme/album_theme.dart';
import 'album_app_state.dart';

/// Main responsive 3-Tab Shell matching `album_cap_doi_v1.3.html`:
/// - Floating frosted-dark pill navigation at the bottom (`Kỷ niệm` | `Camera` | `Book`).
/// - Default center tab: Camera (index 1).
/// - Slim top simulation bar + out-of-band QA pill (`QA · Máy A/B`).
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
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          backgroundColor: AlbumTheme.obsidian,
          body: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    // Subtle honest simulation strip + QA drawer trigger
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFF121110),
                        border: Border(
                          bottom: BorderSide(color: AlbumTheme.hairline),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AlbumTheme.amberSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'MÔ PHỎNG',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: AlbumTheme.amberGold,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              ViStrings.mockHeaderLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: AlbumTheme.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            key: const Key('open_qa_sheet_btn'),
                            onTap: _openQaSheet,
                            borderRadius: BorderRadius.circular(99),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AlbumTheme.control,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: AlbumTheme.amberGold.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                widget.appState.qaRole == QaDeviceRole.personA
                                    ? 'QA · A'
                                    : 'QA · B',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AlbumTheme.amberGold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Active Tab Body (leaves bottom padding for floating pill nav)
                    Expanded(
                      child: switch (_tabIndex) {
                        0 => MemoriesTabScreen(
                            state: widget.appState,
                            onOpenProfile: _openProfile,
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
                  ],
                ),

                // Floating Frosted-Dark Pill Bottom Navigation (matching .floating-pill-nav)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 14,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          key: const Key('main_bottom_nav'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xEB221F1C),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AlbumTheme.hairline),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.55),
                                blurRadius: 28,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _pillNavItem(
                                  key: const Key('nav_memories_tab'),
                                  icon: Icons.calendar_month_outlined,
                                  label: 'Kỷ niệm',
                                  active: _tabIndex == 0,
                                  onTap: () => setState(() => _tabIndex = 0),
                                ),
                                const SizedBox(width: 4),
                                _pillNavItem(
                                  key: const Key('nav_camera_tab'),
                                  icon: Icons.camera_alt_outlined,
                                  label: 'Camera',
                                  active: _tabIndex == 1,
                                  onTap: () => setState(() => _tabIndex = 1),
                                ),
                                const SizedBox(width: 4),
                                _pillNavItem(
                                  key: const Key('nav_book_tab'),
                                  icon: Icons.menu_book_outlined,
                                  label: 'Book',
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

  Widget _pillNavItem({
    required Key key,
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minWidth: 78, minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 19,
              color: active ? Colors.white : AlbumTheme.textSecondary,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? Colors.white : AlbumTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
