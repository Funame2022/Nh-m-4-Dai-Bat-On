SET lock_timeout = '3s';
SET statement_timeout = '30s';

ALTER TABLE bao_mau
  ADD COLUMN ngay_vao_lam DATE,
  ADD COLUMN trang_thai VARCHAR(20) NOT NULL DEFAULT 'DANG_HOAT_DONG',
  ADD COLUMN nguoi_lien_he_khan_cap VARCHAR(120),
  ADD COLUMN sdt_lien_he_khan_cap VARCHAR(20),
  ADD COLUMN chung_chi_so_cuu VARCHAR(150),
  ADD COLUMN han_chung_chi_so_cuu DATE,
  ADD CONSTRAINT bao_mau_trang_thai_check
    CHECK (trang_thai IN ('DANG_HOAT_DONG', 'NGUNG_HOAT_DONG'));
