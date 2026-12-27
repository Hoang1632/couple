import 'package:nearby_book/nearby_book.dart';

/// Result of inspecting or requesting Android BLE permissions & hardware support.
class BlePermissionCheckResult {
  const BlePermissionCheckResult({
    required this.status,
    required this.canProceed,
    required this.guidanceMessage,
  });

  final BleCapabilityStatus status;
  final bool canProceed;
  final String guidanceMessage;
}

/// Requests BLE permissions ONLY when the user explicitly taps "Mở album cùng nhau".
/// Provides safe Vietnamese guidance when denied or unsupported.
class BlePermissionService {
  BlePermissionService(this._platform);

  final NearbyBookPlatform _platform;

  Future<BlePermissionCheckResult> checkOnly() async {
    final status = await _platform.checkCapabilities();
    return _evaluate(status);
  }

  Future<BlePermissionCheckResult> requestForBookMode() async {
    final initial = await _platform.checkCapabilities();
    if (!initial.bluetoothSupported || !initial.bleSupported) {
      return _evaluate(initial);
    }
    if (!initial.permissionGranted) {
      final afterRequest = await _platform.requestBlePermissions();
      return _evaluate(afterRequest);
    }
    return _evaluate(initial);
  }

  BlePermissionCheckResult _evaluate(BleCapabilityStatus status) {
    if (!status.bluetoothSupported || !status.bleSupported) {
      return BlePermissionCheckResult(
        status: status,
        canProceed: false,
        guidanceMessage:
            'Thiết bị này không hỗ trợ Bluetooth Low Energy (BLE). '
            'Bạn vẫn có thể xem album hoặc dùng chế độ Mô phỏng một máy.',
      );
    }
    if (!status.permissionGranted) {
      final sdkNote = status.androidSdkInt >= 31
          ? 'Android 12+ yêu cầu quyền Thiết bị lân cận (Bluetooth Scan/Advertise/Connect).'
          : 'Android 11 trở xuống yêu cầu quyền Vị trí để quét BLE cục bộ (không gửi GPS lên máy chủ).';
      return BlePermissionCheckResult(
        status: status,
        canProceed: false,
        guidanceMessage:
            'Chưa cấp quyền Bluetooth cần thiết. $sdkNote '
            'Vui lòng cấp quyền trong Cài đặt hoặc chọn Mô phỏng một máy.',
      );
    }
    if (!status.bluetoothEnabled) {
      return BlePermissionCheckResult(
        status: status,
        canProceed: false,
        guidanceMessage:
            'Bluetooth đang tắt. Hãy bật Bluetooth trên cả hai điện thoại rồi bấm thử lại.',
      );
    }
    if (!status.canScan && !status.canAdvertise) {
      return BlePermissionCheckResult(
        status: status,
        canProceed: false,
        guidanceMessage:
            'Thiết bị hiện không thể quét hoặc phát tín hiệu BLE. '
            'Hãy kiểm tra cài đặt Bluetooth hoặc dùng chế độ Mô phỏng.',
      );
    }
    return BlePermissionCheckResult(
      status: status,
      canProceed: true,
      guidanceMessage: status.canAdvertise
          ? 'Sẵn sàng BLE (hỗ trợ cả phát tín hiệu và quét).'
          : 'Sẵn sàng BLE (chỉ hỗ trợ vai trò Quét / Central; máy còn lại hãy chọn Phát tín hiệu).',
    );
  }
}
