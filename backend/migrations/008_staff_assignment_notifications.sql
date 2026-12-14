SET LOCAL lock_timeout = '3s';

-- Phiên bản phân công của tuyến: giữ nguyên khi cập nhật không đổi nhân sự/xe,
-- tăng khi xe/tài xế/bảo mẫu thay đổi. Dùng cho khóa chống trùng thông báo.
ALTER TABLE tuyen
  ADD COLUMN IF NOT EXISTS phien_ban_phan_cong INT NOT NULL DEFAULT 1;

CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien (
  id BIGSERIAL PRIMARY KEY,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id),
  tuyen_id INT NOT NULL REFERENCES tuyen(id),
  loai_su_kien VARCHAR(30) NOT NULL
    CHECK (loai_su_kien IN ('ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED')),
  tieu_de VARCHAR(160) NOT NULL,
  noi_dung TEXT NOT NULL,
  khoa_chong_trung VARCHAR(200) NOT NULL UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_doc_luc TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_nhan_vien_nguoi_nhan
  ON thong_bao_nhan_vien (nguoi_nhan_id, id DESC);
