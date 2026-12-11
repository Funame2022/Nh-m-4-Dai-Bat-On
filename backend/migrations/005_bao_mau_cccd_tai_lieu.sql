SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE bao_mau
  ADD COLUMN ma_cccd VARCHAR(20),
  ADD COLUMN ngay_cap_cccd DATE,
  ADD COLUMN han_cccd DATE,
  ADD COLUMN anh_chan_dung_path TEXT,
  ADD COLUMN cccd_truoc_path TEXT,
  ADD COLUMN cccd_sau_path TEXT,
  ADD COLUMN chung_chi_so_cuu_path TEXT;

ALTER TABLE bao_mau
  ADD CONSTRAINT bao_mau_ma_cccd_check
    CHECK (ma_cccd IS NULL OR ma_cccd ~ '^([0-9]{9}|[0-9]{12})$')
    NOT VALID;

ALTER TABLE bao_mau
  VALIDATE CONSTRAINT bao_mau_ma_cccd_check;
