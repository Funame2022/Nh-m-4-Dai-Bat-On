CREATE TABLE IF NOT EXISTS phien_dang_nhap (
  id UUID PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  auth_version INT NOT NULL,
  ung_dung VARCHAR(10) NOT NULL CHECK (ung_dung IN ('ADMIN', 'CLIENT')),
  nen_tang VARCHAR(24),
  phien_ban_app VARCHAR(32),
  ten_thiet_bi VARCHAR(120),
  ip_bam VARCHAR(64),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  het_han_luc TIMESTAMPTZ NOT NULL,
  thu_hoi_luc TIMESTAMPTZ,
  ly_do_thu_hoi VARCHAR(32),
  CHECK (thu_hoi_luc IS NULL OR thu_hoi_luc >= tao_luc)
);

CREATE INDEX IF NOT EXISTS idx_phien_dang_nhap_user_tao_luc
  ON phien_dang_nhap (nguoi_dung_id, tao_luc DESC);

CREATE INDEX IF NOT EXISTS idx_phien_dang_nhap_user_active
  ON phien_dang_nhap (nguoi_dung_id, het_han_luc DESC)
  WHERE thu_hoi_luc IS NULL;

CREATE TABLE IF NOT EXISTS su_kien_bao_mat (
  id BIGSERIAL PRIMARY KEY,
  nguoi_dung_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  phien_id UUID REFERENCES phien_dang_nhap(id) ON DELETE SET NULL,
  loai VARCHAR(32) NOT NULL CHECK (
    loai IN (
      'DANG_NHAP_THANH_CONG',
      'DANG_NHAP_THAT_BAI',
      'THU_HOI_PHIEN',
      'DOI_MAT_KHAU'
    )
  ),
  ung_dung VARCHAR(10) CHECK (ung_dung IS NULL OR ung_dung IN ('ADMIN', 'CLIENT')),
  ip_bam VARCHAR(64),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_su_kien_bao_mat_user_tao_luc
  ON su_kien_bao_mat (nguoi_dung_id, tao_luc DESC);

CREATE TABLE IF NOT EXISTS gioi_han_dang_nhap (
  khoa_bam TEXT PRIMARY KEY CHECK (khoa_bam ~ '^[0-9a-f]{64}$'),
  so_lan_that_bai INT NOT NULL DEFAULT 0 CHECK (so_lan_that_bai >= 0),
  cua_so_bat_dau_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  bi_chan_den TIMESTAMPTZ,
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE phien_dang_nhap ENABLE ROW LEVEL SECURITY;
ALTER TABLE su_kien_bao_mat ENABLE ROW LEVEL SECURITY;
ALTER TABLE gioi_han_dang_nhap ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE phien_dang_nhap, su_kien_bao_mat,
  gioi_han_dang_nhap FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE su_kien_bao_mat_id_seq
  FROM anon, authenticated;
