ALTER TABLE tai_xe
  ADD COLUMN IF NOT EXISTS hang_gplx VARCHAR(8),
  ADD COLUMN IF NOT EXISTS ngay_cap_gplx DATE,
  ADD COLUMN IF NOT EXISTS trang_thai_gplx VARCHAR(24) NOT NULL DEFAULT 'CHO_XAC_MINH',
  ADD COLUMN IF NOT EXISTS gplx_xac_minh_luc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS gplx_xac_minh_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS gplx_ly_do_tu_choi TEXT,
  ADD COLUMN IF NOT EXISTS han_ho_so DATE;

ALTER TABLE tai_xe
  DROP CONSTRAINT IF EXISTS tai_xe_hang_gplx_check,
  ADD CONSTRAINT tai_xe_hang_gplx_check CHECK (
    hang_gplx IS NULL OR hang_gplx IN (
      'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE'
    )
  ),
  DROP CONSTRAINT IF EXISTS tai_xe_trang_thai_gplx_check,
  ADD CONSTRAINT tai_xe_trang_thai_gplx_check CHECK (
    trang_thai_gplx IN ('CHO_XAC_MINH', 'DAT', 'TU_CHOI', 'BI_THU_HOI')
  ),
  DROP CONSTRAINT IF EXISTS tai_xe_gplx_issue_expiry_check,
  ADD CONSTRAINT tai_xe_gplx_issue_expiry_check CHECK (
    ngay_cap_gplx IS NULL OR han_gplx IS NULL OR ngay_cap_gplx <= han_gplx
  );

UPDATE tai_xe
SET han_ho_so = CURRENT_DATE + 30
WHERE han_ho_so IS NULL;

ALTER TABLE tai_xe
  ALTER COLUMN han_ho_so SET DEFAULT (CURRENT_DATE - 1),
  ALTER COLUMN han_ho_so SET NOT NULL;

ALTER TABLE xe
  ADD COLUMN IF NOT EXISTS hang_gplx_yeu_cau VARCHAR(8);

ALTER TABLE xe
  DROP CONSTRAINT IF EXISTS xe_hang_gplx_yeu_cau_check,
  ADD CONSTRAINT xe_hang_gplx_yeu_cau_check CHECK (
    hang_gplx_yeu_cau IS NULL OR hang_gplx_yeu_cau IN (
      'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE'
    )
  );

CREATE TABLE IF NOT EXISTS tai_xe_gplx_lich_su (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  trang_thai VARCHAR(24) NOT NULL CHECK (
    trang_thai IN ('CHO_XAC_MINH', 'DAT', 'TU_CHOI', 'BI_THU_HOI')
  ),
  hang_gplx VARCHAR(8),
  han_gplx DATE,
  nguoi_thuc_hien_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ghi_chu TEXT,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tai_xe_gplx_lich_su_latest
  ON tai_xe_gplx_lich_su (tai_xe_id, tao_luc DESC, id DESC);

INSERT INTO tai_xe_gplx_lich_su (
  tai_xe_id, trang_thai, hang_gplx, han_gplx, ghi_chu
)
SELECT id, trang_thai_gplx, hang_gplx, han_gplx,
  'Hồ sơ hiện có được chuyển sang trạng thái cần Admin xác minh.'
FROM tai_xe;

ALTER TABLE tai_xe_gplx_lich_su ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_gplx_lich_su FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_gplx_lich_su_id_seq
  FROM anon, authenticated;
