Thành viên	Vị trí phụ trách	Công việc cụ thể chi tiết	Số commit dự kiến	Hệ số mong đợi
Thành viên 1 (Nhóm trưởng)	Backend & Database	• Thiết kế CSDL PostgreSQL (≥ 8 bảng: truong, lop, hoc_sinh, phu_huynh, xe, tai_xe, bao_mau, tuyen, diem_dung, chuyen_di, diem_danh, bao_nghi, vi_tri_xe...). 

• Viết file schema.sql và seed.sql. 

• Lập trình REST API (Node.js + Express + JWT + bcrypt), cấu hình kết nối Supabase qua Connection Pooler. 

• Điểm nhấn kỹ thuật: Lập trình ràng buộc an toàn ở máy chủ: TỪ CHỐI kết thúc chuyến khi số sự kiện LEN_XE chưa khớp số XUONG_XE, và trả về danh sách học sinh còn trên xe. 

• Deploy Backend lên Render và kiểm tra API. 
	 20
	1,0
Thành viên 2	App Admin (Android - Java/XML)	• Lập trình Android (Java + XML, minSdk 24). 

• Màn hình Đăng nhập + phân quyền tài khoản (Quản lý / Tài xế / Bảo mẫu). 

• Quản lý xe, tài xế, tuyến đường, xếp học sinh vào điểm dừng. 

• Màn hình giám sát chuyến đi thời gian thực, danh sách RecyclerView, Form nhập liệu có validation, Dialog xác nhận, xử lý 3 trạng thái mạng. 

• Màn hình báo cáo thống kê kèm biểu đồ (MPAndroidChart) tỷ lệ đi học, chuyến trễ giờ
	18
	1,0
Thành viên 3	App Admin (Android) & Điểm danh	• Phối hợp hoàn thiện App Admin (Android). 

• Xây dựng màn hình điểm danh lên xe / xuống xe tại mỗi điểm dừng cho tài xế/bảo mẫu. 

• Tích hợp Retrofit 2 + Gson gọi API từ Android, xử lý lưu token, tự động đăng xuất khi hết hạn. 

• Xử lý chống mất dữ liệu khi xoay màn hình ở các form đang nhập. 

• Đóng gói file APK release của App Admin và viết tài liệu hướng dẫn. 
	18	1,0
Thành viên 4	App Client (Flutter - Dart)	• Lập trình App Client dành cho Phụ huynh (Flutter 3.35+ / Dart 3). 

• Màn hình Đăng nhập/Đăng ký, lưu token bằng shared_preferences. 

• Xây dựng Navigator đa màn hình, Scaffold + Drawer/NavigationBar. 

• Danh sách tuyến, điểm dừng, giờ đón dự kiến (ListView.builder tải từ API). 

• Tính năng: Xem vị trí xe trên bản đồ, nhận thông báo con lên/xuống xe, đăng ký báo nghỉ có lý do, xem lịch sử đi xe. 

• Kiểm tra flutter analyze không lỗi, đóng gói APK release App Client
	18	1,0

