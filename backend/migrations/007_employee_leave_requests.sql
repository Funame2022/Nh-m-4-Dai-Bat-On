SET LOCAL lock_timeout = '3s';

-- Đơn nghỉ phép của tài xế/bảo mẫu. Mặc định PENDING; chỉ Admin quyết định.
-- Không xóa/sửa dữ liệu hiện có; bảng mới hoàn toàn.
CREATE TABLE IF NOT EXISTS don_nghi (
  id SERIAL PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id),
  tu_ngay DATE NOT NULL,
  den_ngay DATE NOT NULL,
  ly_do TEXT,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (trang_thai IN ('PENDING', 'APPROVED', 'REJECTED')),
  nguoi_duyet_id INT REFERENCES nguoi_dung(id),
  duyet_luc TIMESTAMP,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  CHECK (den_ngay >= tu_ngay)
);

CREATE INDEX IF NOT EXISTS idx_don_nghi_nhan_vien_ngay
  ON don_nghi (nguoi_dung_id, tu_ngay, den_ngay);

CREATE INDEX IF NOT EXISTS idx_don_nghi_trang_thai
  ON don_nghi (trang_thai);
