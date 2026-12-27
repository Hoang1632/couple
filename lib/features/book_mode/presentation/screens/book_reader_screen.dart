import 'package:material_ui/material_ui.dart';

import '../../../../core/secure_cache/book_image_prefetcher.dart';
import '../../../../shared/i18n/vi_strings.dart';
import '../../../../shared/theme/album_theme.dart';
import '../../domain/entities/book_state.dart';
import '../controllers/book_mode_controller.dart';
import '../widgets/book_page_view.dart';
import '../widgets/book_status_bar.dart';

/// Interactive Book Mode screen (v1.3 Obsidian-Amber + single-page physical book view).
/// - Displays clear "Cặp trang X / Y" (clamped at ends, zero wrap-around).
/// - High-contrast manual fallback buttons (disabled cleanly when BLE disconnected or at bounds).
/// - Guards against double-tap flips while transition is in flight (`isFlipping`).
/// - Immediately stops BLE/sensors on background/lock or Exit.
class BookReaderScreen extends StatefulWidget {
  const BookReaderScreen({
    super.key,
    required this.controller,
    this.prefetcher,
    this.initialSimulateDisconnected = false,
  });

  final BookModeController controller;
  final BookImagePrefetcher? prefetcher;
  final bool initialSimulateDisconnected;

  @override
  State<BookReaderScreen> createState() => _BookReaderScreenState();
}

class _BookReaderScreenState extends State<BookReaderScreen>
    with WidgetsBindingObserver {
  late final BookImagePrefetcher _prefetcher;
  int _lastPrefetchedSpread = -1;
  bool _exiting = false;
  bool _appliedInitialDrop = false;

  BookModeController get _ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prefetcher = widget.prefetcher ?? BookImagePrefetcher();
    _ctrl.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ctrl.startWithExplicitConsent();
      _syncPrefetchWindow();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _ctrl.handleAppPausedOrLocked(isTransientInactive: true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _ctrl.handleAppPausedOrLocked(isTransientInactive: false);
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncPrefetchWindow();
    if (widget.initialSimulateDisconnected &&
        !_appliedInitialDrop &&
        _ctrl.isSimulated &&
        _ctrl.snapshot.stage == BookModeStage.ready) {
      _appliedInitialDrop = true;
      _ctrl.simulateConnectionDrop();
    }
  }

  void _syncPrefetchWindow() {
    final snap = _ctrl.snapshot;
    if (snap.committedSpreadIndex == _lastPrefetchedSpread) return;
    _lastPrefetchedSpread = snap.committedSpreadIndex;
    final paths =
        snap.manifest.photos.map((p) => p.assetPath).toList(growable: false);
    _prefetcher.syncWindow(
      context: context,
      assetPaths: paths,
      currentSpreadIndex: snap.committedSpreadIndex,
      decodeTargetWidth: 1080,
    );
  }

  Future<void> _handleExit() async {
    if (_exiting) return;
    _exiting = true;
    await _ctrl.exitSession();
    _prefetcher.clearAll(decodeTargetWidth: 1080);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.removeListener(_onControllerChanged);
    _prefetcher.clearAll(decodeTargetWidth: 1080);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_exiting) {
          _exiting = true;
          _ctrl.exitSession();
        }
      },
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final snap = _ctrl.snapshot;
          final spread = snap.currentSpread;
          final activePhoto = spread.photoForSide(snap.side);
          final isFlipping = snap.stage == BookModeStage.openFlipping ||
              snap.pendingSeq != null;
          final canTapManual = snap.canFlipManually && !isFlipping;

          final navButtonStyle = FilledButton.styleFrom(
            backgroundColor: AlbumTheme.cardElevated,
            foregroundColor: AlbumTheme.textPrimary,
            disabledBackgroundColor: AlbumTheme.card,
            disabledForegroundColor: AlbumTheme.textMuted,
            side: const BorderSide(color: AlbumTheme.hairline),
            minimumSize: const Size(48, 48),
          );

          return Scaffold(
            backgroundColor: AlbumTheme.obsidian,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_ctrl.isSimulated) ...[
                      Container(
                        key: const Key('simulation_banner'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AlbumTheme.amberGold,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.science_outlined,
                              size: 18,
                              color: AlbumTheme.recapInk,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ViStrings.simulationBanner,
                                style: TextStyle(
                                  color: AlbumTheme.recapInk,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Top bar with clear Cặp trang X / Y & Thoát phiên button
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cuốn album · ${snap.manifest.totalPhotos} ảnh',
                                style: const TextStyle(
                                  color: AlbumTheme.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${spread.pageNumberLabel(snap.manifest.totalPhotos)} · ${snap.manifest.totalPhotos} ảnh',
                                style: const TextStyle(
                                  color: AlbumTheme.amberGold,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('book_exit_btn'),
                          onPressed: _handleExit,
                          icon: const Icon(Icons.close, size: 18),
                          label: const Text('Đóng cuốn album'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    BookStatusBar(snapshot: snap),
                    const SizedBox(height: 12),

                    // Main large single-page physical book canvas
                    Expanded(
                      child: snap.stage == BookModeStage.discovering ||
                              snap.stage == BookModeStage.bothConsent ||
                              snap.stage == BookModeStage.mutualAuth
                          ? _buildWaitingCard(snap.statusMessage)
                          : snap.stage == BookModeStage.exited &&
                                  snap.errorMessage != null
                              ? _buildErrorCard(snap.errorMessage!)
                              : BookPageView(
                                  side: snap.side,
                                  photo: activePhoto,
                                  spreadIndex: spread.spreadIndex,
                                  totalSpreads: spread.totalSpreads,
                                  totalPhotos: snap.manifest.totalPhotos,
                                  isClosedGesture:
                                      snap.stage == BookModeStage.closed,
                                ),
                    ),
                    const SizedBox(height: 12),

                    if (snap.stage == BookModeStage.calibrating) ...[
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _ctrl.selectSide(snap.side.opposite),
                              child: Text('Đổi ${snap.side.opposite.labelVi}'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              key: const Key('book_calibrate_btn'),
                              onPressed: _ctrl.calibrateNow,
                              icon: const Icon(Icons.screen_rotation_alt),
                              label: const Text('Sẵn sàng'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],

                    if (!_ctrl.isSimulated &&
                        snap.stage == BookModeStage.paused) ...[
                      FilledButton.icon(
                        key: const Key('ble_reconnect_btn'),
                        onPressed: _ctrl.retryBleReconnect,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Kết nối lại'),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Manual fallback arrows with high contrast on Obsidian dark
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('book_prev_btn'),
                            style: navButtonStyle,
                            onPressed: canTapManual && spread.hasPrevious
                                ? () => _ctrl
                                    .triggerManualFlip(PageTurnDirection.previous)
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                            label: const Text('Trang trước'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('book_next_btn'),
                            style: navButtonStyle,
                            onPressed: canTapManual && spread.hasNext
                                ? () => _ctrl
                                    .triggerManualFlip(PageTurnDirection.next)
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                            label: const Text('Trang sau'),
                          ),
                        ),
                      ],
                    ),

                    if (_ctrl.isSimulated) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _simChip(
                              key: const Key('sim_gesture_next_btn'),
                              icon: Icons.flip,
                              label: 'Úp–Mở mô phỏng',
                              onPressed: snap.canFlipByGesture &&
                                      !isFlipping &&
                                      spread.hasNext
                                  ? () => _ctrl.simulateFoldAndOpenGesture(
                                        PageTurnDirection.next,
                                      )
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            _simChip(
                              key: const Key('sim_switch_side_btn'),
                              icon: Icons.swap_horiz,
                              label: 'Đổi ${snap.side.opposite.labelVi}',
                              onPressed: () =>
                                  _ctrl.selectSide(snap.side.opposite),
                            ),
                            const SizedBox(width: 8),
                            _simChip(
                              key: const Key('sim_disconnect_btn'),
                              icon: snap.peerConnected
                                  ? Icons.link_off
                                  : Icons.link,
                              label: snap.peerConnected
                                  ? 'Giả lập mất kết nối'
                                  : 'Kết nối lại',
                              onPressed: snap.peerConnected
                                  ? _ctrl.simulateConnectionDrop
                                  : _ctrl.simulateConnectionRestore,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _simChip({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return ActionChip(
      key: key,
      avatar: Icon(icon, size: 16, color: AlbumTheme.amberGold),
      label: Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AlbumTheme.textPrimary,
        ),
      ),
      backgroundColor: AlbumTheme.cardElevated,
      side: const BorderSide(color: AlbumTheme.hairline),
      onPressed: onPressed,
    );
  }

  Widget _buildWaitingCard(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AlbumTheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AlbumTheme.hairline),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AlbumTheme.amberGold),
            const SizedBox(height: 18),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AlbumTheme.textPrimary,
                fontSize: 14.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Hai bạn cùng bấm mở trên điện thoại của mình. Rời ứng dụng sẽ tự đóng cuốn album.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AlbumTheme.textSecondary, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AlbumTheme.dangerSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AlbumTheme.danger.withValues(alpha: 0.45)),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.bluetooth_disabled_rounded,
              size: 42,
              color: AlbumTheme.danger,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AlbumTheme.textPrimary,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _handleExit,
              child: const Text('Về album'),
            ),
          ],
        ),
      ),
    );
  }
}
