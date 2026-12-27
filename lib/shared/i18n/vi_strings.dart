/// Centralized Vietnamese UI copy aligned with Album Cặp Đôi v1.3 Handoff Spec.
/// No internal engineering jargon ("P0", "seq", "RLS", "Luồng A/D") in user-facing copy.
class ViStrings {
  const ViStrings._();

  static const String appTitle = 'Album cặp đôi';
  static const String mockHeaderLabel = 'MÔ PHỎNG GIAO DIỆN · Dữ liệu mẫu';
  static const String openBookTogether = 'Mở album cùng nhau';
  static const String simulationBanner =
      'Mô phỏng – chưa kết nối điện thoại khác';
  static const String bleProximityDisclaimer =
      'Bluetooth chỉ ước lượng khoảng cách gần, không bảo đảm hai màn hình chạm vật lý như NFC/UWB.';
  static const String pocAuthDisclaimer =
      'Phiên thử nghiệm dùng mã cặp một lần để ghép an toàn cục bộ, chưa kết nối tài khoản máy chủ.';
  static const String burnWarningPrompt =
      'Hai bạn có chắc muốn khép lại cuốn album này không? Khi cả hai xác nhận độc lập, album chung sẽ bị khóa và xóa trên mọi màn hình, không thể hoàn tác.';
  static const String burnHonestLimit =
      'Lưu ý trung thực: bản sao đã lưu về máy hoặc ảnh chụp màn hình không thể tự biến mất.';
  static const String storageEstimateLabel = '~803 MB/năm (mô phỏng)';
}
