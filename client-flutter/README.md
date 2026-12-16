# BusCare Client (Flutter)

Ứng dụng dùng chung cho ba vai trò, đăng nhập cùng backend BusCare:

- **PHU_HUYNH**: theo dõi con, lộ trình/GPS, lịch sử điểm danh, báo nghỉ.
- **TAI_XE**: danh sách chuyến, bắt đầu/kết thúc chuyến, gửi GPS khi chuyến `DANG_CHAY`, xem đơn nghỉ và hộp thư phân công.
- **BAO_MAU**: danh sách chuyến, điểm danh lên/xuống xe, xem đơn nghỉ và hộp thư phân công.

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

`10.0.2.2` chỉ dành cho Android emulator. Với thiết bị thật, thay placeholder bằng địa chỉ LAN của máy chạy backend (ví dụ `http://192.168.1.33:3000`); backend phải cho phép kết nối từ mạng đó. HTTP chỉ được bật cho bản debug, bản release phải dùng HTTPS. `API_BASE_URL` được đóng vào app khi build; nếu không truyền biến này, app dùng endpoint HTTPS ở trên. Nếu backend đang ở Render Free, sau 15 phút không có traffic dịch vụ tự ngủ và lần gọi đầu có thể mất khoảng một phút; đăng nhập chờ tối đa 90 giây. Muốn loại bỏ cold start cần dùng dịch vụ không tự ngủ.

Bản release phải dùng endpoint HTTPS riêng. Không commit credential, token hay secret vào mã nguồn/README.

## Cấu hình Goong Maps (lưu một lần, không mất khi rebuild) và GPS nền

Ứng dụng dùng MapLibre Flutter với Goong Maptiles. Key được lưu cục bộ vào `assets/goong_secret.local.json` (đã gitignore) nên build lại, `flutter clean`, `flutter run` hoặc build từ Android Studio vẫn giữ bản đồ. Truyền `--dart-define=GOONG_MAPTILES_KEY=...` nếu muốn (được ưu tiên hơn file cục bộ).

```bash
# Từ thư mục gốc repository, chạy một lần:
GOONG_MAPTILES_KEY='<maptiles-key>' bash scripts/set-goong-maptiles-key.sh

# Sau đó chạy/build trực tiếp không cần truyền key:
flutter run --dart-define="API_BASE_URL=http://<IP-LAN>:3000"
```

API Key dùng cho tìm kiếm/địa chỉ chỉ nằm ở backend (`GOONG_API_KEY`), không nhúng vào app. Tài xế cần cấp quyền vị trí và chấp nhận thông báo dịch vụ khi bắt đầu chuyến để GPS tiếp tục gửi trong nền. Khi chưa có Maptiles Key (chưa chạy script lưu key), app vẫn build nhưng bản đồ hiển thị thông báo chưa cấu hình.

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
bash scripts/build-flutter-apk.sh client debug
API_BASE_URL=https://<api-domain-cua-ban> bash scripts/build-flutter-apk.sh client release
```

APK debug: `build/app/outputs/flutter-apk/app-debug.apk`.
APK release: `build/app/outputs/flutter-apk/app-release.apk`.
Helper tự lưu `GOONG_MAPTILES_KEY` vào file cục bộ ở lần đầu và các lần sau đọc lại từ file, nên không cần truyền key mỗi lần build; nếu cả biến môi trường lẫn file cục bộ đều thiếu, helper dừng trước khi gọi Flutter. APK gồm đủ ABI arm, arm64 và x86_64 cho điện thoại lẫn emulator. Có thể override `API_BASE_URL` khi chạy local.

## Lưu ý

- Ứng dụng tự phân nhánh giao diện sau đăng nhập theo `vaiTro`; tài khoản `QUAN_LY` được hướng sang ứng dụng Admin.
- Token được lưu bằng `flutter_secure_storage`; hồ sơ/theme không nhạy cảm vẫn dùng `SharedPreferences`.
- GPS của tài xế chỉ gửi khi ứng dụng đang mở và chuyến đang chạy; không có theo dõi nền.
- Điểm danh và kết thúc chuyến vẫn tuân thủ Safety Gate HTTP 409 của backend.
