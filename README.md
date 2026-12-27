# Album cặp đôi — Android PoC G0

Bản thử nghiệm kỹ thuật (**G0 · Proof of Concept**) cho sản phẩm **Album cặp đôi** theo tài liệu **Album-cap-doi-Kien-truc-v1.1.pdf**.
Mục tiêu của chặng G0: kiểm chứng trải nghiệm mở album chung và chế độ cuốn sách hai màn hình (**Book mode**) trên Android (ghép chủ động hai máy qua BLE foreground, xác thực challenge-response dùng một lần, hiệu chỉnh cảm biến chuyển động tương đối, lật trang đồng bộ `PREPARE -> READY_ACK -> COMMIT`, giới hạn tối đa **30 ảnh/phiên** và chế độ mô phỏng một máy).

> **Lưu ý phạm vi G0:** Đây là bản PoC kỹ thuật với 32 ảnh mẫu do dự án tự tạo (không chứa ảnh cá nhân, không dùng bí mật thật). Các hạng mục production như Supabase Auth, PostgreSQL RLS, Private Storage, Recap scheduler, Daily Streak server và Đốt album thuộc các chặng **G1–G6**; các interface domain đã được giữ sẵn nhưng **không** chạy xóa dữ liệu hay đăng nhập thật ở G0.

---

## 1. Cấu trúc mã nguồn (feature-first theo Sơ đồ 2 · V1.1)

```text
album_cap_doi/
  assets/sample_photos/          # 32 ảnh PNG mẫu tự tạo (720x900)
  lib/
    main.dart
    app/                         # app.dart, router.dart
    core/                        # config, auth (PoC), error, logging, permissions, secure_cache, net
    shared/                      # theme, i18n, widgets
    features/
      album/                     # domain, data (SampleAlbumRepository), presentation
      book_mode/                 # domain, protocol, gesture, simulation, data, presentation
      pairing/                   # V1.1 domain contracts (G1)
      recap/                     # V1.1 calendar-month rules & contracts (G4)
      streak/                    # V1.1 personal/couple streak rules & contracts (G4)
      burn_album/                # V1.1 dual-vote atomic commit contract (G5, tắt ở G0)
      privacy/                   # V1.1 transparent privacy disclosures
  plugins/nearby_book/
    lib/                         # nearby_book.dart, events.dart (MethodChannel + EventChannel)
    android/.../NearbyBookPlugin.kt  # BLE Central/Peripheral, GATT chunk framing, Motion sensors
    ios/NearbyBookPlugin.swift       # Placeholder kiến trúc cho chặng macOS/Xcode
  test/
    unit/                        # Consent, 30/31 manifest, prefetch, gesture, protocol, permissions, V1.1 rules
    widget/                      # Album, Book entry, Simulation, manual/gesture flip, Exit & permission denied
    integration/                 # Two-device loopback end-to-end flow
  integration_test/              # Two-device flow suite
```

---

## 2. Yêu cầu môi trường (Prerequisites)

- **Flutter:** `3.50.4` (stable), Dart `3.14.4`
- **JDK:** OpenJDK 17 (Temurin 17)
- **Android SDK:** `platform-tools`, `platforms;android-36`, `build-tools;36.0.0`, `ndk;28.2.13676358`
- **Android mục tiêu:** `minSdk = 24` (Android 7.0+), `compileSdk = 36`, `targetSdk = 36`
- **Cấu hình an toàn Windows (`android/gradle.properties`):** `org.gradle.workers.max=2`, `org.gradle.parallel=false`, `org.gradle.daemon=false`, `-Xmx2G`.

Kiểm tra môi trường:

```powershell
flutter doctor -v
flutter devices
```

---

## 3. Lệnh kiểm thử & Build APK

```powershell
# Chạy từ thư mục gốc dự án (nơi chứa pubspec.yaml)

# 1. Kiểm tra phân tích tĩnh (app + plugin)
Push-Location plugins\nearby_book
flutter analyze
flutter test
Pop-Location
flutter analyze

# 2. Chạy toàn bộ unit test, widget test và two-device loopback test
flutter test -r expanded

# 3. Build APK Android cài thử (debug, không tạo khóa release production)
flutter build apk --debug
```

Đường dẫn APK sau khi build:

```text
build\app\outputs\flutter-apk\app-debug.apk
```

Kiểm tra SHA-256 trên PowerShell:

```powershell
Get-FileHash "build\app\outputs\flutter-apk\app-debug.apk" -Algorithm SHA256
```

---

## 4. Cài đặt APK trên điện thoại Android

### Cách A — Cài qua ADB (USB Debugging)

```powershell
adb devices
adb install -r "build\app\outputs\flutter-apk\app-debug.apk"
```

### Cách B — Chép trực tiếp file APK vào điện thoại

1. Chép `app-debug.apk` sang bộ nhớ điện thoại Android.
2. Mở file bằng Trình quản lý tệp và cấp quyền cài từ nguồn ngoài (chỉ cho bản thử nghiệm).
3. Ứng dụng hiển thị với tên **Album cặp đôi** (`applicationId: com.albumcapdoi.poc.album_cap_doi`).

---

## 5. Hướng dẫn dùng thử

### A. Chế độ Mô phỏng một máy (xem UI & state machine)

1. Mở app -> xem 32 ảnh mẫu với ngày giờ và địa điểm tùy chọn.
2. Bấm **Mở album cùng nhau** -> chọn **Mô phỏng 1 máy**.
3. Chọn **Trang trái/Trang phải** và số ảnh trong phiên (`30 ảnh`, `29 ảnh (số lẻ)` hoặc `5 ảnh`) -> bấm **Mở Mô phỏng**.
4. Màn hình luôn hiện banner rõ ràng: **"Mô phỏng – chưa kết nối điện thoại khác"**.
5. Dùng thử:
   - Mũi tên **Trang trước / Trang sau** (lật thủ công dự phòng).
   - **Úp–Mở mô phỏng** (đi qua đúng bộ lọc & state machine `READY -> CLOSED -> OPEN_FLIPPING -> READY`).
   - **Giả lập mất kết nối / Kết nối lại** (kiểm chứng đóng băng trang đã chốt ở trạng thái `PAUSED` và đồng bộ lại `RESYNC_REQ/RESYNC_ACK`).
   - **Thoát** để quay về album sạch sẽ mà không làm thay đổi ảnh gốc.

### B. Thử nghiệm ghép 2 điện thoại Android thật (BLE foreground)

Cần **2 điện thoại Android vật lý** hỗ trợ Bluetooth Low Energy và đang bật Bluetooth (cùng ở gần nhau).

1. Trên **Máy 1**: bấm **Mở album cùng nhau** -> chọn **2 máy thật (BLE)** -> **Người A (An)** -> vai trò **Phát (Peripheral)** -> **Trang trái** -> nhập mã cặp dùng một lần (ví dụ `PAIR26`) -> bấm **Bắt đầu ghép (BLE)** và cấp quyền Bluetooth khi hệ điều hành hỏi.
2. Trên **Máy 2**: bấm **Mở album cùng nhau** -> chọn **2 máy thật (BLE)** -> **Người B (Minh)** -> vai trò **Quét (Central)** -> **Trang phải** -> nhập **cùng mã `PAIR26`** -> bấm **Bắt đầu ghép (BLE)** và cấp quyền Bluetooth.
3. Khi cả hai xác thực challenge-response qua GATT thành công -> đặt hai máy ở tư thế mở phẳng -> bấm **Hiệu chỉnh góc nghỉ** trên từng máy.
4. Thử các kịch bản nghiệm thu G0 trên 2 máy thật:
   - Cả hai cùng bấm và nhập đúng mã -> vào `READY`, thử úp–mở và thử mũi tên lật thủ công.
   - Chỉ 1 máy bấm -> không bao giờ vào Book mode.
   - Hai máy chọn cùng **Người A** -> bị từ chối (`sameUserNotAllowed`).
   - Nhập sai mã cặp -> bị từ chối (`invalidChallengeProof`).
   - Tắt Bluetooth hoặc đưa 1 máy ra nền / khóa màn hình -> dừng BLE & sensor ngay lập tức, máy còn lại giữ trang đã chốt ở `PAUSED` và không tự khởi động lại ghép khi mở app lại.

---

## 6. Giới hạn cần minh bạch

- **BLE RSSI không phải chạm vật lý:** RSSI chỉ là tín hiệu ước lượng khoảng cách gần, không thể bảo đảm hai màn hình đang chạm nhau như NFC/UWB.
- **Xác thực PoC G0:** Mã cặp dùng một lần + challenge-response SHA-256 qua GATT dùng để chống ghép nhầm và replay trong PoC, không thay thế xác thực tài khoản và server consent của G1/G3.
- **Không có thiết bị Android vật lý gắn sẵn lúc build:** Các bài unit test, widget test và two-device loopback test đã chạy PASS tự động; phần sóng BLE thật và cảm biến vật lý trên 2 điện thoại Android cần nghiệm thu trực tiếp trước khi chuyển sang G3.
- **iOS:** Cần môi trường macOS/Xcode và iPhone thật ở chặng tiếp theo.
