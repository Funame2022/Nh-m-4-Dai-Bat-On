# BusCare – Hệ Thống Đưa Đón Học Sinh Bằng Xe Trường

**Nền tảng quản lý và giám sát đưa đón học sinh an toàn**: kết nối **Quản trị viên nhà trường**, **Tài xế**, **Bảo mẫu** và **Phụ huynh** theo thời gian thực qua định vị GPS, lộ trình điểm dừng và **cơ chế điểm danh hai chiều chống bỏ quên học sinh trên xe**.

INT4211 – Lập trình trên các thiết bị di động · HK261 · Đồ án cuối kỳ · **Đề 07** · **Nhóm Tứ Đại Bất Ổn**

| | |
|---|---|
| API đang chạy | **[https://buscare-goong-replica.onrender.com](https://buscare-goong-replica.onrender.com)** (kiểm tra: [`/health`](https://buscare-goong-replica.onrender.com/health)) |
| Kho lưu trữ chính | [github.com/Funame2022/Nh-m-4-Dai-Bat-On](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On) |
| Cơ sở dữ liệu | PostgreSQL trên Supabase (Pooler IPv4) |
| Tài liệu vận hành | [HDSD_App_Admin_DiemDanh.md](HDSD_App_Admin_DiemDanh.md) |

## Cấu trúc dự án

Toàn bộ mã nguồn được tổ chức theo mô hình Monorepo trên kho lưu trữ của nhóm:

| Thư mục | Nội dung | Công nghệ |
|---|---|---|
| [`admin-flutter/`](admin-flutter/) | Ứng dụng cho **Quản trị viên**, **Tài xế** và **Bảo mẫu** (phân nhánh theo vai trò sau đăng nhập) | Flutter, Dart, `flutter_secure_storage`, `geolocator` |
| [`client-flutter/`](client-flutter/) | Ứng dụng dành cho **Phụ huynh**; luồng nhân viên cũ còn duy trì tạm thời trong giai đoạn chuyển đổi | Flutter, Dart, `flutter_secure_storage` |
| [`backend/`](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On/tree/main/backend) | REST API dùng chung cho các ứng dụng | Node.js + Express, PostgreSQL (`pg`), JWT, deploy Render |
| [`designs/`](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On/tree/main/designs) | Sơ đồ thiết kế Use Case, ERD và tài liệu phân tích | Draw.io / PNG / DOCX |

## Thành viên & Phân công công việc

| STT | Mã SV | Họ và tên | Vai trò & Nhiệm vụ phụ trách | Số Commit | Hệ số |
| :---: | :---: | :--- | :--- | :---: | :---: |
| 1 | `241A310088` | **Nguyễn Doãn Hoàng Khánh** *(Nhóm trưởng)* | **Backend & Database:** Thiết kế CSDL PostgreSQL Supabase ($\ge 8$ bảng có khóa ngoại); viết REST API (Node.js + Express), xác thực JWT; điểm nhấn kỹ thuật từ chối kết thúc chuyến khi chưa điểm danh đủ học sinh; deploy Backend lên Render Web Service | 22 | 1,0 |
| 2 | `231A010025` | **Nguyễn Thịnh Phú** | **App Admin (Android – Java):** Màn hình Đăng nhập & phân quyền vai trò; quản lý xe, tài xế, tuyến đường và xếp học sinh vào điểm dừng; màn hình giám sát chuyến đi thời gian thực; báo cáo thống kê kèm biểu đồ MPAndroidChart | 18 | 1,0 |
| 3 | `231A011125` | **Đỗ Thắng Lợi** | **App Admin (Android) & API Client:** Chức năng điểm danh lên/xuống xe tại từng điểm dừng; tích hợp Retrofit 2 + Gson gọi API; xử lý 3 trạng thái mạng (đang tải / thành công / lỗi); đóng gói APK release App Admin | 16 | 1,0 |
| 4 | `231A010408` | **K' Khoa** | **App Client (Flutter – Dart):** Ứng dụng dành cho Phụ huynh; đăng nhập, lưu token (`shared_preferences`), Scaffold + Navigation; theo dõi vị trí xe trên bản đồ & xem lịch trình con; nhận thông báo lên/xuống xe, đăng ký báo nghỉ có lý do; đóng gói APK release App Client | 17 | 1,0 |

## Tài khoản mẫu cho phát triển cục bộ

Dữ liệu mẫu chỉ dùng cho môi trường phát triển cục bộ, được nạp qua `backend/src/seed.js`. Mật khẩu quản trị do người chạy seed tự đặt qua biến môi trường `DEMO_SEED_PASSWORD`; không chạy seed với `DATABASE_URL` production. Hai tài khoản nhân sự demo đã được đặt lại mật khẩu bằng script có allowlist; chỉ dùng cho mục đích trình diễn.

| Vai trò | Mã vai trò | Email đăng nhập | Mật khẩu | Phạm vi chức năng |
| :--- | :---: | :--- | :---: | :--- |
| **Quản trị viên** | `QUAN_LY` | `admin@xetruong.vn` | `DEMO_SEED_PASSWORD` | Quản lý xe, tuyến đường, học sinh, giám sát chuyến và xem báo cáo |
| **Tài xế** | `TAI_XE` | `taixe@xetruong.vn` | `12345678` (demo) | Tiếp nhận ca xe, bắt đầu/kết thúc chuyến, phát tọa độ GPS Live |
| **Bảo mẫu** | `BAO_MAU` | `baomau@xetruong.vn` | `12345678` (demo) | Điểm danh học sinh lên/xuống xe tại từng điểm dừng, xem đơn báo nghỉ |

**Công tắc demo tài xế:** Admin bật/tắt tại **Tài khoản và cài đặt → Chế độ demo**. Mặc định tắt và trạng thái được lưu ở backend. Khi bật trên backend demo riêng, hệ thống bỏ kiểm tra giấy tờ thật của tài xế; khi tắt, yêu cầu lại đầy đủ hồ sơ, giấy tờ và GPLX đã xác minh. Cả hai chế độ vẫn yêu cầu tài khoản hoạt động, hạng GPLX mô phỏng khớp xe, checklist/chốt chuyến, nhân sự và các cổng an toàn. Không bật trên production hoặc dùng để chở học sinh ngoài đời.

Backend demo phải dùng database riêng tên `buscare_demo`, host database phải khớp `BUSCARE_DEMO_DATABASE_HOST`, `BUSCARE_DEPLOYMENT_ENV=demo`, `BUSCARE_DEMO_SWITCH_ALLOWED=true` và `NODE_ENV` khác `production`. Build APK demo trỏ đúng URL backend demo, ví dụ: `flutter build apk --dart-define=API_BASE_URL=https://<demo-api-host>`. Không thay URL production bằng backend demo.

Render demo uses the free Singapore web service and PostgreSQL resources defined in [`render.yaml`](render.yaml); the database allows internal Render connections only. Its `render-demo` TLS mode is restricted to that isolated database because Render's internal certificate is not trusted by the local CA bundle; traffic remains TLS-encrypted. On its first start, the demo backend bootstraps the empty database from `backend/schema.sql` and seeds sample accounts once. Render generates the seed password and JWT secret. The seed password is visible in the demo service's Render Environment page. After the first healthy start, disable `BUSCARE_DEMO_BOOTSTRAP` and `ENABLE_DEMO_SEED` and clear `DEMO_SEED_PASSWORD` in Render so database initialization stays one-time. The free PostgreSQL database expires after 30 days, so export it or move it to a paid plan before then if the demo must persist.

---

# Phân tích & Thiết kế hệ thống

**Điểm nhấn kỹ thuật của Đề 07:**
- ① **Ràng buộc an toàn chống bỏ quên học sinh (Safety Gate – HTTP 409):** Máy chủ kiểm tra đối soát trạng thái điểm danh hai chiều (`LEN_XE` và `XUONG_XE`). Nếu vẫn còn học sinh đã lên xe nhưng chưa điểm danh xuống xe, hệ thống chặn thao tác kết thúc chuyến và trả về mã lỗi `409 Conflict` kèm danh sách học sinh còn sót lại để hiển thị cảnh báo khẩn cấp trên ứng dụng.
- ② **Giám sát hành trình GPS thời gian thực:** Xe đang vận hành (`DANG_CHAY`) liên tục cập nhật tọa độ định vị lên máy chủ để Quản lý và Phụ huynh theo dõi trực quan lộ trình và trạng thái đưa đón con em.

## 1. Tác nhân hệ thống

| Tác nhân | Ứng dụng sử dụng | Vai trò & Quyền hạn |
| :--- | :--- | :--- |
| **Phụ huynh** (`PHU_HUYNH`) | App Client (Flutter) | Đăng nhập & lưu phiên, xem lộ trình & điểm dừng, theo dõi vị trí xe (GPS), nhận thông báo lên/xuống xe, báo nghỉ cho con, xem lịch sử chuyến đi |
| **Tài xế** (`TAI_XE`) | App Admin (Flutter) – chế độ tài xế | Xem chuyến được giao, bắt đầu/kết thúc chuyến, dẫn đường, gửi GPS và xem hộp thư/đơn nghỉ |
| **Bảo mẫu** (`BAO_MAU`) | App Admin (Flutter) – chế độ bảo mẫu | Xem chuyến được giao, điểm danh `LEN_XE`/`XUONG_XE`, xem hộp thư/đơn nghỉ |
| **Quản trị viên** (`QUAN_LY`) | App Admin (Flutter) – chế độ quản lý | Quản lý xe & hạn đăng kiểm, tuyến & điểm dừng, học sinh, duyệt nghỉ phép/báo nghỉ, giám sát chuyến đi và xem báo cáo |

Mọi quy tắc nghiệp vụ (xác thực JWT, phân quyền vai trò, kiểm tra ràng buộc kết thúc chuyến) do **máy chủ** quyết định tập trung.

## 2. Sơ đồ Use Case

![Sơ đồ Use Case Hệ thống Đưa đón Học sinh](designs/usecase.png.png)
## 3. Mô tả các Use Case quan trọng

<details>
<summary><b>UC-01. Đăng nhập và phân quyền theo vai trò</b> (Tất cả tác nhân)</summary>

- **Tiền điều kiện:** Người dùng đã có tài khoản hợp lệ trong hệ thống.
- **Luồng chính:**
  1. Nhập email và mật khẩu; ứng dụng kiểm tra dữ liệu rỗng và định dạng email.
  2. Máy chủ đối chiếu email và mật khẩu mã hóa `bcryptjs` trong cơ sở dữ liệu.
  3. Máy chủ trả về JWT token kèm thông tin hồ sơ và `vai_tro`.
  4. Ứng dụng lưu token (`shared_preferences` / `SharedPreferences`) và điều hướng vào màn hình chức năng tương ứng với từng vai trò.
- **Luồng lỗi:** Sai thông tin đăng nhập → trả về HTTP `401 Unauthorized` · Token hết hạn → Interceptor tự động đăng xuất và đưa về màn hình Đăng nhập.
- **API:** `POST /api/auth/login`
</details>

<details>
<summary><b>UC-02. Quản lý tuyến, điểm dừng và phân bổ học sinh</b> (Quản trị viên)</summary>

- **Tiền điều kiện:** Đã đăng nhập với quyền Quản trị viên (`QUAN_LY`).
- **Luồng chính:**
  1. Quản lý thêm/sửa thông tin xe (biển số, sức chứa, hạn đăng kiểm), tài xế, bảo mẫu.
  2. Tạo tuyến đường, thiết lập danh sách điểm dừng theo thứ tự (`thu_tu`, tọa độ, giờ dự kiến).
  3. Xếp học sinh vào tuyến và điểm dừng tương ứng theo chiều đón/trả; tạo chuyến đi theo ngày.
- **API:** `GET /api/quan-ly/tong-quan`, `GET / POST /api/quan-ly/tuyen`, `GET / POST /api/quan-ly/hoc-sinh`, `POST /api/quan-ly/chuyen-di`
- **Lập chuyến trên Admin:** chọn ngày bằng lịch hoặc nhập `DD/MM/YYYY` (tự chèn dấu `/` và có Date Picker), chọn Đón sáng/Trả chiều, xem trước tình trạng nhân sự/điểm dừng/học sinh qua `GET /api/quan-ly/tuyen/:id/chuyen-di/kiem-tra?ngay=YYYY-MM-DD&chieu=...` trước khi tạo. Backend vẫn kiểm tra lại và trả `409` kèm chuyến hiện có nếu bị trùng.
</details>

<details>
<summary><b>UC-03. Vận hành chuyến đi và phát tọa độ GPS</b> (Tài xế) · điểm nhấn ②</summary>

- **Tiền điều kiện:** Tài xế có chuyến đi ở trạng thái `CHUA_CHAY`.
- **Luồng chính:**
  1. Quản lý chốt cấu hình chuyến; chỉ tài xế được phân công mới có thể bấm **Bắt đầu chuyến**.
  2. Máy chủ chặn bắt đầu nếu nhân sự có đơn nghỉ đang chờ/đã duyệt hoặc báo vắng bảo mẫu chưa được quản lý xử lý.
  3. Nếu thiếu bảo mẫu, quản lý ghi nhận thay bảo mẫu hoặc duyệt chế độ tài xế tự vận hành cho riêng chuyến đó; quyết định được lưu vết.
  4. Ứng dụng kích hoạt dịch vụ GPS Live Tracking, định kỳ gửi tọa độ (`vi_do`, `kinh_do`) lên máy chủ.
  5. Khi hoàn tất hành trình, tài xế bấm **Kết thúc chuyến** để chốt ca xe sang `HOAN_THANH` và tắt phát GPS.
- **API:** `GET /api/van-hanh/chuyen-hom-nay`, `POST /api/van-hanh/chuyen/:id/bat-dau`, `POST /api/van-hanh/chuyen/:id/ket-thuc`; báo vắng: `POST /api/van-hanh/chuyen/:id/bao-vang-bao-mau`; quyết định quản lý: `POST /api/quan-ly/chuyen-di/:id/xu-ly-nhan-su`.
</details>

<details>
<summary><b>UC-04. Điểm danh lên/xuống xe & Cảnh báo an toàn</b> (Bảo mẫu / Tài xế) · điểm nhấn ①</summary>

- **Tiền điều kiện:** Chuyến đi đang ở trạng thái `DANG_CHAY`.
- **Luồng chính:**
  1. Nhân viên được phân công xem danh sách học sinh theo từng điểm dừng (tự động khóa thao tác với học sinh đã có đơn báo nghỉ hợp lệ).
  2. Bấm **LÊN XE** (`LEN_XE`) khi đón học sinh lên xe; bấm **XUỐNG XE** (`XUONG_XE`) khi trả học sinh tại trường hoặc trạm trả. Trong chế độ tài xế tự vận hành đã được quản lý duyệt, tài xế cũng được điểm danh và quét QR bàn giao.
  3. Khi bấm **Kết thúc chuyến**, máy chủ kiểm tra số lượng học sinh đã `LEN_XE` so với `XUONG_XE`.
- **Luồng ngoại lệ (Safety Gate):** Còn học sinh chưa điểm danh xuống xe → máy chủ từ chối kết thúc và trả về HTTP `409 Conflict` kèm danh sách học sinh còn trên xe; ứng dụng bung hộp thoại **Cảnh báo an toàn trẻ em** yêu cầu kiểm tra lại các hàng ghế.
- **API:** `POST /api/van-hanh/chuyen/:id/diem-danh`, `POST /api/van-hanh/chuyen/:id/ban-giao`
</details>

<details>
<summary><b>UC-05. Theo dõi vị trí xe và báo nghỉ cho con</b> (Phụ huynh)</summary>

- **Tiền điều kiện:** Phụ huynh đã đăng nhập và được liên kết với hồ sơ học sinh.
- **Luồng chính:**
  1. Phụ huynh xem thông tin tuyến xe, điểm dừng, vị trí GPS hiện tại của xe và trạng thái điểm danh lên/xuống xe trong ngày của con.
  2. Trường hợp con nghỉ học, phụ huynh gửi đơn báo nghỉ kèm ngày nghỉ và lý do để hệ thống đồng bộ sang danh sách điểm danh của Tài xế/Bảo mẫu.
- **API:** `GET /api/phu-huynh/theo-doi`
</details>

### Điểm danh QR, cảnh báo xe gần điểm dừng và phát lại GPS

- **Điểm danh QR:** Phụ huynh mở mã QR có hạn 20 phút trong thẻ học sinh; nhân viên quét mã từ App Admin. Máy chủ chỉ lưu hash, kiểm tra học sinh có được phân công trên chuyến hay không và tự suy ra điểm dừng. Phụ huynh có thể thu hồi mã khi khóa QR.
- **Cảnh báo gần điểm dừng:** Khi GPS hợp lệ đưa xe xuống dưới 500 m tới điểm dừng kế tiếp, phụ huynh của học sinh được phân công tại điểm đó nhận thông báo. Thông báo trong hộp thư và hàng đợi push được ghi cùng giao dịch, chống tạo trùng theo chuyến/học sinh/điểm dừng.
- **Phát lại hành trình:** Quản lý chọn ngày và chuyến đã hoàn tất trong màn hình giám sát để xem đường GPS, điểm đầu/cuối và phát/tua theo thời gian. Dữ liệu giả lập hoặc không đáng tin cậy bị loại; lịch sử dài được lấy mẫu tối đa khoảng 5.000 điểm.
- **Điểm danh QR:** Mã có hiệu lực 2 phút; khi cấp mã mới cho cùng phụ huynh–học sinh, máy chủ thu hồi mã chưa hết hạn trước đó. QR bàn giao vẫn là mã riêng, dùng một lần và có hạn 5 phút.
- **Thiếu bảo mẫu:** Tài xế gửi báo vắng trong chi tiết chuyến. Quản lý xử lý từ màn hình tuyến/chuyến, chọn bảo mẫu thay thế hoặc duyệt tài xế tự vận hành; yêu cầu đang chờ quyết định sẽ chặn bắt đầu chuyến. Khi chạy chế độ tự vận hành ở chuyến trả, phải xác nhận bàn giao QR cho các học sinh đã xuống xe trước khi kết thúc.
- **Triển khai cơ sở dữ liệu:** Backend tự áp dụng migration theo thứ tự khi khởi động. Cần xác nhận `backend/migrations/033_trip_staffing_and_short_qr.sql` đã áp dụng thành công sau migration `032` trước khi phát hành app có quy trình nhân sự/QR mới.

## 4. Thiết kế cơ sở dữ liệu

Cơ sở dữ liệu **PostgreSQL trên Supabase** được thiết kế chuẩn hóa với các bảng cốt lõi và ràng buộc khóa ngoại chặt chẽ:

![Sơ đồ ERD Cơ sở dữ liệu](designs/erd.png.png)

| Bảng | Ý nghĩa & Vai trò lưu trữ |
| :--- | :--- |
| `nguoi_dung` | Tài khoản đăng nhập của các vai trò (`QUAN_LY`, `TAI_XE`, `BAO_MAU`, `PHU_HUYNH`), mật khẩu băm `bcrypt` |
| `truong` | Thông tin các trường học trong hệ thống (`ten`, `dia_chi`) |
| `lop` | Danh sách lớp học thuộc từng trường (`truong_id` FK) |
| `hoc_sinh` | Hồ sơ học sinh (`ma_hs`, `ho_ten`, `lop_id` FK) |
| `phu_huynh` / `phu_huynh_hoc_sinh` | Thông tin phụ huynh và liên kết quan hệ với học sinh |
| `xe` | Thông tin phương tiện vận chuyển (`bien_so`, `suc_chua`, `han_dang_kiem`) |
| `tai_xe` / `bao_mau` | Hồ sơ nghiệp vụ của tài xế và bảo mẫu phụ trách xe |
| `tuyen` | Tuyến đường đưa đón (`ten_tuyen`, `xe_id` FK, `tai_xe_id` FK, `bao_mau_id` FK) |
| `diem_dung` | Các trạm đón/trả thuộc tuyến (`tuyen_id` FK, `thu_tu`, `ten`, tọa độ GPS, giờ dự kiến) |
| `dang_ky_tuyen` | Đăng ký tuyến và điểm dừng của từng học sinh theo chiều (`DON` / `TRA`) |
| `chuyen_di` | Các chuyến xe vận hành theo ngày (`tuyen_id` FK, `ngay`, `chieu`, `trang_thai`) |
| `diem_danh` | Nhật ký điểm danh từng học sinh trên mỗi chuyến (`chuyen_di_id` FK, `hoc_sinh_id` FK, `su_kien`, `thoi_diem`) |
| `vi_tri_xe` | Lưu tọa độ GPS thời gian thực của xe trong quá trình chạy |

**Ràng buộc toàn vẹn chính:**
- `xe`: `suc_chua > 0`, biển số xe không trùng lặp (`UNIQUE`).
- `chuyen_di` & `dang_ky_tuyen`: `chieu` chỉ nhận `'DON'` hoặc `'TRA'`; `trang_thai` chuyến chỉ nhận `'CHUA_CHAY'`, `'DANG_CHAY'`, `'HOAN_THANH'`.
- `diem_danh`: `su_kien` chỉ nhận `'LEN_XE'` hoặc `'XUONG_XE'`; chỉ cho phép điểm danh `XUONG_XE` khi học sinh đã có bản ghi `LEN_XE` trong cùng chuyến.

## 5. Hướng dẫn cài đặt & chạy dự án

### 5.1. Backend API (`backend/`)
```bash
cd backend
npm install
# Backend local cần tự tạo .env từ .env.example và điền DB/JWT/Goong của bạn.
# Bản production dùng Environment Variables trên Render, không cần .env trong repo.
cp .env.example .env
# Chỉ chạy seed demo với DB phát triển cục bộ:
# ENABLE_DEMO_SEED=true DEMO_SEED_PASSWORD='<mật-khẩu-mạnh-8-72-byte>' node src/seed.js
npm start          # Khởi chạy server tại cổng 3000 / 10000
```

`node src/seed.js` sẽ từ chối chạy khi `NODE_ENV=production`, khi thiếu `ENABLE_DEMO_SEED=true`, hoặc khi thiếu mật khẩu demo hợp lệ. Seed không ghi đè mật khẩu/vai trò/trạng thái hoạt động của tài khoản đã tồn tại.

Backend mặc định kết nối database bằng TLS và xác thực chứng chỉ (`rejectUnauthorized: true`), phù hợp với CA công khai của nhà cung cấp. Chỉ khi phát triển cục bộ với database không dùng TLS mới đặt `DATABASE_SSL=disable`; giá trị này bị từ chối khi `NODE_ENV=production`. Các giá trị `DATABASE_SSL` khác làm server dừng ngay với lỗi cấu hình. Không dùng `sslmode=no-verify` hoặc cấu hình bỏ xác thực chứng chỉ.

Không commit `backend/.env` hoặc service-account JSON. Trên Render, đặt `DATABASE_URL`, `DATABASE_SSL=verify-full`, `JWT_SECRET`, `GOONG_API_KEY` và `FIREBASE_SERVICE_ACCOUNT` trong **Environment** của service. `backend/prod-ca-2021.crt` đi kèm repo để `sslrootcert=./prod-ca-2021.crt` hoạt động trên Render. Người chỉ tải dự án để dùng app không cần tạo `.env`: hai app Android mặc định gọi backend HTTPS đã triển khai.

Các app chỉ truy cập dữ liệu qua backend; không dùng Supabase `anon`/`authenticated` để đọc trực tiếp bảng `public`. Migration bảo mật thu hồi quyền trên bảng, sequence và function của hai role này, bật RLS không policy trên các bảng `public`, và giữ quyền qua kết nối máy chủ. Migration mới tạo object bằng role `postgres`; nếu thêm client truy cập Supabase trực tiếp, phải thiết kế policy và cấp quyền riêng trước.

Quy trình hồ sơ tài xế dùng bucket Supabase Storage riêng tư. Sau khi triển khai migration `038` và `039`, chạy thêm hai process `npm run driver-ocr-worker` và `npm run driver-document-expiry-worker` trong `backend/`. OCR worker cần `DRIVER_OCR_PRIVATE_URL` trỏ tới dịch vụ riêng dùng HTTPS và `DRIVER_OCR_PRIVATE_TOKEN`; dịch vụ phải cung cấp `POST /v1/quality-check` trước `POST /v1/recognize`. Repository hiện chỉ có worker tích hợp theo contract này, chưa đóng gói engine/dịch vụ OCR riêng; môi trường triển khai phải cung cấp dịch vụ private tương thích. Chưa cấu hình dịch vụ OCR thì file vẫn được lưu riêng tư, nhưng không thể chạy kiểm tra chất lượng/OCR và hồ sơ không đủ điều kiện kích hoạt. Worker hạn dùng tạo cảnh báo ở các mốc 60/30/7 ngày và tự khóa tài khoản khi giấy tờ bắt buộc hết hạn. Phiếu nồng độ cồn được gắn với một chuyến cụ thể và được kiểm tra lại trước khi bắt đầu chuyến.

Chuyến đã chốt có thể xóa trực tiếp bằng SQL, kể cả chuyến chưa hoàn tất; Admin không cung cấp thao tác xóa. Xóa chuyến sẽ cascade các dữ liệu con tham chiếu chuyến bằng khóa ngoại, gồm điểm danh, GPS và dữ liệu vận hành liên quan. Để tránh xóa nhầm, trước tiên kiểm tra chuyến bằng `SELECT id, tuyen_id, ngay, chieu, trang_thai, chot_luc FROM chuyen_di WHERE id = <ID>;`, rồi chỉ xóa đúng ID đã xác nhận. Ghi chú/audit không ràng buộc khóa ngoại có thể vẫn còn.

### 5.2. Goong Maptiles (áp dụng cả Admin và Client)

Hai app có sẵn Goong **Maptiles Key** công khai trong `assets/goong_map_config.json`, nên clone mới chạy/build bản đồ không cần `.env` hay bước lưu key. Key này là cấu hình phía client và sẽ được đóng vào APK; không đặt `GOONG_API_KEY` hoặc credential backend vào hai file này. Có thể override bằng `--dart-define=GOONG_MAPTILES_KEY=...` hoặc file cục bộ `assets/goong_secret.local.json` (không commit).

```bash
# Tùy chọn: lưu Maptiles Key riêng trên máy (không in key ra màn hình):
GOONG_MAPTILES_KEY='<maptiles-key>' bash scripts/set-goong-maptiles-key.sh
# Hoặc override key cho một lần build:
GOONG_MAPTILES_KEY='<maptiles-key>' bash scripts/build-flutter-apk.sh admin debug
```

Giới hạn quota và quyền sử dụng của Maptiles Key tại Goong; key phía client không thể giữ bí mật. Chỉ `GOONG_API_KEY` dùng ở backend mới phải được giữ kín.

### 5.3. App Admin (`admin-flutter/`)

Đăng nhập bằng tài khoản `QUAN_LY`, `TAI_XE` hoặc `BAO_MAU`. Ứng dụng mở đúng chế độ theo vai trò; quyền thao tác vẫn được backend kiểm tra. Tài khoản nhân viên giữ thời hạn JWT 12 giờ và tự hết phiên sau 10 phút không hoạt động. Khi chạy chuyến, cần cấp quyền vị trí chính xác; Android hiển thị thông báo foreground khi gửi GPS trong nền. Tài khoản `PHU_HUYNH` tiếp tục dùng App Client.

Chạy app từ thư mục app; không cần `.env` hay `--dart-define`:

```bash
cd admin-flutter
flutter pub get
flutter analyze
flutter test
flutter run
```

Build APK từ thư mục gốc repository:

```bash
bash scripts/build-flutter-apk.sh admin debug
API_BASE_URL=https://<api-domain-cua-ban> bash scripts/build-flutter-apk.sh admin release
```

Thiết bị thật dùng lệnh sau từ thư mục `admin-flutter/`: `flutter run --dart-define=API_BASE_URL=http://<IP-LAN-máy-chạy-backend>:3000`. Bản đồ dùng Maptiles Key mặc định đi kèm app; bản release cần endpoint HTTPS riêng. Không commit credential backend.

### 5.4. App Client (`client-flutter/`)

Chạy app từ thư mục app; không cần `.env` hay `--dart-define`:

```bash
cd client-flutter
flutter pub get
flutter analyze
flutter test
flutter run
```

Build APK từ thư mục gốc repository:

```bash
bash scripts/build-flutter-apk.sh client debug
API_BASE_URL=https://<api-domain-cua-ban> bash scripts/build-flutter-apk.sh client release
```

Thiết bị thật dùng lệnh sau từ thư mục `client-flutter/`: `flutter run --dart-define=API_BASE_URL=http://<IP-LAN-máy-chạy-backend>:3000`. Bản đồ dùng Maptiles Key mặc định đi kèm app; bản release cần endpoint HTTPS riêng. Không commit credential backend.

### 5.5. Thông báo realtime và đẩy

Hộp thư PostgreSQL là nguồn sự thật. Khi app đang mở, Admin, Phụ huynh và Nhân viên nhận sự kiện tức thời qua WebSocket có xác thực; nếu kết nối gián đoạn thì tự kết nối lại và tải bù. Polling 15 giây là phương án dự phòng. Thông báo mới cập nhật danh sách/chấm chưa đọc và phát banner + âm thanh cục bộ nếu đã cấp quyền. FCM đẩy khi app ở nền/đóng; khi app mở, Android dùng kênh `buscare_alerts_v1` và âm `res/raw/buscare_alert.wav`, iOS dùng thông báo Darwin với âm thanh mặc định của hệ thống. Nếu app Android cài từ bản cũ mà không có tiếng, bật âm/kênh BusCare trong Android Settings → Apps → BusCare → Notifications. Kênh Android đã tạo có thể giữ thiết lập cũ; đổi âm cần tạo ID kênh mới.

Repo đã kèm cấu hình Firebase client Android (`lib/services/firebase_options.dart` và `android/app/google-services.json`), nên clone mới build/run Android là bật FCM push nền mà không cần `.env`. Client iOS cần đăng ký Bundle ID `com.int4211.nhom07.schoolBusClient` trong Firebase, cấu hình APNs key/capability cho signing profile và truyền App ID iOS khi build bằng `--dart-define=FIREBASE_IOS_APP_ID=...`. Không truyền Android App ID cho iOS. App Admin hiện chưa có thư mục iOS nên chỉ hỗ trợ Android. Backend chỉ cần service account/ADC trên Render hoặc môi trường chạy server:

```bash
# Backend (Render/local): đặt JSON service account Firebase hoặc dùng ADC
FIREBASE_SERVICE_ACCOUNT='{"project_id":"...","client_email":"...","private_key":"..."}'
# hoặc GOOGLE_APPLICATION_CREDENTIALS=/duong-dan/service-account.json

# Tùy chọn: override cấu hình Firebase client khi build
export FIREBASE_API_KEY=...
export FIREBASE_APP_ID=...
export FIREBASE_MESSAGING_SENDER_ID=...
export FIREBASE_PROJECT_ID=...
bash scripts/build-flutter-apk.sh client debug
```

Với iOS, thông tin API key/project/sender ID có thể dùng chung Firebase project; đặt `FIREBASE_IOS_APP_ID` thành App ID của ứng dụng iOS. Bật Push Notifications và Background Modes → Remote notifications trong Xcode, cấu hình APNs key trong Firebase Console và provisioning profile tương ứng. Nếu thiếu App ID iOS, màn cài đặt báo rõ Firebase iOS chưa được cấu hình thay vì khởi tạo nhầm bằng Android App ID.

Có thể override cấu hình Android khi build bằng bốn biến `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`. Trên iOS, chỉ định thêm App ID riêng bằng `FIREBASE_IOS_APP_ID`; cấu hình API key, sender ID và project ID dùng chung Firebase project. Nếu backend chưa có service account/ADC thì app vẫn tự cập nhật khi đang mở (độ trễ tối đa khoảng 15 giây) nhưng không nhận push khi app ở nền hoặc đã đóng. Sau đăng nhập, app xin quyền thông báo và đăng ký thiết bị với backend; outbox retry khi lỗi tạm thời.

Các công tắc loại thông báo chỉ điều khiển push; thông báo vẫn được ghi vào hộp thư. Admin có thể mở mục **Tình trạng gửi push** trong màn hình Thông báo để xem số lượng đã gửi, gửi một phần hoặc thất bại trong 7 ngày và chi tiết lỗi thiết bị trong 30 ngày. Ghi chú cho bảo mẫu được lưu cục bộ với mã yêu cầu chống trùng, tự thử lại khi màn ghi chú được mở hoặc ứng dụng quay lại foreground; máy chủ gửi thông báo tới bảo mẫu đang được phân công trên tuyến đầu tiên của học sinh. Khi chưa có bảo mẫu hoạt động, ghi chú vẫn nằm trong hàng đợi và hiển thị lý do chưa đồng bộ. Việc retry nền sau khi đóng app chưa được cấu hình.

## 6. Kế hoạch thực hiện theo tuần

| Tuần | Hoàng Khánh (Backend) | Thịnh Phú (Admin UI/Chart) | Thắng Lợi (Điểm danh/API) | K' Khoa (Flutter Phụ huynh) |
| :---: | :--- | :--- | :--- | :--- |
| **8–9** | Thiết kế CSDL Supabase, dựng khung Express, deploy Render | Dựng khung Android Java, đăng nhập & phân quyền | Cấu hình Retrofit 2 + Gson, xử lý 3 trạng thái mạng | Dựng khung Flutter, đăng nhập, lưu token `shared_preferences` |
| **10–11** | Hoàn thiện API Quản lý, Vận hành, Phụ huynh & `seed.js` | Màn hình quản lý xe, tài xế, tuyến, xếp học sinh | Màn hình danh sách điểm dừng & điểm danh lên/xuống xe | Màn hình lịch trình con & theo dõi vị trí xe trên bản đồ |
| **12–13** | Xây dựng Safety Gate HTTP 409 chống bỏ quên học sinh | Giám sát chuyến thời gian thực & biểu đồ MPAndroidChart | Xử lý cảnh báo an toàn 409 & kiểm thử API thực tế | Thông báo lên/xuống xe & chức năng đăng ký báo nghỉ |
| **14–15** | Kiểm thử toàn luồng, rà soát bảo mật JWT & tài liệu | Kiểm thử chức năng, tối ưu giao diện Admin | Đóng gói APK release App Admin & viết HDSD vận hành | Đóng gói APK release App Client & quay video demo |
