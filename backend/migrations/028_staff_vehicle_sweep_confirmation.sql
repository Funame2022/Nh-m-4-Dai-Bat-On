CREATE TABLE IF NOT EXISTS xac_nhan_quet_xe (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  vai_tro VARCHAR(20) NOT NULL CHECK (
    vai_tro IN ('TAI_XE', 'BAO_MAU', 'QUAN_LY')
  ),
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id),
  xac_nhan_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ly_do_ngoai_le TEXT,
  CHECK (
    (vai_tro = 'QUAN_LY' AND length(btrim(ly_do_ngoai_le)) BETWEEN 10 AND 500)
    OR (vai_tro <> 'QUAN_LY' AND ly_do_ngoai_le IS NULL)
  ),
  UNIQUE (chuyen_di_id, vai_tro)
);

CREATE INDEX IF NOT EXISTS idx_xac_nhan_quet_xe_chuyen
  ON xac_nhan_quet_xe (chuyen_di_id, vai_tro);
