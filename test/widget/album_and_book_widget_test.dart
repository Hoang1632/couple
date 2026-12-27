import 'dart:async';
import 'dart:typed_data';

import 'package:album_cap_doi/app/app.dart';
import 'package:album_cap_doi/shared/i18n/vi_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nearby_book/nearby_book.dart';

class _MockNearbyBookPlatform implements NearbyBookPlatform {
  _MockNearbyBookPlatform({required this.status});

  BleCapabilityStatus status;
  int stopAllCalls = 0;

  @override
  Stream<NearbyBleEvent> get bleEvents => const Stream<NearbyBleEvent>.empty();

  @override
  Stream<MotionSampleEvent> get motionEvents =>
      const Stream<MotionSampleEvent>.empty();

  @override
  Future<BleCapabilityStatus> checkCapabilities() async => status;

  @override
  Future<BleCapabilityStatus> requestBlePermissions() async => status;

  @override
  Future<bool> connectToPeer({
    required String peerHandle,
    required String serviceUuid,
    required String charUuid,
  }) async =>
      false;

  @override
  Future<bool> requestRssi() async => false;

  @override
  Future<bool> sendPacket(Uint8List payload) async => false;

  @override
  Future<bool> startAdvertising({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      false;

  @override
  Future<bool> startMotionSensors({int samplingPeriodUs = 20000}) async => false;

  @override
  Future<bool> startScanning({
    required String serviceUuid,
    required String charUuid,
  }) async =>
      false;

  @override
  Future<void> stopAll() async {
    stopAllCalls++;
  }

  @override
  Future<void> stopBle() async {}

  @override
  Future<void> stopMotionSensors() async {}
}

void main() {
  testWidgets(
      'v1.3 3-Tab Shell (Chụp ảnh -> Kỷ niệm -> Cuốn album Thử 1 máy -> flip to endpaper -> Đóng)',
      (tester) async {
    final mockPlatform = _MockNearbyBookPlatform(
      status: const BleCapabilityStatus(
        bluetoothSupported: true,
        bluetoothEnabled: true,
        bleSupported: true,
        canScan: true,
        canAdvertise: true,
        androidSdkInt: 34,
        permissionGranted: true,
        missingPermissions: [],
      ),
    );

    await tester.pumpWidget(AlbumCapDoiApp(nearbyBookPlatform: mockPlatform));
    await tester.pumpAndSettle();

    // 1. Default tab is Chụp ảnh (center), with single slim demo banner + status pill + shutter
    expect(find.text(ViStrings.demoBanner), findsOneWidget);
    expect(find.byKey(const Key('camera_status_pill')), findsOneWidget);
    expect(find.byKey(const Key('cam_shutter_btn')), findsOneWidget);
    expect(find.byKey(const Key('camera_history_bar')), findsOneWidget);

    // 2. Switch to Left tab (Kỷ niệm): dot-matrix month calendar + 9-month Recap card
    await tester.tap(find.byKey(const Key('nav_memories_tab')));
    await tester.pumpAndSettle();
    expect(find.textContaining('tháng 12 2026'), findsOneWidget);
    expect(find.byKey(const Key('recap_reminder_card')), findsOneWidget);
    expect(find.text('Chơi'), findsOneWidget);

    // 3. Switch to Right tab (Cuốn album) -> Mở album cùng nhau -> Cancel -> Re-open -> Thử trên một máy 5 ảnh
    await tester.tap(find.byKey(const Key('nav_book_tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open_book_together_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('open_book_together_btn')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('book_entry_cancel_btn')));
    await tester.tap(find.byKey(const Key('book_entry_cancel_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_book_together_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thử trên một máy'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('5 ảnh'));
    await tester.tap(find.text('5 ảnh'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('book_entry_confirm_btn')));
    await tester.tap(find.byKey(const Key('book_entry_confirm_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    // 4. Simulation banner & Trang 1 – 2 visible (zero raw seq/dBm jargon)
    expect(find.byKey(const Key('simulation_banner')), findsOneWidget);
    expect(find.text(ViStrings.simulationBanner), findsOneWidget);
    expect(find.textContaining('Trang 1 – 2'), findsOneWidget);

    // 5. Flip via manual Next to 3 – 4, then simulated fold-open to 5 (odd closing endpaper)
    await tester.tap(find.byKey(const Key('book_next_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.textContaining('Trang 3 – 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sim_gesture_next_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.textContaining('Trang 5 / 5'), findsAtLeastNWidgets(1));

    await tester.tap(find.byKey(const Key('sim_switch_side_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Trang cuối'), findsOneWidget);

    // Next disabled at end of list (no wrap-around)
    final nextBtn =
        tester.widget<ButtonStyleButton>(find.byKey(const Key('book_next_btn')));
    expect(nextBtn.onPressed, isNull);

    // 6. Disconnect -> Tạm dừng -> Reconnect (fresh nonce re-auth + resync) -> Sẵn sàng đọc -> Đóng
    await tester.tap(find.byKey(const Key('sim_disconnect_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Tạm dừng · Mất kết nối'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sim_disconnect_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.text('Sẵn sàng đọc'), findsOneWidget);

    await tester.tap(find.byKey(const Key('book_exit_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('open_book_together_btn')), findsOneWidget);
  });

  testWidgets('BLE permission denied shows safe guidance and exits without crashing',
      (tester) async {
    final deniedPlatform = _MockNearbyBookPlatform(
      status: const BleCapabilityStatus(
        bluetoothSupported: true,
        bluetoothEnabled: true,
        bleSupported: true,
        canScan: false,
        canAdvertise: false,
        androidSdkInt: 34,
        permissionGranted: false,
        missingPermissions: ['android.permission.BLUETOOTH_SCAN'],
      ),
    );

    await tester.pumpWidget(AlbumCapDoiApp(nearbyBookPlatform: deniedPlatform));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_book_tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_book_together_btn')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('book_entry_confirm_btn')));
    await tester.tap(find.byKey(const Key('book_entry_confirm_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.textContaining('Chưa cấp quyền Bluetooth'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('Về album'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('open_book_together_btn')), findsOneWidget);
    expect(deniedPlatform.stopAllCalls, greaterThanOrEqualTo(1));
  });

  testWidgets(
      'Responsive layout at 360dp width with real in-route 1.3x textScaler has zero overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mockPlatform = _MockNearbyBookPlatform(
      status: const BleCapabilityStatus(
        bluetoothSupported: true,
        bluetoothEnabled: true,
        bleSupported: true,
        canScan: true,
        canAdvertise: true,
        androidSdkInt: 34,
        permissionGranted: true,
        missingPermissions: [],
      ),
    );

    await tester.pumpWidget(
      AlbumCapDoiApp(
        nearbyBookPlatform: mockPlatform,
        appBuilder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Prove 1.3x textScaler is genuinely active inside the rendered route!
    final camCtx = tester.element(find.byKey(const Key('cam_shutter_btn')));
    expect(MediaQuery.textScalerOf(camCtx).scale(10), closeTo(13.0, 0.01));

    // Check Kỷ niệm (+ Giữ chuỗi sheet) & Cuốn album & Hồ sơ (+ Bạn bè sheet) at 360dp x 1.3x
    await tester.tap(find.byKey(const Key('nav_memories_tab')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('memories_streak_bar')));
    await tester.tap(find.byKey(const Key('memories_streak_bar')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_book_tab')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('nav_camera_tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_profile_btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('open_friends_sheet_btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
