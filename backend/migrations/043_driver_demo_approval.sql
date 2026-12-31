CREATE TABLE IF NOT EXISTS tai_xe_demo_phe_duyet (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  trang_thai VARCHAR(16) NOT NULL CHECK (trang_thai IN ('DAT', 'THU_HOI')),
  phien_ban_ho_so INT NOT NULL CHECK (phien_ban_ho_so >= 1),
  ghi_chu TEXT NOT NULL CHECK (length(btrim(ghi_chu)) BETWEEN 10 AND 500),
  nguoi_thuc_hien_id INT NOT NULL REFERENCES nguoi_dung(id),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tai_xe_demo_phe_duyet_latest
  ON tai_xe_demo_phe_duyet (tai_xe_id, id DESC);

ALTER TABLE tai_xe_demo_phe_duyet ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_demo_phe_duyet FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_demo_phe_duyet_id_seq
  FROM anon, authenticated;
