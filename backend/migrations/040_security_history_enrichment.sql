ALTER TABLE phien_dang_nhap
  ADD COLUMN IF NOT EXISTS lan_hoat_dong_luc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS user_agent TEXT,
  ADD COLUMN IF NOT EXISTS loai_thiet_bi VARCHAR(24),
  ADD COLUMN IF NOT EXISTS he_dieu_hanh VARCHAR(64),
  ADD COLUMN IF NOT EXISTS trinh_duyet VARCHAR(64),
  ADD COLUMN IF NOT EXISTS thiet_bi_label VARCHAR(180),
  ADD COLUMN IF NOT EXISTS request_id VARCHAR(64);

ALTER TABLE su_kien_bao_mat
  ADD COLUMN IF NOT EXISTS trang_thai VARCHAR(24),
  ADD COLUMN IF NOT EXISTS phuong_thuc_xac_thuc VARCHAR(24),
  ADD COLUMN IF NOT EXISTS loai_thiet_bi VARCHAR(24),
  ADD COLUMN IF NOT EXISTS he_dieu_hanh VARCHAR(64),
  ADD COLUMN IF NOT EXISTS trinh_duyet VARCHAR(64),
  ADD COLUMN IF NOT EXISTS user_agent TEXT,
  ADD COLUMN IF NOT EXISTS dia_diem_uoc_tinh VARCHAR(180),
  ADD COLUMN IF NOT EXISTS muc_rui_ro VARCHAR(16),
  ADD COLUMN IF NOT EXISTS ma_loi VARCHAR(64),
  ADD COLUMN IF NOT EXISTS request_id VARCHAR(64);

UPDATE su_kien_bao_mat
SET trang_thai = CASE loai
  WHEN 'DANG_NHAP_THANH_CONG' THEN 'THANH_CONG'
  WHEN 'DANG_NHAP_THAT_BAI' THEN 'THAT_BAI'
  WHEN 'THU_HOI_PHIEN' THEN 'THONG_TIN'
  WHEN 'DOI_MAT_KHAU' THEN 'THONG_TIN'
  ELSE 'THONG_TIN'
END
WHERE trang_thai IS NULL;

ALTER TABLE su_kien_bao_mat
  ALTER COLUMN trang_thai SET DEFAULT 'THONG_TIN',
  ALTER COLUMN trang_thai SET NOT NULL;

CREATE TABLE IF NOT EXISTS canh_bao_bao_mat (
  id BIGSERIAL PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  su_kien_id BIGINT REFERENCES su_kien_bao_mat(id) ON DELETE SET NULL,
  loai VARCHAR(32) NOT NULL,
  muc_do VARCHAR(16) NOT NULL DEFAULT 'TRUNG_BINH',
  trang_thai VARCHAR(32) NOT NULL DEFAULT 'MO',
  ly_do TEXT,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  xu_ly_luc TIMESTAMPTZ,
  xu_ly_boi VARCHAR(32)
);

CREATE INDEX IF NOT EXISTS idx_su_kien_bao_mat_user_status_time
  ON su_kien_bao_mat (nguoi_dung_id, trang_thai, tao_luc DESC);
CREATE INDEX IF NOT EXISTS idx_canh_bao_bao_mat_user_time
  ON canh_bao_bao_mat (nguoi_dung_id, tao_luc DESC);
CREATE INDEX IF NOT EXISTS idx_canh_bao_bao_mat_user_status
  ON canh_bao_bao_mat (nguoi_dung_id, trang_thai);

ALTER TABLE canh_bao_bao_mat ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE canh_bao_bao_mat FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE canh_bao_bao_mat_id_seq FROM anon, authenticated;
