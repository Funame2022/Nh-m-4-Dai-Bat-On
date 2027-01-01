# BusCare Admin (Flutter)

Ứng dụng dành cho tài khoản **QUAN_LY**, **TAI_XE** và **BAO_MAU**. Sau đăng nhập, mỗi vai trò được chuyển tới giao diện riêng: quản lý dữ liệu và giám sát chuyến; tài xế xem chuyến, dẫn đường và gửi GPS; bảo mẫu xem chuyến và điểm danh. Backend vẫn kiểm tra quyền cho từng thao tác.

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

Ứng dụng dùng MapLibre Flutter với Goong Maptiles để chọn vị trí điểm dừng và xem bản đồ tuyến. Clone mới dùng key mặc định trong `assets/goong_map_config.json`, không cần `.env`. Có thể truyền `--dart-define=GOONG_MAPTILES_KEY=...` hoặc lưu override riêng trong `assets/goong_secret.local.json`.

```bash
# Tùy chọn: lưu key Maptiles riêng cục bộ:
GOONG_MAPTILES_KEY='<maptiles-key>' bash scripts/set-goong-maptiles-key.sh

# Clone mới chạy không cần .env hoặc key Maptiles riêng:
flutter run --dart-define="API_BASE_URL=http://<IP-LAN>:3000"
```

Maptiles Key là key client-side và sẽ có trong APK; giới hạn quota tại Goong. API Key dùng cho tìm kiếm/địa chỉ (`GOONG_API_KEY`) chỉ nằm ở backend, không nhúng vào app.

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
Helper mặc định dùng Maptiles Key đi kèm dự án, không cần `.env`; biến môi trường hoặc file local chỉ dùng để override. APK gồm đủ ABI arm, arm64 và x86_64 cho điện thoại lẫn emulator. Có thể override `API_BASE_URL` khi chạy local.

## Lưu ý

- Tài khoản `PHU_HUYNH` không đăng nhập được vào Admin; phụ huynh tiếp tục dùng App Client. Luồng đăng nhập nhân viên trên Client còn được duy trì tạm thời trong giai đoạn chuyển đổi.
- Tài khoản nhân viên tự hết phiên sau 10 phút không hoạt động. Tài xế cần cấp quyền vị trí chính xác; Android yêu cầu quyền nền/foreground service để tiếp tục gửi GPS khi app chạy nền.
- Token được lưu bằng `flutter_secure_storage`; hồ sơ/theme không nhạy cảm vẫn dùng `SharedPreferences`.
- Không có tài khoản mẫu mặc định; cần dùng tài khoản do quản lý tạo và bảo đảm endpoint production dùng HTTPS.
