import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

import '../core/logging/privacy_safe_logger.dart';
import '../features/album/data/repositories_impl/sample_album_repository.dart';
import '../features/album/domain/repositories/album_repository.dart';
import '../shared/i18n/vi_strings.dart';
import '../shared/theme/album_theme.dart';
import 'album_app_state.dart';
import 'router.dart';

class AlbumCapDoiApp extends StatefulWidget {
  const AlbumCapDoiApp({
    super.key,
    this.albumRepository,
    this.nearbyBookPlatform,
    this.logger,
    this.initialClockUtc,
    this.appBuilder,
  });

  final AlbumRepository? albumRepository;
  final NearbyBookPlatform? nearbyBookPlatform;
  final PrivacySafeLogger? logger;
  final DateTime? initialClockUtc;

  /// Optional `MaterialApp.builder` hook (used by responsive tests so MediaQuery
  /// textScaler applies inside every route rather than being overridden).
  final TransitionBuilder? appBuilder;

  @override
  State<AlbumCapDoiApp> createState() => _AlbumCapDoiAppState();
}

class _AlbumCapDoiAppState extends State<AlbumCapDoiApp> {
  late final AlbumAppState _appState;
  late final NearbyBookPlatform _nearbyBookPlatform;
  late final PrivacySafeLogger _logger;

  @override
  void initState() {
    super.initState();
    final repo = widget.albumRepository ?? const SampleAlbumRepository();
    _appState = AlbumAppState(
      albumRepository: repo,
      initialClockUtc: widget.initialClockUtc,
    )..load();
    _nearbyBookPlatform = widget.nearbyBookPlatform ?? NearbyBookPluginClient();
    _logger = widget.logger ?? PrivacySafeLogger();
  }

  @override
  void dispose() {
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: ViStrings.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AlbumTheme.dark(),
      builder: widget.appBuilder,
      initialRoute: AppRouter.homeRoute,
      onGenerateRoute: (settings) => AppRouter.onGenerateRoute(
        settings,
        appState: _appState,
        nearbyBookPlatform: _nearbyBookPlatform,
        logger: _logger,
      ),
    );
  }
}
