# BusCare Client (Flutter)

Ứng dụng dùng chung cho ba vai trò, đăng nhập cùng backend BusCare:

- **PHU_HUYNH**: theo dõi con, lộ trình/GPS, lịch sử điểm danh, báo nghỉ.
- **TAI_XE**: danh sách chuyến, bắt đầu/kết thúc chuyến, gửi GPS khi chuyến `DANG_CHAY`, xem đơn nghỉ và hộp thư phân công.
- **BAO_MAU**: danh sách chuyến, điểm danh lên/xuống xe, xem đơn nghỉ và hộp thư phân công.

## Yêu cầu

- Flutter SDK tương thích `pubspec.yaml`.
- Android SDK; backend BusCare đang chạy.

## Cấu hình API

Mặc định dùng Android emulator trỏ tới backend local:

```text
http://10.0.2.2:3000
```

Chạy trên thiết bị thật (cùng LAN với máy chạy backend):

```bash
flutter run --dart-define=API_BASE_URL=http://<IP-LAN-máy-chạy-backend>:3000
```

Bản release phải dùng endpoint HTTPS riêng. Không commit credential, token hay secret vào mã nguồn/README.

## Lệnh thường dùng

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Chạy debug trên emulator/thiết bị:

```bash
flutter run
# hoặc chỉ rõ backend LAN:
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000
```

## Build APK

```bash
flutter build apk --debug
flutter build apk --release --dart-define=API_BASE_URL=https://<api-domain-cua-ban>
```

APK debug: `build/app/outputs/flutter-apk/app-debug.apk`.
APK release: `build/app/outputs/flutter-apk/app-release.apk`.

## Lưu ý

- Ứng dụng tự phân nhánh giao diện sau đăng nhập theo `vaiTro`; tài khoản `QUAN_LY` được hướng sang ứng dụng Admin.
- Token được lưu bằng `flutter_secure_storage`; hồ sơ/theme không nhạy cảm vẫn dùng `SharedPreferences`.
- GPS của tài xế chỉ gửi khi ứng dụng đang mở và chuyến đang chạy; không có theo dõi nền.
- Điểm danh và kết thúc chuyến vẫn tuân thủ Safety Gate HTTP 409 của backend.
