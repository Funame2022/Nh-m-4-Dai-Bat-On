CREATE TABLE IF NOT EXISTS chuyen_di_quyet_dinh_nhan_su (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  trang_thai VARCHAR(24) NOT NULL CHECK (
    trang_thai IN ('PENDING', 'REPLACED', 'DRIVER_ONLY')
  ),
  bao_mau_id INT REFERENCES bao_mau(id),
  ly_do TEXT NOT NULL CHECK (length(btrim(ly_do)) BETWEEN 10 AND 500),
  ly_do_quyet_dinh TEXT CHECK (
    ly_do_quyet_dinh IS NULL
    OR length(btrim(ly_do_quyet_dinh)) BETWEEN 10 AND 500
  ),
  nguoi_tao_id INT NOT NULL REFERENCES nguoi_dung(id),
  nguoi_duyet_id INT REFERENCES nguoi_dung(id),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  duyet_luc TIMESTAMPTZ,
  CHECK (
    (trang_thai = 'REPLACED' AND bao_mau_id IS NOT NULL)
    OR (trang_thai <> 'REPLACED' AND bao_mau_id IS NULL)
  ),
  CHECK (
    (trang_thai = 'PENDING' AND nguoi_duyet_id IS NULL AND duyet_luc IS NULL)
    OR (trang_thai <> 'PENDING' AND nguoi_duyet_id IS NOT NULL AND duyet_luc IS NOT NULL)
  ),
  CHECK (
    (trang_thai = 'PENDING' AND ly_do_quyet_dinh IS NULL)
    OR (trang_thai <> 'PENDING' AND ly_do_quyet_dinh IS NOT NULL)
  )
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_chuyen_di_nhan_su_pending
  ON chuyen_di_quyet_dinh_nhan_su (chuyen_di_id)
  WHERE trang_thai = 'PENDING';

CREATE INDEX IF NOT EXISTS idx_chuyen_di_nhan_su_latest
  ON chuyen_di_quyet_dinh_nhan_su (chuyen_di_id, duyet_luc DESC, id DESC)
  WHERE trang_thai IN ('REPLACED', 'DRIVER_ONLY');

WITH duplicate_qr AS (
  SELECT id,
    row_number() OVER (
      PARTITION BY phu_huynh_id, hoc_sinh_id
      ORDER BY tao_luc DESC, id DESC
    ) AS row_number
  FROM ma_qr_hoc_sinh
  WHERE thu_hoi_luc IS NULL
)
UPDATE ma_qr_hoc_sinh qr
SET thu_hoi_luc = NOW()
FROM duplicate_qr
WHERE qr.id = duplicate_qr.id
  AND duplicate_qr.row_number > 1;

CREATE UNIQUE INDEX IF NOT EXISTS uq_ma_qr_hoc_sinh_active_owner
  ON ma_qr_hoc_sinh (phu_huynh_id, hoc_sinh_id)
  WHERE thu_hoi_luc IS NULL;

ALTER TABLE chuyen_di_quyet_dinh_nhan_su ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE chuyen_di_quyet_dinh_nhan_su
  FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE chuyen_di_quyet_dinh_nhan_su_id_seq
  FROM anon, authenticated;
