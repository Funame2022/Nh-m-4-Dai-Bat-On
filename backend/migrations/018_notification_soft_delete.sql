SET LOCAL lock_timeout = '3s';

ALTER TABLE thong_bao
  ADD COLUMN IF NOT EXISTS xoa_luc TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_thong_bao_nguoi_nhan_chua_xoa
  ON thong_bao (nguoi_nhan_id, id DESC)
  WHERE xoa_luc IS NULL;
