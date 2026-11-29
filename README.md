# BusCare – Hệ Thống Đưa Đón Học Sinh Bằng Xe Trường

**Nền tảng quản lý và giám sát đưa đón học sinh an toàn**: kết nối **Quản trị viên nhà trường**, **Tài xế**, **Bảo mẫu** và **Phụ huynh** theo thời gian thực qua định vị GPS, lộ trình điểm dừng và **cơ chế điểm danh hai chiều chống bỏ quên học sinh trên xe**.

INT4211 – Lập trình trên các thiết bị di động · HK261 · Đồ án cuối kỳ · **Đề 07** · **Nhóm Tứ Đại Bất Ổn**

| | |
|---|---|
| API đang chạy | **https://nh-m-4-dai-bat-on.onrender.com** (kiểm tra: [`/api/health`](https://nh-m-4-dai-bat-on.onrender.com/api/health)) |
| Kho lưu trữ chính | [github.com/Funame2022/Nh-m-4-Dai-Bat-On](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On) |
| Cơ sở dữ liệu | PostgreSQL trên Supabase (Pooler IPv4) |
| Tài liệu vận hành | [HDSD_App_Admin_DiemDanh.md](HDSD_App_Admin_DiemDanh.md) |

## Cấu trúc dự án

Toàn bộ mã nguồn được tổ chức theo mô hình Monorepo trên kho lưu trữ của nhóm:

| Thư mục | Nội dung | Công nghệ |
|---|---|---|
| [`admin-android/`](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On/tree/main/admin-android) | Ứng dụng cho **Quản trị viên**, **Tài xế** và **Bảo mẫu** | Android (Java + XML), Retrofit 2 + Gson, MPAndroidChart |
| [`client-flutter/`](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On/tree/main/client-flutter) | Ứng dụng dành cho **Phụ huynh** (và phân hệ vận hành mở rộng) | Flutter, Dart, `shared_preferences` |
| [`backend/`](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On/tree/main/backend) | REST API dùng chung cho các ứng dụng | Node.js + Express, PostgreSQL (`pg`), JWT, deploy Render |
| [`designs/`](https://github.com/Funame2022/Nh-m-4-Dai-Bat-On/tree/main/designs) | Sơ đồ thiết kế Use Case, ERD và tài liệu phân tích | Draw.io / PNG / DOCX |

## Thành viên & Phân công công việc

| STT | Mã SV | Họ và tên | Vai trò & Nhiệm vụ phụ trách | Số Commit | Hệ số |
| :---: | :---: | :--- | :--- | :---: | :---: |
| 1 | `241A310088` | **Nguyễn Doãn Hoàng Khánh** *(Nhóm trưởng)* | **Backend & Database:** Thiết kế CSDL PostgreSQL Supabase ($\ge 8$ bảng có khóa ngoại); viết REST API (Node.js + Express), xác thực JWT; điểm nhấn kỹ thuật từ chối kết thúc chuyến khi chưa điểm danh đủ học sinh; deploy Backend lên Render Web Service | 22 | 1,0 |
| 2 | `231A010025` | **Nguyễn Thịnh Phú** | **App Admin (Android – Java):** Màn hình Đăng nhập & phân quyền vai trò; quản lý xe, tài xế, tuyến đường và xếp học sinh vào điểm dừng; màn hình giám sát chuyến đi thời gian thực; báo cáo thống kê kèm biểu đồ MPAndroidChart | 18 | 1,0 |
| 3 | `231A011125` | **Đỗ Thắng Lợi** | **App Admin (Android) & API Client:** Chức năng điểm danh lên/xuống xe tại từng điểm dừng; tích hợp Retrofit 2 + Gson gọi API; xử lý 3 trạng thái mạng (đang tải / thành công / lỗi); đóng gói APK release App Admin | 16 | 1,0 |
| 4 | `231A010408` | **K' Khoa** | **App Client (Flutter – Dart):** Ứng dụng dành cho Phụ huynh; đăng nhập, lưu token (`shared_preferences`), Scaffold + Navigation; theo dõi vị trí xe trên bản đồ & xem lịch trình con; nhận thông báo lên/xuống xe, đăng ký báo nghỉ có lý do; đóng gói APK release App Client | 17 | 1,0 |

## Tài khoản kiểm thử (Mật khẩu chung: `123456`)

Dữ liệu mẫu đã được khởi tạo qua `backend/src/seed.js` gồm thông tin trường, lớp, xe
