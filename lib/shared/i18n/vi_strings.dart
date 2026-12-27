/// Centralized Vietnamese UI copy aligned with the approved editorial guide (Section 2).
/// Warm, intimate, plain Vietnamese; zero engineering jargon in normal user flows.
class ViStrings {
  const ViStrings._();

  static const String appTitle = 'Album cặp đôi';
  static const String demoBanner = 'Bản thử nghiệm · Dữ liệu mẫu';
  static const String simulationBanner =
      'Mô phỏng · Chưa kết nối điện thoại khác';

  // Primary navigation tabs
  static const String tabMemories = 'Kỷ niệm';
  static const String tabCamera = 'Chụp ảnh';
  static const String tabBook = 'Cuốn album';

  // Core approved feature names
  static const String openBookTogether = 'Mở album cùng nhau';
  static const String watchRecap = 'Xem lại kỷ niệm';
  static const String keepStreak = 'Giữ chuỗi';
  static const String burnAlbum = 'Đốt album';
  static const String profileTitle = 'Hồ sơ và cài đặt';

  // Transparent scope disclaimers (honest G0 boundaries, no false security claims)
  static const String bleProximityDisclaimer =
      'Bluetooth chỉ nhận biết thiết bị ở gần; chưa xác định hai màn hình đã chạm.';
  static const String pocAuthDisclaimer =
      'Kết nối thử giữa hai máy bằng mã ghép tạm thời, chưa dùng tài khoản máy chủ.';
  static const String storageEstimateLabel = 'Ước tính dung lượng: 803 MB/năm';

  // Approved Burn Album confirmation copy (Section 2.4)
  static const String burnStep1Title = 'Khép lại cuốn album?';
  static const String burnStep1Body =
      'Hai bạn có chắc muốn khép lại cuốn album này không? Album chung chỉ bị xóa khi cả hai cùng xác nhận. Sau khi hoàn tất, thao tác không thể hoàn tác.';
  static const String burnLimitNote =
      'Ảnh đã tải về hoặc chụp màn hình có thể vẫn còn. Bản sao lưu được xóa theo thời hạn lưu giữ.';
  static const String burnStep2FirstBody =
      'Bạn xác nhận gửi yêu cầu đốt album? Kỷ niệm vẫn được giữ nguyên cho đến khi người ấy đồng ý. Bạn có thể hủy yêu cầu trước khi cả hai xác nhận.';
  static const String burnStep2SecondBody =
      'Người ấy đã đồng ý. Nếu bạn xác nhận, album chung sẽ bị khóa và tiến hành xóa. Bạn vẫn có thể chọn không tiếp tục.';
  static const String burnEndedKeepAlbum =
      'Yêu cầu đã kết thúc. Cuốn album vẫn được giữ nguyên.';
  static const String burnCompleted = 'Cuốn album đã khép lại.';
}
