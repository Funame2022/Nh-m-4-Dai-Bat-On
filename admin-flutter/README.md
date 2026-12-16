# BusCare Admin (Flutter)

Ứng dụng quản trị dành cho tài khoản **QUAN_LY**: quản lý xe, tài xế, bảo mẫu, phụ huynh, học sinh, tuyến/điểm dừng/phân công, duyệt nghỉ phép và báo nghỉ học sinh, giám sát chuyến và hộp thư phân công nhân sự.

## Yêu cầu

- Flutter SDK tương thích `pubspec.yaml`.
- Android SDK; backend BusCare đang chạy.

## Cấu hình API

Mặc định app dùng backend HTTPS đang triển khai:

```text
https://buscare-goong-replica.onrender.com
```

Chạy backend local trên Android Emulator:

```bash
flutter run --dart-define="GOONG_MAPTILES_KEY=<maptiles-key>" --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

Chạy trên thiết bị thật (cùng LAN với máy chạy backend):

```bash
flutter run --dart-define="GOONG_MAPTILES_KEY=<maptiles-key>" --dart-define="API_BASE_URL=http://<IP-LAN-máy-chạy-backend>:3000"
```

`10.0.2.2` chỉ dành cho Android emulator. Với thiết bị thật, thay placeholder bằng địa chỉ LAN của máy chạy backend (ví dụ `http://192.168.1.33:3000`); backend phải cho phép kết nối từ mạng đó. HTTP được bật cho bản debug; bản release phải dùng HTTPS và helper build từ chối `API_BASE_URL` HTTP. `API_BASE_URL` được đóng vào app khi build; nếu không truyền biến này, app dùng endpoint HTTPS ở trên. Nếu backend đang ở Render Free, sau 15 phút không có traffic dịch vụ tự ngủ và lần gọi đầu có thể mất khoảng một phút; đăng nhập chờ tối đa 90 giây. Muốn loại bỏ cold start cần dùng dịch vụ không tự ngủ.

Bản release phải dùng endpoint HTTPS riêng. Không commit credential, token hay secret vào mã nguồn/README.

## Cấu hình Goong Maps (lưu một lần, không mất khi rebuild)

Ứng dụng dùng MapLibre Flutter với Goong Maptiles để chọn vị trí điểm dừng và xem bản đồ tuyến. Key được lưu cục bộ vào `assets/goong_secret.local.json` (đã gitignore) nên build lại, `flutter clean`, `flutter run` hoặc build từ Android Studio vẫn giữ bản đồ. Truyền `--dart-define=GOONG_MAPTILES_KEY=...` nếu muốn (được ưu tiên hơn file cục bộ).

```bash
# Từ thư mục gốc repository, chạy một lần:
GOONG_MAPTILES_KEY='<maptiles-key>' bash scripts/set-goong-maptiles-key.sh

# Sau đó chạy/build trực tiếp không cần truyền key:
flutter run --dart-define="API_BASE_URL=http://<IP-LAN>:3000"
```

API Key dùng cho tìm kiếm/địa chỉ chỉ nằm ở backend (`GOONG_API_KEY`), không nhúng vào app. Khi chưa có Maptiles Key (chưa chạy script lưu key), ứng dụng vẫn build và các màn hình khác hoạt động, nhưng ô bản đồ hiển thị thông báo chưa cấu hình.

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

Chạy từ thư mục gốc repository:

```bash
bash scripts/build-flutter-apk.sh admin debug
API_BASE_URL=https://<api-domain-cua-ban> bash scripts/build-flutter-apk.sh admin release
```

APK debug: `build/app/outputs/flutter-apk/app-debug.apk`.
APK release: `build/app/outputs/flutter-apk/app-release.apk`.
Helper tự lưu `GOONG_MAPTILES_KEY` vào file cục bộ ở lần đầu và các lần sau đọc lại từ file, nên không cần truyền key mỗi lần build; nếu cả biến môi trường lẫn file cục bộ đều thiếu, helper dừng trước khi gọi Flutter. APK gồm đủ ABI arm, arm64 và x86_64 cho điện thoại lẫn emulator. Có thể override `API_BASE_URL` khi chạy local.

## Lưu ý

- Chỉ tài khoản `QUAN_LY` được đăng nhập; vai trò khác sẽ bị từ chối.
- Token được lưu bằng `flutter_secure_storage`; hồ sơ/theme không nhạy cảm vẫn dùng `SharedPreferences`.
- Không chạy seed demo hoặc trỏ ứng dụng vào production khi chưa cấu hình HTTPS/credential đúng.
