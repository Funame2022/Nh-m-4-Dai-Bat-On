# BusCare Admin (Flutter)

Ứng dụng quản trị dành cho tài khoản **QUAN_LY**: quản lý xe, tài xế, bảo mẫu, phụ huynh, học sinh, tuyến/điểm dừng/phân công, duyệt nghỉ phép và báo nghỉ học sinh, giám sát chuyến và hộp thư phân công nhân sự.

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

- Chỉ tài khoản `QUAN_LY` được đăng nhập; vai trò khác sẽ bị từ chối.
- Token được lưu bằng `flutter_secure_storage`; hồ sơ/theme không nhạy cảm vẫn dùng `SharedPreferences`.
- Không chạy seed demo hoặc trỏ ứng dụng vào production khi chưa cấu hình HTTPS/credential đúng.
