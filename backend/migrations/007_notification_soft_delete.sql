SET LOCAL lock_timeout = '3s';

ALTER TABLE thong_bao
  ADD COLUMN IF NOT EXISTS da_xoa_luc TIMESTAMP;
