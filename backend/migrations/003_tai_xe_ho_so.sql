SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE tai_xe
  ADD COLUMN ngay_vao_lam DATE,
  ADD COLUMN trang_thai VARCHAR(20) NOT NULL DEFAULT 'DANG_HOAT_DONG',
  ADD COLUMN ma_cccd VARCHAR(20),
  ADD COLUMN ngay_cap_cccd DATE,
  ADD COLUMN han_cccd DATE,
  ADD COLUMN hang_gplx VARCHAR(30),
  ADD COLUMN ngay_cap_gplx DATE,
  ADD COLUMN nguoi_lien_he_khan_cap VARCHAR(120),
  ADD COLUMN sdt_lien_he_khan_cap VARCHAR(20),
  ADD COLUMN anh_chan_dung_path TEXT,
  ADD COLUMN cccd_truoc_path TEXT,
  ADD COLUMN cccd_sau_path TEXT,
  ADD COLUMN gplx_truoc_path TEXT,
  ADD COLUMN gplx_sau_path TEXT;

ALTER TABLE tai_xe
  ADD CONSTRAINT tai_xe_trang_thai_check
  CHECK (trang_thai IN ('DANG_HOAT_DONG', 'NGUNG_HOAT_DONG')) NOT VALID;

ALTER TABLE tai_xe
  VALIDATE CONSTRAINT tai_xe_trang_thai_check;
