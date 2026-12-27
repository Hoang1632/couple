import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

import '../core/logging/privacy_safe_logger.dart';
import 'album_app_state.dart';
import 'main_shell_screen.dart';

class AppRouter {
  const AppRouter._();

  static const String homeRoute = '/';

  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    required AlbumAppState appState,
    required NearbyBookPlatform nearbyBookPlatform,
    required PrivacySafeLogger logger,
  }) {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => MainShellScreen(
        appState: appState,
        nearbyBookPlatform: nearbyBookPlatform,
        logger: logger,
      ),
    );
  }
}
