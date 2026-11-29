# [Tên Dự Án]

**[Mô tả ngắn 1 câu về dự án]**: [Nêu ngắn gọn chức năng chính và giá trị cốt lõi của hệ thống].

INT4211 – Lập trình trên các thiết bị di động · HK261 · Đồ án cuối kỳ · **Đề [Số đề]** · Nhóm **[Tên nhóm]**

| | |
|---|---|
| API đang chạy | **[https://link-api-cua-nhom.onrender.com](https://link-api-cua-nhom.onrender.com)** (kiểm tra: [`/health`](https://link-api-cua-nhom.onrender.com/health)) |
| Bản phân tích tuần 9 (PDF) | [docs/tuan9/Phan-tich-tuan9.pdf](docs/tuan9/Phan-tich-tuan9.pdf) |
| **Phân công hiện tại** | [PHAN-CONG.md](PHAN-CONG.md): mỗi người đang làm gì, việc gấp, việc tiếp theo |

## Các nhánh

Mỗi phần nằm trên một nhánh riêng, các nhánh không merge vào nhau:

| Nhánh | Thư mục | Nội dung | Công nghệ |
|---|---|---|---|
| `admin-android` | `admin-android/` | App cho **Quản trị viên** và **[Vai trò 2]** | Android, Java + XML, Retrofit |
| `client-flutter` | `client-flutter/` | App cho **Khách hàng** | Flutter, Dart |
| `backend` | `backend/` | REST API dùng chung cho 2 app | Node.js + Express, PostgreSQL, deploy Render |

Hướng dẫn chạy và tài khoản thử nằm trong README của từng nhánh.

## Thành viên

| Thành viên | Phụ trách | Tỉ lệ |
|---|---|---|
| [Họ tên Thành viên 1] (nhóm trưởng) | [Công việc phụ trách] | 25% |
| [Họ tên Thành viên 2] | [Công việc phụ trách] | 25% |
| [Họ tên Thành viên 3] | [Công việc phụ trách] | 25% |
| [Họ tên Thành viên 4] | [Công việc phụ trách] | 25% |

---

# Phân tích hệ thống (bản tuần 9)

Gồm 3 phần đề yêu cầu cho tuần 9: **sơ đồ use case · sơ đồ cơ sở dữ liệu · bảng phân công** (phần phân công ở mục *Thành viên* bên trên và mục 5 bên dưới).

**Điểm nhấn kỹ thuật của đề [Số đề]:**
- ① [Điểm nhấn nghiệp vụ 1 của đề tài].
- ② [Điểm nhấn nghiệp vụ 2 của đề tài].

## 1. Tác nhân

| Tác nhân | Dùng | Vai trò |
|---|---|---|
| [Tác nhân 1] (`ROLE_1`) | App Flutter | [Mô tả ngắn quyền hạn và chức năng chính] |
| [Tác nhân 2] (`ROLE_2`) | App Android | [Mô tả ngắn quyền hạn và chức năng chính] |
| Quản trị viên (`QUAN_TRI`) | App Android | [Mô tả ngắn quyền hạn và chức năng chính] |

Mọi quy tắc nghiệp vụ (giá, quyền, trạng thái) do **máy chủ** quyết định; app chỉ hiển thị và gửi yêu cầu.

## 2. Sơ đồ use case

**[Tác nhân 1] (app Flutter)**

![Use case Tác nhân 1](docs/tuan9/uc-1.png)

**[Tác nhân 2] (app Android)**

![Use case Tác nhân 2](docs/tuan9/uc-2.png)

**Quản trị viên (app Android)**

![Use case Quản trị viên](docs/tuan9/uc-qt.png)

## 3. Mô tả các use case quan trọng

<details>
<summary><b>UC-01. Đăng nhập</b> (Tất cả tác nhân)</summary>

- **Tiền điều kiện:** đã có tài khoản.
- **Luồng chính:**
  1. Nhập email và mật khẩu; app kiểm tra không bỏ trống, email đúng định dạng.
  2. Máy chủ tìm tài khoản theo email, kiểm tra mật khẩu đã băm (bcrypt).
  3. Máy chủ trả token JWT kèm họ tên và vai trò.
  4. App lưu token và mở màn hình tương ứng theo vai trò.
- **Luồng lỗi:** sai email hoặc mật khẩu → trả về 401 · token hết hạn → tự về màn đăng nhập.
- **API:** `POST /auth/dang-nhap`, `GET /auth/toi`
</details>

<details>
<summary><b>UC-02. [Tên Use Case chính 1]</b> ([Tác nhân])</summary>

- **Tiền điều kiện:** [Điều kiện trước khi thực hiện].
- **Luồng chính:**
  1. [Bước 1].
  2. [Bước 2].
  3. [Bước 3].
- **Luồng lỗi / thay thế:** [Xử lý khi thiếu dữ liệu, lỗi 400/403/409...].
- **API:** `[METHOD /endpoint]`
</details>

<details>
<summary><b>UC-03. [Tên Use Case điểm nhấn ①]</b> ([Tác nhân]) · điểm nhấn ①</summary>

- **Tiền điều kiện:** [Điều kiện trước khi thực hiện].
- **Luồng chính:**
  1. [Bước 1].
  2. [Bước 2].
  3. [Bước 3].
- **Luồng lỗi / thay thế:** [Xử lý ngoại lệ].
- **API:** `[METHOD /endpoint]`
</details>

<details>
<summary><b>UC-04. [Tên Use Case điểm nhấn ②]</b> ([Tác nhân]) · điểm nhấn ②</summary>

- **Tiền điều kiện:** [Điều kiện trước khi thực hiện].
- **Luồng chính:**
  1. [Bước 1].
  2. [Bước 2].
  3. [Bước 3].
- **Luồng lỗi / thay thế:** [Xử lý ngoại lệ].
- **API:** `[METHOD /endpoint]`
</details>

## 4. Thiết kế cơ sở dữ liệu

PostgreSQL trên Supabase, **[X] bảng, [Y] khóa ngoại**. Mã tạo bảng: [`backend/sql/schema.sql`](backend/sql/schema.sql); dữ liệu mẫu: [`seed.sql`](backend/sql/seed.sql).

![ERD](docs/tuan9/erd.png)

| Bảng | Ý nghĩa |
|---|---|
| `nguoi_dung` | Lưu tài khoản các vai trò; mật khẩu lưu dạng băm bcrypt |
| `[ten_bang_2]` | [Mô tả ý nghĩa bảng] |
| `[ten_bang_3]` | [Mô tả ý nghĩa bảng] |
| `[ten_bang_4]` | [Mô tả ý nghĩa bảng] |

**Ràng buộc chính:**
- `[ten_bang]`: [Ràng buộc quan trọng 1, ví dụ: giá > 0, không xóa khi còn dữ liệu liên kết].
- `[ten_bang]`: [Ràng buộc quan trọng 2, ví dụ: khóa duy nhất (UNIQUE), trạng thái hợp lệ].

## 5. Kế hoạch theo tuần

| Tuần | [Tên TV 1] | [Tên TV 2] | [Tên TV 3] | [Tên TV 4] |
|---|---|---|---|---|
| 8–9 | Khung backend, CSDL, deploy, đăng nhập | Thiết kế CSDL, dữ liệu mẫu | Khung app Android, đăng nhập | Khung app Flutter, giao diện |
| 10 | Hoàn thiện API lõi | API nghiệp vụ 1 | Màn hình quản trị | Nối API đăng nhập, danh mục |
| **11** | **Mốc kiểm tra: backend đã deploy + ≥ 3 API thật + mỗi app 2 màn hình** | | | |
| 12–13 | API báo cáo, thống kê | API nghiệp vụ điểm nhấn | Màn hình nghiệp vụ Android | Màn hình nghiệp vụ Flutter |
| 14–15 | Kiểm thử phân quyền, quay video | Hoàn thiện dữ liệu mẫu | Kiểm thử & sửa lỗi Android | Kiểm thử & sửa lỗi Flutter |
