import '../../domain/entities/album.dart';
import '../../domain/entities/album_photo.dart';
import '../../domain/repositories/album_repository.dart';

/// Local G0 PoC repository serving 32 project-generated sample images and
/// synthetic metadata (no real personal photos, no remote backend calls).
class SampleAlbumRepository implements AlbumRepository {
  const SampleAlbumRepository();

  static const String sampleAlbumId = 'album_poc_001';
  static const String sampleCoupleId = 'couple_poc_001';

  static const List<({String title, String caption, String? location, String uploader})>
      _seeds = [
    (
      title: 'Đèn lồng Hội An',
      caption: 'Buổi tối đầu tiên đi bộ dọc sông Hoài sau cơn mưa nhẹ.',
      location: 'Hội An, Quảng Nam',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Rừng thông Đà Lạt sớm',
      caption: 'Sương còn phủ trên đồi, hai ly cà phê nóng trước 7 giờ sáng.',
      location: 'Đà Lạt, Lâm Đồng',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Bờ biển Phú Quốc',
      caption: 'Chiều lặng gió, ngồi nghe sóng và chụp cuộn phim đầu tiên.',
      location: 'Phú Quốc, Kiên Giang',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Cà phê thu Hà Nội',
      caption: 'Góc ban công nhỏ nhìn xuống hàng cây thay lá.',
      location: 'Hoàn Kiếm, Hà Nội',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Sương sớm Sa Pa',
      caption: 'Trời se lạnh nhưng mây mở ra ngay trước lúc rời thung lũng.',
      location: null,
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Hoàng hôn Nha Trang',
      caption: 'Màu cam cuối ngày kéo dài gần nửa tiếng trên mặt nước.',
      location: 'Nha Trang, Khánh Hòa',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Vịnh xanh buổi sáng',
      caption: 'Bầu trời trong vắt khi thuyền vừa rời bến.',
      location: 'Hạ Long, Quảng Ninh',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Tiệm sách ngày mưa',
      caption: 'Trú mưa hơn một tiếng và chọn chung hai cuốn truyện ngắn.',
      location: 'Quận 1, TP.HCM',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Chuyến tàu cuối tuần',
      caption: 'Ngồi cạnh cửa sổ nhìn cánh đồng lướt qua rất chậm.',
      location: null,
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Đồi chè buổi chiều',
      caption: 'Ánh nắng xiên qua từng luống chè xanh mướt.',
      location: 'Mộc Châu, Sơn La',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Đèn phố tối thứ Bảy',
      caption: 'Đi bộ qua cầu sau buổi chiếu phim muộn.',
      location: 'Đà Nẵng',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Ban công nhiều sao',
      caption: 'Tối trời quang, nghe nhạc nhẹ và ghi chú cho chuyến đi tới.',
      location: null,
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Tiệm bánh Chủ nhật',
      caption: 'Ổ bánh mì mới ra lò thơm khắp con hẻm nhỏ.',
      location: 'Phú Nhuận, TP.HCM',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Cầu gỗ yên tĩnh',
      caption: 'Buổi chiều ít người, nước hồ phẳng như gương.',
      location: 'Hồ Tuyền Lâm',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Chuyến phà chạng vạng',
      caption: 'Đứng trên boong nhìn ánh đèn bờ bên kia dần bật sáng.',
      location: 'Cần Thơ',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Vườn bách thảo',
      caption: 'Một buổi sáng chậm rãi không xem điện thoại.',
      location: 'Ba Đình, Hà Nội',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Đêm lửa trại',
      caption: 'Gió thung lũng hơi lạnh, ấm trà gừng chia làm đôi.',
      location: 'Lạc Dương, Lâm Đồng',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Gió cảng sớm',
      caption: 'Mùi muối biển và tiếng còi tàu từ xa.',
      location: 'Hải Phòng',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Cuộn phim mới rửa',
      caption: 'Ảnh hơi hạt nhưng giữ đúng cảm giác ngày hôm đó.',
      location: null,
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Đèo ven biển',
      caption: 'Dừng xe ngay khúc cua nhìn xuống vịnh xanh thẫm.',
      location: 'Vĩnh Hy, Ninh Thuận',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Con đường rặng tre',
      caption: 'Ánh nắng lọt qua tán lá tạo vệt dài trên mặt đất.',
      location: 'Ninh Bình',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Sân thượng chiều muộn',
      caption: 'Bầu trời chuyển tím chỉ trong vài phút.',
      location: 'Quận 3, TP.HCM',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Mũi hải đăng',
      caption: 'Leo hết bậc thang đá để kịp đón gió biển lộng.',
      location: 'Kê Gà, Bình Thuận',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Ánh đèn đêm cuối năm',
      caption: 'Phố lên đèn sớm, hai đứa mua hai cốc ca cao nóng.',
      location: null,
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Cầu vàng trong nắng',
      caption: 'Mây tan vừa đủ để thấy cả triền núi phía sau.',
      location: 'Bà Nà, Đà Nẵng',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Đầm phá sáng sớm',
      caption: 'Mặt nước đổi màu từ bạc sang xanh ngọc.',
      location: 'Tam Giang, Huế',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Tối nghe đĩa than',
      caption: 'Góc phòng nhỏ với ánh đèn bàn màu hổ phách.',
      location: null,
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Con hẻm phố cổ',
      caption: 'Tường vàng cũ và giàn hoa giấy rực nắng trưa.',
      location: 'Huế',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Thác nước cao nguyên',
      caption: 'Tiếng nước đổ vang cả khoảng rừng xanh mát.',
      location: 'Bảo Lộc, Lâm Đồng',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Bến tàu lúc chạng vạng',
      caption: 'Khung hình thứ 30 của tuyển tập kỷ niệm năm đầu.',
      location: 'Quy Nhơn, Bình Định',
      uploader: 'Minh (mẫu)',
    ),
    (
      title: 'Khung cửa giờ xanh',
      caption: 'Ảnh thứ 31 trong album (dùng kiểm thử giới hạn 30 ảnh/phiên Book).',
      location: 'Đà Lạt, Lâm Đồng',
      uploader: 'An (mẫu)',
    ),
    (
      title: 'Kỷ niệm tròn một năm',
      caption: 'Ảnh thứ 32 trong album (30 ảnh chỉ là giới hạn phiên Book, không phải quota album).',
      location: 'Hội An, Quảng Nam',
      uploader: 'Minh (mẫu)',
    ),
  ];

  @override
  Future<SharedAlbum> loadPrimaryAlbum() async {
    final startUtc = DateTime.utc(2025, 12, 27, 9, 30);
    final photos = List<AlbumPhoto>.generate(_seeds.length, (i) {
      final seed = _seeds[i];
      final numStr = (i + 1).toString().padLeft(2, '0');
      final captured = startUtc.add(Duration(days: i * 11, hours: (i * 3) % 12));
      return AlbumPhoto(
        id: 'media_poc_$numStr',
        albumId: sampleAlbumId,
        assetPath: 'assets/sample_photos/photo_$numStr.png',
        title: seed.title,
        caption: seed.caption,
        capturedAtUtc: captured,
        uploadedAtUtc: captured.add(const Duration(minutes: 15)),
        uploaderLabel: seed.uploader,
        locationLabel: seed.location,
      );
    }, growable: false);

    return SharedAlbum(
      id: sampleAlbumId,
      coupleId: sampleCoupleId,
      title: 'Cuốn album nhỏ của hai đứa',
      subtitle: 'Album chung mẫu · 32 ảnh kỷ niệm (phiên Book chọn tối đa 30 ảnh)',
      state: AlbumState.active,
      version: 1,
      membershipVersion: 1,
      anniversaryDate: DateTime.utc(2025, 12, 27),
      timezoneId: 'Asia/Ho_Chi_Minh',
      photos: photos,
    );
  }
}
