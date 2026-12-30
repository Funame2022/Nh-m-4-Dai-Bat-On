ALTER TABLE tai_xe
  ALTER COLUMN so_gplx DROP NOT NULL,
  ALTER COLUMN trang_thai_ho_so SET DEFAULT 'DRAFT',
  ADD COLUMN IF NOT EXISTS ngay_sinh DATE,
  ADD COLUMN IF NOT EXISTS que_quan TEXT,
  ADD COLUMN IF NOT EXISTS dia_chi_thuong_tru TEXT,
  ADD COLUMN IF NOT EXISTS ho_so_phien_ban INT NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS ho_so_tao_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS ho_so_cap_nhat_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS ho_so_cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS ho_so_gui_duyet_luc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ho_so_can_duyet_hai_cap BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE tai_xe
  DROP CONSTRAINT IF EXISTS tai_xe_trang_thai_ho_so_check,
  ADD CONSTRAINT tai_xe_trang_thai_ho_so_check CHECK (
    trang_thai_ho_so IN (
      'NHAP',
      'CHO_BO_SUNG',
      'CHO_DUYET',
      'DAT',
      'SAP_HET_HAN',
      'KHONG_DU_DIEU_KIEN',
      'KHOA',
      'DRAFT',
      'PENDING_REVIEW',
      'ACTIVE',
      'SUSPENDED'
    )
  );

ALTER TABLE tai_xe_ho_so_tai_lieu
  ADD COLUMN IF NOT EXISTS da_xoa_luc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ngay_lay_mau DATE,
  ADD COLUMN IF NOT EXISTS ngay_ky DATE,
  ADD COLUMN IF NOT EXISTS han_su_dung_nguon VARCHAR(20),
  ADD COLUMN IF NOT EXISTS cau_hinh_han_su_dung JSONB;

ALTER TABLE tai_xe_ho_so_tai_lieu
  DROP CONSTRAINT IF EXISTS tai_xe_ho_so_tai_lieu_han_su_dung_nguon_check,
  ADD CONSTRAINT tai_xe_ho_so_tai_lieu_han_su_dung_nguon_check CHECK (
    han_su_dung_nguon IS NULL
    OR han_su_dung_nguon IN ('IN_DOCUMENT', 'SYSTEM_CONFIG', 'PER_SHIFT')
  );

ALTER TABLE tai_xe_ho_so_tai_lieu
  DROP CONSTRAINT IF EXISTS tai_xe_ho_so_tai_lieu_loai_tai_lieu_check,
  ADD CONSTRAINT tai_xe_ho_so_tai_lieu_loai_tai_lieu_check CHECK (
    loai_tai_lieu IN (
      'CCCD_TREN',
      'CCCD_DUOI',
      'GPLX_TREN',
      'GPLX_DUOI',
      'KHAM_SUCKHOE',
      'XET_NGHIEM_MA_TUY',
      'BIEN_BAN_NONG_DO_CON',
      'ANH_CHAN_DUNG',
      'NGHIEPVU_VANTAI',
      'HOPDONG',
      'DAO_TAO',
      'SO_CAP_CUU'
    )
  ),
  DROP CONSTRAINT IF EXISTS tai_xe_ho_so_tai_lieu_trang_thai_check,
  ADD CONSTRAINT tai_xe_ho_so_tai_lieu_trang_thai_check CHECK (
    trang_thai IN ('CHO_XAC_MINH', 'DAT', 'TU_CHOI', 'BI_THU_HOI', 'DA_XOA')
  ),
  DROP CONSTRAINT IF EXISTS tai_xe_ho_so_tai_lieu_kich_thuoc_check,
  ADD CONSTRAINT tai_xe_ho_so_tai_lieu_kich_thuoc_check CHECK (
    kich_thuoc > 0
    AND (
      (content_type = 'application/pdf' AND kich_thuoc <= 20971520)
      OR
      (content_type IN ('image/jpeg', 'image/png', 'image/heic') AND kich_thuoc <= 10485760)
    )
  );

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu_phien_ban (
  id BIGSERIAL PRIMARY KEY,
  tai_lieu_id BIGINT NOT NULL REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE RESTRICT,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE RESTRICT,
  phien_ban INT NOT NULL CHECK (phien_ban > 0),
  object_key TEXT NOT NULL UNIQUE,
  content_type VARCHAR(100) NOT NULL CHECK (
    content_type IN ('image/jpeg', 'image/png', 'image/heic', 'application/pdf')
  ),
  kich_thuoc BIGINT NOT NULL CHECK (
    kich_thuoc > 0
    AND (
      (content_type = 'application/pdf' AND kich_thuoc <= 20971520)
      OR
      (content_type IN ('image/jpeg', 'image/png', 'image/heic') AND kich_thuoc <= 10485760)
    )
  ),
  sha256 CHAR(64) NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  trang_thai_chat_luong VARCHAR(24) NOT NULL DEFAULT 'CHO_KIEM_TRA' CHECK (
    trang_thai_chat_luong IN ('CHO_KIEM_TRA', 'DAT', 'KHONG_DAT', 'LOI_KIEM_TRA')
  ),
  ket_qua_chat_luong JSONB,
  nguoi_tai_len_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (tai_lieu_id, phien_ban)
);

ALTER TABLE tai_xe_ho_so_tai_lieu
  ADD COLUMN IF NOT EXISTS phien_ban_hien_tai_id BIGINT
    REFERENCES tai_xe_ho_so_tai_lieu_phien_ban(id) ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS idx_tai_lieu_phien_ban_driver_latest
  ON tai_xe_ho_so_tai_lieu_phien_ban (tai_xe_id, tai_lieu_id, phien_ban DESC);

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_ocr_job (
  id UUID PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE RESTRICT,
  tai_lieu_id BIGINT NOT NULL REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE RESTRICT,
  phien_ban_tai_lieu_id BIGINT NOT NULL UNIQUE
    REFERENCES tai_xe_ho_so_tai_lieu_phien_ban(id) ON DELETE RESTRICT,
  trang_thai VARCHAR(24) NOT NULL DEFAULT 'QUEUED' CHECK (
    trang_thai IN (
      'QUEUED',
      'QUALITY_CHECKING',
      'QUALITY_FAILED',
      'OCR_PROCESSING',
      'NEEDS_MANUAL_INPUT',
      'READY_FOR_REVIEW',
      'FAILED'
    )
  ),
  so_lan_thu INT NOT NULL DEFAULT 0 CHECK (so_lan_thu >= 0),
  worker_id VARCHAR(100),
  worker_lease_until TIMESTAMPTZ,
  ket_qua_chat_luong JSONB,
  ket_qua_truong JSONB,
  ma_loi VARCHAR(64),
  tao_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  bat_dau_luc TIMESTAMPTZ,
  hoan_tat_luc TIMESTAMPTZ,
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE tai_xe_ho_so_ocr_job
  ADD COLUMN IF NOT EXISTS worker_id VARCHAR(100),
  ADD COLUMN IF NOT EXISTS worker_lease_until TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_tai_xe_ocr_job_queue
  ON tai_xe_ho_so_ocr_job (tao_luc, id)
  WHERE trang_thai = 'QUEUED';

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_truong_nguon (
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE RESTRICT,
  ten_truong VARCHAR(64) NOT NULL,
  nguon VARCHAR(20) NOT NULL CHECK (nguon IN ('OCR', 'MANUAL', 'SYSTEM_CONFIG')),
  do_tin_cay NUMERIC(5, 4) CHECK (do_tin_cay BETWEEN 0 AND 1),
  phien_ban_tai_lieu_id BIGINT
    REFERENCES tai_xe_ho_so_tai_lieu_phien_ban(id) ON DELETE RESTRICT,
  ly_do_nhap_tay VARCHAR(500),
  cap_nhat_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (tai_xe_id, ten_truong),
  CHECK (
    (nguon = 'MANUAL' AND ly_do_nhap_tay IS NOT NULL AND length(btrim(ly_do_nhap_tay)) >= 3)
    OR (nguon <> 'MANUAL' AND ly_do_nhap_tay IS NULL)
  ),
  CHECK (
    nguon <> 'OCR'
    OR (do_tin_cay IS NOT NULL AND phien_ban_tai_lieu_id IS NOT NULL)
  )
);

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_duyet (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE RESTRICT,
  phien_ban_ho_so INT NOT NULL CHECK (phien_ban_ho_so > 0),
  cap_duyet SMALLINT NOT NULL CHECK (cap_duyet IN (1, 2)),
  quyet_dinh VARCHAR(20) NOT NULL CHECK (quyet_dinh IN ('DUYET', 'TRA_BO_SUNG')),
  nguoi_duyet_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE RESTRICT,
  ly_do TEXT,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (tai_xe_id, phien_ban_ho_so, cap_duyet)
);

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_cau_hinh (
  ma_cau_hinh VARCHAR(40) PRIMARY KEY CHECK (
    ma_cau_hinh IN ('KHOE_NGAY_HIEU_LUC', 'MA_TUY_NGAY_HIEU_LUC')
  ),
  so_ngay_hieu_luc INT NOT NULL CHECK (so_ngay_hieu_luc BETWEEN 1 AND 3650),
  moc_ngay VARCHAR(20) NOT NULL CHECK (moc_ngay IN ('NGAY_KHAM', 'NGAY_LAY_MAU', 'NGAY_KY')),
  nguoi_xac_nhan_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  xac_nhan_luc TIMESTAMPTZ,
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (
    (nguoi_xac_nhan_id IS NULL AND xac_nhan_luc IS NULL)
    OR (nguoi_xac_nhan_id IS NOT NULL AND xac_nhan_luc IS NOT NULL)
  )
);

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_cau_hinh_lich_su (
  id BIGSERIAL PRIMARY KEY,
  ma_cau_hinh VARCHAR(40) NOT NULL,
  gia_tri_cu JSONB,
  gia_tri_moi JSONB NOT NULL,
  nguoi_thuc_hien_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO tai_xe_ho_so_cau_hinh (ma_cau_hinh, so_ngay_hieu_luc, moc_ngay)
VALUES ('KHOE_NGAY_HIEU_LUC', 365, 'NGAY_KHAM')
ON CONFLICT (ma_cau_hinh) DO NOTHING;

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_audit (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE RESTRICT,
  su_kien VARCHAR(40) NOT NULL CHECK (
    su_kien IN (
      'TAO_NHAP',
      'SUA_TRUONG',
      'GUI_DUYET',
      'DUYET',
      'TRA_BO_SUNG',
      'KICH_HOAT',
      'TAM_KHOA',
      'OCR_XAC_NHAN',
      'CAU_HINH_HAN'
    )
  ),
  ten_truong VARCHAR(64),
  chi_tiet JSONB NOT NULL DEFAULT '{}'::jsonb,
  nguoi_thuc_hien_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tai_xe_ho_so_duyet_latest
  ON tai_xe_ho_so_duyet (tai_xe_id, phien_ban_ho_so DESC, cap_duyet);
CREATE INDEX IF NOT EXISTS idx_tai_xe_ho_so_audit_latest
  ON tai_xe_ho_so_audit (tai_xe_id, tao_luc DESC, id DESC);

ALTER TABLE tai_xe_ho_so_tai_lieu_phien_ban ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_ocr_job ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_truong_nguon ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_duyet ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_cau_hinh ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_cau_hinh_lich_su ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_audit ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE
  tai_xe_ho_so_tai_lieu_phien_ban,
  tai_xe_ho_so_ocr_job,
  tai_xe_ho_so_truong_nguon,
  tai_xe_ho_so_duyet,
  tai_xe_ho_so_cau_hinh,
  tai_xe_ho_so_cau_hinh_lich_su,
  tai_xe_ho_so_audit
FROM anon, authenticated;

REVOKE ALL PRIVILEGES ON SEQUENCE
  tai_xe_ho_so_tai_lieu_phien_ban_id_seq,
  tai_xe_ho_so_duyet_id_seq,
  tai_xe_ho_so_cau_hinh_lich_su_id_seq,
  tai_xe_ho_so_audit_id_seq
FROM anon, authenticated;

DO $$
BEGIN
  IF to_regnamespace('storage') IS NOT NULL THEN
    UPDATE storage.buckets
    SET public = FALSE,
        file_size_limit = 20971520,
        allowed_mime_types = ARRAY[
          'image/jpeg', 'image/png', 'image/heic', 'application/pdf'
        ]
    WHERE id = 'staff-credentials';
  END IF;
END
$$;
