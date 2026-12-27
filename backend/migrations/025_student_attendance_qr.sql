CREATE TABLE IF NOT EXISTS ma_qr_hoc_sinh (
  id BIGSERIAL PRIMARY KEY,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  phu_huynh_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  token_hash CHAR(64) NOT NULL UNIQUE,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  het_han_luc TIMESTAMPTZ NOT NULL,
  thu_hoi_luc TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_ma_qr_hoc_sinh_lookup
  ON ma_qr_hoc_sinh (token_hash, het_han_luc)
  WHERE thu_hoi_luc IS NULL;

CREATE INDEX IF NOT EXISTS idx_ma_qr_hoc_sinh_owner
  ON ma_qr_hoc_sinh (phu_huynh_id, hoc_sinh_id, het_han_luc);
