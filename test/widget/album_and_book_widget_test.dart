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
      'v1.3 3-Tab Shell (Camera -> Kỷ niệm -> Book Mô phỏng -> flip to odd endpaper -> Exit)',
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

    // 1. Default tab is Camera (center), with honest mock label + status pill + shutter
    expect(find.text(ViStrings.mockHeaderLabel), findsOneWidget);
    expect(find.byKey(const Key('camera_status_pill')), findsOneWidget);
    expect(find.byKey(const Key('cam_shutter_btn')), findsOneWidget);
    expect(find.byKey(const Key('camera_history_bar')), findsOneWidget);

    // 2. Switch to Left tab (Kỷ niệm): real T2..CN calendar + 9-month Recap reminder
    await tester.tap(find.byKey(const Key('nav_memories_tab')));
    await tester.pumpAndSettle();
    expect(find.text('T2'), findsOneWidget);
    expect(find.text('CN'), findsOneWidget);
    expect(find.byKey(const Key('recap_reminder_card')), findsOneWidget);
    expect(find.text('Xem lại'), findsOneWidget);

    // 3. Switch to Right tab (Book) -> Mở album cùng nhau -> Cancel -> Re-open -> Mô phỏng 5 ảnh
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
    await tester.tap(find.text('Mô phỏng 1 máy'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('5 ảnh (test nhanh)'));
    await tester.tap(find.text('5 ảnh (test nhanh)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('book_entry_confirm_btn')));
    await tester.tap(find.byKey(const Key('book_entry_confirm_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    // 4. Simulation banner & Cặp trang 1 / 3 visible (no raw seq jargon)
    expect(find.byKey(const Key('simulation_banner')), findsOneWidget);
    expect(find.text(ViStrings.simulationBanner), findsOneWidget);
    expect(find.textContaining('Cặp trang 1 / 3'), findsOneWidget);

    // 5. Flip via manual Next to 2/3, then simulated fold-open to 3/3 (odd closing endpaper)
    await tester.tap(find.byKey(const Key('book_next_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.textContaining('Cặp trang 2 / 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sim_gesture_next_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.textContaining('Cặp trang 3 / 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sim_switch_side_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Trang gấp cuối phiên'), findsOneWidget);

    // Next disabled at end of list (no wrap-around)
    final nextBtn =
        tester.widget<ButtonStyleButton>(find.byKey(const Key('book_next_btn')));
    expect(nextBtn.onPressed, isNull);

    // 6. Disconnect -> Tạm dừng -> Reconnect -> Sẵn sàng đọc -> Exit cleanly
    await tester.tap(find.byKey(const Key('sim_disconnect_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Tạm dừng · Mất kết nối'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sim_disconnect_btn')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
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
    await tester.tap(find.text('Quay về an toàn'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('open_book_together_btn')), findsOneWidget);
    expect(deniedPlatform.stopAllCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('Responsive layout at 360dp width with 1.3x fontScale has zero overflow',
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
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 740),
          textScaler: TextScaler.linear(1.3),
        ),
        child: AlbumCapDoiApp(nearbyBookPlatform: mockPlatform),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Check Kỷ niệm (+ Streak sheet) & Book & Profile (+ Friends sheet) at 360dp x 1.3 fontScale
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
