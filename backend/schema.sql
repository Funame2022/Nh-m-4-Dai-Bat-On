-- =====================================================================
-- SCHEMA CƠ SỞ DỮ LIỆU: HỆ THỐNG QUẢN LÝ XE ĐƯA ĐÓN HỌC SINH (ĐỀ 07)
-- =====================================================================

CREATE TABLE IF NOT EXISTS truong (
  id SERIAL PRIMARY KEY,
  ten VARCHAR(150) NOT NULL,
  dia_chi TEXT
);

CREATE TABLE IF NOT EXISTS lop (
  id SERIAL PRIMARY KEY,
  truong_id INT NOT NULL REFERENCES truong(id) ON DELETE CASCADE,
  ten_lop VARCHAR(50) NOT NULL
);

CREATE TABLE IF NOT EXISTS nguoi_dung (
  id SERIAL PRIMARY KEY,
  email VARCHAR(150) UNIQUE NOT NULL,
  mat_khau_hash TEXT NOT NULL,
  ho_ten VARCHAR(120) NOT NULL,
  sdt VARCHAR(20),
  vai_tro VARCHAR(20) NOT NULL CHECK (vai_tro IN ('QUAN_LY', 'TAI_XE', 'BAO_MAU', 'PHU_HUYNH')),
  dang_hoat_dong BOOLEAN NOT NULL DEFAULT TRUE,
  auth_version INT NOT NULL DEFAULT 0 CHECK (auth_version >= 0),
  tao_luc TIMESTAMP DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS nguoi_dung_email_ci_key
  ON nguoi_dung (lower(btrim(email)));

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
  lan_hoat_dong_luc TIMESTAMPTZ,
  user_agent TEXT,
  loai_thiet_bi VARCHAR(24),
  he_dieu_hanh VARCHAR(64),
  trinh_duyet VARCHAR(64),
  thiet_bi_label VARCHAR(180),
  request_id VARCHAR(64),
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
      'DANG_NHAP_BI_CHAN',
      'THU_HOI_PHIEN',
      'DOI_MAT_KHAU'
    )
  ),
  ung_dung VARCHAR(10) CHECK (ung_dung IS NULL OR ung_dung IN ('ADMIN', 'CLIENT')),
  ip_bam VARCHAR(64),
  trang_thai VARCHAR(24) NOT NULL DEFAULT 'THONG_TIN',
  phuong_thuc_xac_thuc VARCHAR(24),
  loai_thiet_bi VARCHAR(24),
  he_dieu_hanh VARCHAR(64),
  trinh_duyet VARCHAR(64),
  user_agent TEXT,
  dia_diem_uoc_tinh VARCHAR(180),
  muc_rui_ro VARCHAR(16),
  ma_loi VARCHAR(64),
  request_id VARCHAR(64),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_su_kien_bao_mat_user_tao_luc
  ON su_kien_bao_mat (nguoi_dung_id, tao_luc DESC);

CREATE INDEX IF NOT EXISTS idx_su_kien_bao_mat_user_status_time
  ON su_kien_bao_mat (nguoi_dung_id, trang_thai, tao_luc DESC);

CREATE TABLE IF NOT EXISTS canh_bao_bao_mat (
  id BIGSERIAL PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  su_kien_id BIGINT REFERENCES su_kien_bao_mat(id) ON DELETE SET NULL,
  loai VARCHAR(32) NOT NULL,
  muc_do VARCHAR(16) NOT NULL DEFAULT 'TRUNG_BINH',
  trang_thai VARCHAR(32) NOT NULL DEFAULT 'MO',
  ly_do TEXT,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  xu_ly_luc TIMESTAMPTZ,
  xu_ly_boi VARCHAR(32)
);

CREATE INDEX IF NOT EXISTS idx_canh_bao_bao_mat_user_time
  ON canh_bao_bao_mat (nguoi_dung_id, tao_luc DESC);

CREATE INDEX IF NOT EXISTS idx_canh_bao_bao_mat_user_status
  ON canh_bao_bao_mat (nguoi_dung_id, trang_thai);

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
ALTER TABLE canh_bao_bao_mat ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE phien_dang_nhap, su_kien_bao_mat,
  gioi_han_dang_nhap, canh_bao_bao_mat FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE su_kien_bao_mat_id_seq,
  canh_bao_bao_mat_id_seq
  FROM anon, authenticated;

CREATE TABLE IF NOT EXISTS tai_xe (
  id SERIAL PRIMARY KEY,
  nguoi_dung_id INT UNIQUE NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  so_gplx VARCHAR(50) NOT NULL,
  han_gplx DATE,
  ngay_vao_lam DATE,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'DANG_HOAT_DONG',
  ma_cccd VARCHAR(20),
  ngay_cap_cccd DATE,
  han_cccd DATE,
  hang_gplx VARCHAR(8) CHECK (
    hang_gplx IS NULL OR hang_gplx IN (
      'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE'
    )
  ),
  ngay_cap_gplx DATE,
  nguoi_lien_he_khan_cap VARCHAR(120),
  sdt_lien_he_khan_cap VARCHAR(20),
  anh_chan_dung_path TEXT,
  cccd_truoc_path TEXT,
  cccd_sau_path TEXT,
  gplx_truoc_path TEXT,
  gplx_sau_path TEXT,
  trang_thai_gplx VARCHAR(24) NOT NULL DEFAULT 'CHO_XAC_MINH' CHECK (
    trang_thai_gplx IN ('CHO_XAC_MINH', 'DAT', 'TU_CHOI', 'BI_THU_HOI')
  ),
  gplx_xac_minh_luc TIMESTAMPTZ,
  gplx_xac_minh_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  gplx_ly_do_tu_choi TEXT,
  han_ho_so DATE NOT NULL DEFAULT (CURRENT_DATE - 1),
  CHECK (ngay_cap_gplx IS NULL OR han_gplx IS NULL OR ngay_cap_gplx <= han_gplx)
);

CREATE TABLE IF NOT EXISTS bao_mau (
  id SERIAL PRIMARY KEY,
  nguoi_dung_id INT UNIQUE NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  ghi_chu TEXT,
  ngay_vao_lam DATE,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'DANG_HOAT_DONG',
  nguoi_lien_he_khan_cap VARCHAR(120),
  sdt_lien_he_khan_cap VARCHAR(20),
  chung_chi_so_cuu VARCHAR(50),
  han_chung_chi_so_cuu DATE,
  ma_cccd VARCHAR(20),
  ngay_cap_cccd DATE,
  han_cccd DATE,
  anh_chan_dung_path TEXT,
  cccd_truoc_path TEXT,
  cccd_sau_path TEXT,
  chung_chi_so_cuu_path TEXT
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

ALTER TABLE tai_xe_gplx_lich_su ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_gplx_lich_su FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_gplx_lich_su_id_seq
  FROM anon, authenticated;

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  loai_tai_lieu VARCHAR(32) NOT NULL CHECK (
    loai_tai_lieu IN (
      'CCCD_TREN',
      'CCCD_DUOI',
      'GPLX_TREN',
      'GPLX_DUOI',
      'KHAM_SUCKHOE',
      'NGHIEPVU_VANTAI',
      'HOPDONG',
      'DAO_TAO',
      'SO_CAP_CUU'
    )
  ),
  ten_goc VARCHAR(255),
  duong_dan_luu_tru TEXT NOT NULL,
  content_type VARCHAR(100) NOT NULL,
  kich_thuoc BIGINT NOT NULL CHECK (kich_thuoc > 0 AND kich_thuoc <= 10485760),
  so_tai_lieu VARCHAR(80),
  ngay_cap DATE,
  han_su_dung DATE,
  trang_thai VARCHAR(24) NOT NULL DEFAULT 'CHO_XAC_MINH' CHECK (
    trang_thai IN ('CHO_XAC_MINH', 'DAT', 'TU_CHOI', 'BI_THU_HOI')
  ),
  ly_do_tu_choi TEXT,
  nguoi_tai_len_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  nguoi_xac_minh_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tai_len_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  xac_minh_luc TIMESTAMPTZ,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_tai_xe_tai_lieu_loai
  ON tai_xe_ho_so_tai_lieu (tai_xe_id, loai_tai_lieu);

CREATE INDEX IF NOT EXISTS idx_tai_xe_tai_lieu_trang_thai
  ON tai_xe_ho_so_tai_lieu (tai_xe_id, trang_thai, han_su_dung);

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu_lich_su (
  id BIGSERIAL PRIMARY KEY,
  tai_lieu_id BIGINT REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE SET NULL,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  loai_tai_lieu VARCHAR(32) NOT NULL,
  hanh_dong VARCHAR(24) NOT NULL CHECK (
    hanh_dong IN ('TAI_LEN', 'THAY_THE', 'XEM', 'XAC_MINH', 'TU_CHOI', 'THU_HOI', 'XOA')
  ),
  duong_dan_cu TEXT,
  duong_dan_moi TEXT,
  nguoi_thuc_hien_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ghi_chu TEXT,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tai_lieu_lich_su_tai_xe
  ON tai_xe_ho_so_tai_lieu_lich_su (tai_xe_id, tao_luc DESC, id DESC);

ALTER TABLE tai_xe
  ADD COLUMN IF NOT EXISTS trang_thai_ho_so VARCHAR(24) NOT NULL DEFAULT 'CHO_BO_SUNG',
  ADD COLUMN IF NOT EXISTS ho_so_xac_minh_luc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ho_so_xac_minh_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS ho_so_ly_do TEXT;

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
      'KHOA'
    )
  );

ALTER TABLE tai_xe_ho_so_tai_lieu ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_tai_lieu_lich_su ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_ho_so_tai_lieu,
  tai_xe_ho_so_tai_lieu_lich_su FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_ho_so_tai_lieu_id_seq,
  tai_xe_ho_so_tai_lieu_lich_su_id_seq FROM anon, authenticated;

CREATE TABLE IF NOT EXISTS xe (
  id SERIAL PRIMARY KEY,
  bien_so VARCHAR(30) UNIQUE NOT NULL,
  suc_chua INT NOT NULL DEFAULT 29,
  han_dang_kiem DATE,
  hang_gplx_yeu_cau VARCHAR(8) CHECK (
    hang_gplx_yeu_cau IS NULL OR hang_gplx_yeu_cau IN (
      'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE'
    )
  )
);

CREATE TABLE IF NOT EXISTS tuyen (
  id SERIAL PRIMARY KEY,
  ten_tuyen VARCHAR(150) NOT NULL,
  xe_id INT NOT NULL REFERENCES xe(id),
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id),
  bao_mau_id INT REFERENCES bao_mau(id),
  phien_ban_phan_cong INT NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS diem_dung (
  id SERIAL PRIMARY KEY,
  tuyen_id INT NOT NULL REFERENCES tuyen(id) ON DELETE CASCADE,
  thu_tu INT NOT NULL,
  ten VARCHAR(150) NOT NULL,
  vi_do DOUBLE PRECISION,
  kinh_do DOUBLE PRECISION,
  gio_du_kien VARCHAR(10),
  gio_du_kien_don_sang VARCHAR(5),
  gio_du_kien_tra_chieu VARCHAR(5),
  google_place_id VARCHAR(512),
  goong_place_id VARCHAR(512),
  dia_chi TEXT,
  CONSTRAINT diem_dung_vi_tri_hop_le_check CHECK (
    (vi_do IS NULL AND kinh_do IS NULL)
    OR (vi_do IS NOT NULL AND kinh_do IS NOT NULL)
  ),
  CONSTRAINT diem_dung_google_place_id_khac_rong_check CHECK (
    google_place_id IS NULL
    OR (google_place_id <> '' AND google_place_id NOT LIKE '% %')
  ),
  CONSTRAINT diem_dung_goong_place_id_khac_rong_check CHECK (
    goong_place_id IS NULL
    OR (goong_place_id <> '' AND goong_place_id NOT LIKE '% %')
  ),
  UNIQUE (id, tuyen_id)
);

CREATE TABLE IF NOT EXISTS hoc_sinh (
  id SERIAL PRIMARY KEY,
  ma_hs VARCHAR(30) UNIQUE NOT NULL,
  ho_ten VARCHAR(120) NOT NULL,
  lop_id INT NOT NULL REFERENCES lop(id),
  anh_url TEXT
);

CREATE TABLE IF NOT EXISTS phu_huynh_hoc_sinh (
  phu_huynh_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  quan_he VARCHAR(50) DEFAULT 'PHU_HUYNH',
  PRIMARY KEY (phu_huynh_id, hoc_sinh_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS phu_huynh_hoc_sinh_hoc_sinh_id_key
  ON phu_huynh_hoc_sinh (hoc_sinh_id);

CREATE TABLE IF NOT EXISTS dang_ky_tuyen (
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  tuyen_id INT NOT NULL REFERENCES tuyen(id) ON DELETE CASCADE,
  diem_dung_id INT NOT NULL,
  chieu VARCHAR(20) NOT NULL CHECK (chieu IN ('DON_SANG', 'TRA_CHIEU')),
  PRIMARY KEY (hoc_sinh_id, chieu),
  FOREIGN KEY (diem_dung_id, tuyen_id) REFERENCES diem_dung(id, tuyen_id)
);

CREATE TABLE IF NOT EXISTS chuyen_di (
  id SERIAL PRIMARY KEY,
  tuyen_id INT REFERENCES tuyen(id),
  ngay DATE NOT NULL DEFAULT CURRENT_DATE,
  chieu VARCHAR(20) NOT NULL CHECK (chieu IN ('DON_SANG', 'TRA_CHIEU')),
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'CHUA_CHAY' CHECK (trang_thai IN ('CHUA_CHAY', 'DANG_CHAY', 'HOAN_THANH')),
  bat_dau_luc TIMESTAMP,
  ket_thuc_luc TIMESTAMP,
  chot_luc TIMESTAMP,
  chot_boi INT REFERENCES nguoi_dung(id),
  cau_hinh_chot JSONB,
  UNIQUE (tuyen_id, ngay, chieu)
);

CREATE TABLE IF NOT EXISTS diem_danh (
  id SERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  diem_dung_id INT REFERENCES diem_dung(id),
  su_kien VARCHAR(20) NOT NULL CHECK (su_kien IN ('LEN_XE', 'XUONG_XE')),
  thoi_diem TIMESTAMP DEFAULT NOW(),
  nguoi_dung_id INT REFERENCES nguoi_dung(id),
  UNIQUE (chuyen_di_id, hoc_sinh_id, su_kien)
);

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

CREATE TABLE IF NOT EXISTS kiem_tra_xe_chuyen (
  chuyen_di_id INT PRIMARY KEY REFERENCES chuyen_di(id) ON DELETE CASCADE,
  nguoi_kiem_tra_id INT NOT NULL REFERENCES nguoi_dung(id),
  cac_muc JSONB NOT NULL,
  ghi_chu TEXT,
  kiem_tra_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ngoai_le_boi INT REFERENCES nguoi_dung(id),
  ly_do_ngoai_le TEXT,
  CHECK (
    (ngoai_le_boi IS NULL AND ly_do_ngoai_le IS NULL)
    OR (ngoai_le_boi IS NOT NULL AND length(btrim(ly_do_ngoai_le)) BETWEEN 10 AND 500)
  )
);

CREATE TABLE IF NOT EXISTS ma_ban_giao (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  phu_huynh_id INT NOT NULL REFERENCES nguoi_dung(id),
  token_hash CHAR(64) NOT NULL UNIQUE,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  het_han_luc TIMESTAMPTZ NOT NULL,
  su_dung_luc TIMESTAMPTZ,
  thu_hoi_luc TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_ma_ban_giao_hieu_luc
  ON ma_ban_giao (chuyen_di_id, hoc_sinh_id, het_han_luc)
  WHERE su_dung_luc IS NULL AND thu_hoi_luc IS NULL;

CREATE TABLE IF NOT EXISTS ban_giao_hoc_sinh (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id),
  phu_huynh_id INT NOT NULL REFERENCES nguoi_dung(id),
  nguoi_giao_id INT NOT NULL REFERENCES nguoi_dung(id),
  ma_ban_giao_id BIGINT NOT NULL UNIQUE REFERENCES ma_ban_giao(id),
  ban_giao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (chuyen_di_id, hoc_sinh_id)
);

CREATE TABLE IF NOT EXISTS bao_cao_van_hanh (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  nguoi_bao_cao_id INT NOT NULL REFERENCES nguoi_dung(id),
  vai_tro VARCHAR(20) NOT NULL CHECK (vai_tro IN ('TAI_XE', 'BAO_MAU')),
  loai VARCHAR(30) NOT NULL CHECK (
    loai IN ('TRE_GIO', 'CHUONG_NGAI', 'HU_HONG_XE', 'KHAN_CAP', 'KHAC')
  ),
  muc_do VARCHAR(20) NOT NULL CHECK (muc_do IN ('THAP', 'TRUNG_BINH', 'CAO', 'KHAN_CAP')),
  noi_dung TEXT NOT NULL CHECK (length(btrim(noi_dung)) BETWEEN 5 AND 1000),
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'MOI' CHECK (
    trang_thai IN ('MOI', 'DANG_XU_LY', 'DA_GIAI_QUYET')
  ),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  xu_ly_boi INT REFERENCES nguoi_dung(id),
  ket_qua_xu_ly TEXT
);

CREATE INDEX IF NOT EXISTS idx_bao_cao_van_hanh_trip
  ON bao_cao_van_hanh (chuyen_di_id, tao_luc DESC);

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

CREATE TABLE IF NOT EXISTS vi_tri_xe (
  id SERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  vi_do DOUBLE PRECISION NOT NULL,
  kinh_do DOUBLE PRECISION NOT NULL,
  do_chinh_xac DOUBLE PRECISION,
  thoi_diem_do TIMESTAMP,
  thoi_diem TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_vi_tri_xe_chuyen_thoi_diem
  ON vi_tri_xe (chuyen_di_id, thoi_diem DESC);

CREATE TABLE IF NOT EXISTS bao_nghi (
  id SERIAL PRIMARY KEY,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  ngay DATE NOT NULL,
  ly_do TEXT,
  tao_boi INT REFERENCES nguoi_dung(id),
  da_chap_nhan BOOLEAN NOT NULL DEFAULT FALSE,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (trang_thai IN ('PENDING', 'APPROVED', 'REJECTED')),
  duyet_boi INT REFERENCES nguoi_dung(id),
  duyet_luc TIMESTAMP,
  UNIQUE (hoc_sinh_id, ngay)
);

CREATE TABLE IF NOT EXISTS don_nghi (
  id SERIAL PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id),
  tu_ngay DATE NOT NULL,
  den_ngay DATE NOT NULL,
  ly_do TEXT,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (trang_thai IN ('PENDING', 'APPROVED', 'REJECTED')),
  nguoi_duyet_id INT REFERENCES nguoi_dung(id),
  duyet_luc TIMESTAMP,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  CHECK (den_ngay >= tu_ngay)
);

CREATE INDEX IF NOT EXISTS idx_don_nghi_nhan_vien_ngay
  ON don_nghi (nguoi_dung_id, tu_ngay, den_ngay);

CREATE INDEX IF NOT EXISTS idx_don_nghi_trang_thai
  ON don_nghi (trang_thai);

CREATE TABLE IF NOT EXISTS thong_bao_cai_dat (
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  loai_su_kien VARCHAR(30) NOT NULL CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'BUS_NEAR_STOP', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED',
      'LEAVE_REQUEST_CREATED', 'LEAVE_APPROVED', 'LEAVE_REJECTED',
      'ABSENCE_REPORT_CREATED', 'ABSENCE_APPROVED', 'ABSENCE_REJECTED',
      'INCIDENT_REPORT_CREATED', 'TRIP_DELAYED', 'GPS_STALE'
    )
  ),
  bat BOOLEAN NOT NULL DEFAULT TRUE,
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  PRIMARY KEY (nguoi_dung_id, loai_su_kien)
);

CREATE TABLE IF NOT EXISTS thong_bao (
  id BIGSERIAL PRIMARY KEY,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  chuyen_di_id INT REFERENCES chuyen_di(id) ON DELETE CASCADE,
  loai_su_kien VARCHAR(30) NOT NULL CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'BUS_NEAR_STOP', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ABSENCE_APPROVED', 'ABSENCE_REJECTED', 'TRIP_DELAYED', 'GPS_STALE'
    )
  ),
  tieu_de VARCHAR(160) NOT NULL,
  noi_dung TEXT NOT NULL,
  khoa_chong_trung VARCHAR(180) NOT NULL UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_doc_luc TIMESTAMP,
  xoa_luc TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_nguoi_nhan_id
  ON thong_bao (nguoi_nhan_id, id DESC);

CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien (
  id BIGSERIAL PRIMARY KEY,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id),
  tuyen_id INT NOT NULL REFERENCES tuyen(id),
  loai_su_kien VARCHAR(30) NOT NULL
    CHECK (loai_su_kien IN (
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED',
      'INCIDENT_REPORT_CREATED', 'DRIVER_SUPPLEMENT_REQUEST'
    )),
  tieu_de VARCHAR(160) NOT NULL,
  noi_dung TEXT NOT NULL,
  khoa_chong_trung VARCHAR(200) NOT NULL UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_doc_luc TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_nhan_vien_nguoi_nhan
  ON thong_bao_nhan_vien (nguoi_nhan_id, id DESC);

CREATE TABLE IF NOT EXISTS ghi_chu_phu_huynh (
  id BIGSERIAL PRIMARY KEY,
  phu_huynh_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  nguoi_nhan_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tuyen_id INT REFERENCES tuyen(id) ON DELETE SET NULL,
  ma_yeu_cau VARCHAR(64) NOT NULL,
  noi_dung TEXT NOT NULL CHECK (
    length(btrim(noi_dung)) BETWEEN 1 AND 1000
  ),
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  xoa_luc TIMESTAMP,
  UNIQUE (phu_huynh_id, ma_yeu_cau)
);

CREATE INDEX IF NOT EXISTS idx_ghi_chu_phu_huynh_nguoi_nhan
  ON ghi_chu_phu_huynh (nguoi_nhan_id, id DESC);

CREATE INDEX IF NOT EXISTS idx_ghi_chu_phu_huynh_nguoi_gui
  ON ghi_chu_phu_huynh (phu_huynh_id, hoc_sinh_id, id DESC)
  WHERE xoa_luc IS NULL;

CREATE TABLE IF NOT EXISTS thiet_bi_thong_bao (
  id BIGSERIAL PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  fid VARCHAR(512) NOT NULL,
  ung_dung VARCHAR(10) NOT NULL CHECK (ung_dung IN ('ADMIN', 'CLIENT')),
  nen_tang VARCHAR(12) NOT NULL DEFAULT 'ANDROID'
    CHECK (nen_tang IN ('ANDROID', 'IOS')),
  loai_dinh_danh VARCHAR(10) NOT NULL DEFAULT 'FID'
    CHECK (loai_dinh_danh IN ('FID', 'TOKEN')),
  dang_hoat_dong BOOLEAN NOT NULL DEFAULT TRUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  UNIQUE (fid, ung_dung)
);

CREATE INDEX IF NOT EXISTS idx_thiet_bi_thong_bao_nguoi_nhan
  ON thiet_bi_thong_bao (nguoi_dung_id, ung_dung, dang_hoat_dong);

CREATE TABLE IF NOT EXISTS thong_bao_he_thong (
  id BIGSERIAL PRIMARY KEY,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  loai_su_kien VARCHAR(40) NOT NULL,
  tieu_de VARCHAR(160) NOT NULL,
  noi_dung TEXT NOT NULL,
  du_lieu JSONB NOT NULL DEFAULT '{}'::jsonb,
  khoa_chong_trung VARCHAR(220) NOT NULL UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_doc_luc TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_he_thong_nguoi_nhan
  ON thong_bao_he_thong (nguoi_nhan_id, id DESC);

CREATE TABLE IF NOT EXISTS thong_bao_outbox (
  id BIGSERIAL PRIMARY KEY,
  thong_bao_loai VARCHAR(20) NOT NULL
    CHECK (thong_bao_loai IN ('HE_THONG', 'PHU_HUYNH', 'NHAN_VIEN')),
  thong_bao_id BIGINT NOT NULL,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  ung_dung VARCHAR(10) NOT NULL CHECK (ung_dung IN ('ADMIN', 'CLIENT')),
  khoa_chong_trung VARCHAR(260) NOT NULL UNIQUE,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  trang_thai VARCHAR(12) NOT NULL DEFAULT 'PENDING'
    CHECK (trang_thai IN (
      'PENDING', 'PROCESSING', 'DISPATCHED', 'SENT', 'PARTIAL', 'FAILED'
    )),
  so_lan_thu INT NOT NULL DEFAULT 0,
  lan_thu_tiep_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  gui_luc TIMESTAMP,
  loi_cuoi TEXT
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_outbox_cho_gui
  ON thong_bao_outbox (trang_thai, lan_thu_tiep_luc, id);

CREATE TABLE IF NOT EXISTS thong_bao_gui (
  id BIGSERIAL PRIMARY KEY,
  outbox_id BIGINT NOT NULL REFERENCES thong_bao_outbox(id) ON DELETE CASCADE,
  thiet_bi_id BIGINT NOT NULL REFERENCES thiet_bi_thong_bao(id) ON DELETE CASCADE,
  trang_thai VARCHAR(12) NOT NULL DEFAULT 'PENDING'
    CHECK (trang_thai IN ('PENDING', 'PROCESSING', 'SENT', 'FAILED')),
  so_lan_thu INT NOT NULL DEFAULT 0,
  lan_thu_tiep_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  gui_luc TIMESTAMP,
  loi_cuoi TEXT,
  UNIQUE (outbox_id, thiet_bi_id)
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_gui_cho_gui
  ON thong_bao_gui (trang_thai, lan_thu_tiep_luc, id);

-- Chốt ở tầng dữ liệu: điểm danh chỉ nhận học sinh thuộc chuyến và điểm dừng
-- thuộc tuyến của chuyến đó.
CREATE OR REPLACE FUNCTION kiem_tra_diem_danh_thuoc_chuyen()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM chuyen_di cd
    JOIN dang_ky_tuyen dk
      ON dk.tuyen_id = cd.tuyen_id
     AND dk.chieu = cd.chieu
    WHERE cd.id = NEW.chuyen_di_id
      AND dk.hoc_sinh_id = NEW.hoc_sinh_id
  ) THEN
    RAISE EXCEPTION
      'Hoc sinh % khong thuoc danh sach dang ky cua chuyen %',
      NEW.hoc_sinh_id, NEW.chuyen_di_id
      USING ERRCODE = '23514';
  END IF;

  IF NEW.diem_dung_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM chuyen_di cd
    JOIN diem_dung dd ON dd.tuyen_id = cd.tuyen_id
    WHERE cd.id = NEW.chuyen_di_id
      AND dd.id = NEW.diem_dung_id
  ) THEN
    RAISE EXCEPTION
      'Diem dung % khong thuoc tuyen cua chuyen %',
      NEW.diem_dung_id, NEW.chuyen_di_id
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_kiem_tra_diem_danh_thuoc_chuyen ON diem_danh;
CREATE TRIGGER trg_kiem_tra_diem_danh_thuoc_chuyen
BEFORE INSERT OR UPDATE ON diem_danh
FOR EACH ROW EXECUTE FUNCTION kiem_tra_diem_danh_thuoc_chuyen();

CREATE OR REPLACE FUNCTION chan_thay_doi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;

  IF OLD.chot_luc IS NOT NULL THEN
    IF (to_jsonb(NEW) - ARRAY['trang_thai', 'bat_dau_luc', 'ket_thuc_luc'])
       IS DISTINCT FROM
       (to_jsonb(OLD) - ARRAY['trang_thai', 'bat_dau_luc', 'ket_thuc_luc']) THEN
      RAISE EXCEPTION 'Khong the sua cau hinh chuyen da duoc quan ly chot'
        USING ERRCODE = '23514';
    END IF;
    IF NEW.trang_thai IS DISTINCT FROM OLD.trang_thai
       AND NOT (
         (OLD.trang_thai = 'CHUA_CHAY' AND NEW.trang_thai = 'DANG_CHAY')
         OR (OLD.trang_thai = 'DANG_CHAY' AND NEW.trang_thai = 'HOAN_THANH')
       ) THEN
      RAISE EXCEPTION 'Trang thai chuyen da chot khong the quay lui'
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.chot_luc IS NOT NULL THEN
    IF OLD.trang_thai <> 'CHUA_CHAY'
       OR NEW.trang_thai <> 'CHUA_CHAY'
       OR NEW.chot_boi IS NULL
       OR NEW.cau_hinh_chot IS NULL
       OR (to_jsonb(NEW) - ARRAY['chot_luc', 'chot_boi', 'cau_hinh_chot'])
          IS DISTINCT FROM
          (to_jsonb(OLD) - ARRAY['chot_luc', 'chot_boi', 'cau_hinh_chot']) THEN
      RAISE EXCEPTION 'Chi duoc chot cau hinh cho chuyen chua chay va co snapshot'
        USING ERRCODE = '23514';
    END IF;
  ELSIF NEW.trang_thai = 'DANG_CHAY' THEN
    RAISE EXCEPTION 'Quan ly phai chot cau hinh truoc khi bat dau chuyen'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_thay_doi_chuyen_da_chot ON chuyen_di;
CREATE TRIGGER trg_chan_thay_doi_chuyen_da_chot
BEFORE UPDATE OR DELETE ON chuyen_di
FOR EACH ROW EXECUTE FUNCTION chan_thay_doi_chuyen_da_chot();

CREATE OR REPLACE FUNCTION chan_sua_tuyen_khi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  so_tuyen_id INT;
BEGIN
  so_tuyen_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END;
  PERFORM 1 FROM tuyen WHERE id = so_tuyen_id FOR UPDATE;
  IF EXISTS (
    SELECT 1 FROM chuyen_di
    WHERE tuyen_id = so_tuyen_id
      AND chot_luc IS NOT NULL
      AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
  ) THEN
    RAISE EXCEPTION 'Khong the sua tuyen khi con chuyen da chot chua hoan tat'
      USING ERRCODE = '23514';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_sua_tuyen_khi_chuyen_da_chot ON tuyen;
CREATE TRIGGER trg_chan_sua_tuyen_khi_chuyen_da_chot
BEFORE UPDATE OR DELETE ON tuyen
FOR EACH ROW EXECUTE FUNCTION chan_sua_tuyen_khi_chuyen_da_chot();

CREATE OR REPLACE FUNCTION chan_sua_diem_dung_khi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  tuyen_cu INT;
  tuyen_moi INT;
BEGIN
  IF TG_OP <> 'INSERT' THEN tuyen_cu := OLD.tuyen_id; END IF;
  IF TG_OP <> 'DELETE' THEN tuyen_moi := NEW.tuyen_id; END IF;
  PERFORM 1
  FROM tuyen
  WHERE id = ANY(ARRAY[tuyen_cu, tuyen_moi])
  ORDER BY id
  FOR UPDATE;
  IF EXISTS (
    SELECT 1 FROM chuyen_di
    WHERE tuyen_id = ANY(ARRAY[tuyen_cu, tuyen_moi])
      AND chot_luc IS NOT NULL
      AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
  ) THEN
    RAISE EXCEPTION 'Khong the sua diem dung khi con chuyen da chot chua hoan tat'
      USING ERRCODE = '23514';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_sua_diem_dung_khi_chuyen_da_chot ON diem_dung;
CREATE TRIGGER trg_chan_sua_diem_dung_khi_chuyen_da_chot
BEFORE INSERT OR UPDATE OR DELETE ON diem_dung
FOR EACH ROW EXECUTE FUNCTION chan_sua_diem_dung_khi_chuyen_da_chot();

CREATE OR REPLACE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  tuyen_cu INT;
  tuyen_moi INT;
BEGIN
  IF TG_OP <> 'INSERT' THEN tuyen_cu := OLD.tuyen_id; END IF;
  IF TG_OP <> 'DELETE' THEN tuyen_moi := NEW.tuyen_id; END IF;
  PERFORM 1
  FROM tuyen
  WHERE id = ANY(ARRAY[tuyen_cu, tuyen_moi])
  ORDER BY id
  FOR UPDATE;
  IF EXISTS (
    SELECT 1 FROM chuyen_di
    WHERE tuyen_id = ANY(ARRAY[tuyen_cu, tuyen_moi])
      AND chot_luc IS NOT NULL
      AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
  ) THEN
    RAISE EXCEPTION 'Khong the thay doi phan cong khi con chuyen da chot chua hoan tat'
      USING ERRCODE = '23514';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc
  ON dang_ky_tuyen;
CREATE TRIGGER trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc
BEFORE INSERT OR UPDATE OR DELETE ON dang_ky_tuyen
FOR EACH ROW EXECUTE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc();

-- =====================================================================
-- DẪN ĐƯỜNG TUYẾN CỐ ĐỊNH, LỆCH TUYẾN, PHÊ DUYỆT TUYẾN THAY THẾ
-- =====================================================================

CREATE TABLE IF NOT EXISTS phien_ban_tuyen (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  phien_ban INT NOT NULL CHECK (phien_ban >= 1),
  loai VARCHAR(24) NOT NULL DEFAULT 'GOC'
    CHECK (loai IN ('GOC', 'THAY_THE_DE_XUAT', 'THAY_THE_DA_DUYET')),
  nguon VARCHAR(24) NOT NULL DEFAULT 'GOONG',
  segments JSONB NOT NULL DEFAULT '[]'::jsonb,
  legs JSONB NOT NULL DEFAULT '[]'::jsonb,
  steps JSONB NOT NULL DEFAULT '[]'::jsonb,
  diem_dung JSONB NOT NULL DEFAULT '[]'::jsonb,
  tong_khoang_cach_m DOUBLE PRECISION,
  tong_thoi_gian_s DOUBLE PRECISION,
  trang_thai VARCHAR(24) NOT NULL DEFAULT 'HIEU_LUC'
    CHECK (trang_thai IN ('DE_XUAT', 'HIEU_LUC', 'HET_HIEU_LUC', 'TU_CHOI')),
  pham_vi_duyet VARCHAR(30)
    CHECK (pham_vi_duyet IS NULL OR pham_vi_duyet IN (
      'DEN_DIEM_DUNG_KE_TIEP', 'DEN_HET_CHUYEN', 'DEN_THOI_DIEM'
    )),
  diem_dung_ket_thuc_id INT,
  hieu_luc_tu TIMESTAMP,
  hieu_luc_den TIMESTAMP,
  tao_boi INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  UNIQUE (chuyen_di_id, phien_ban)
);

CREATE INDEX IF NOT EXISTS idx_phien_ban_tuyen_chuyen_trang_thai
  ON phien_ban_tuyen (chuyen_di_id, trang_thai, phien_ban DESC);

ALTER TABLE vi_tri_xe
  ADD COLUMN IF NOT EXISTS phien_ban_tuyen_id BIGINT REFERENCES phien_ban_tuyen(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS toc_do DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS huong DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS client_seq BIGINT,
  ADD COLUMN IF NOT EXISTS is_mocked BOOLEAN,
  ADD COLUMN IF NOT EXISTS nguon VARCHAR(20) DEFAULT 'GPS',
  ADD COLUMN IF NOT EXISTS nhan_luc TIMESTAMP DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS chat_luong VARCHAR(20),
  ADD COLUMN IF NOT EXISTS cross_track_m DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS progress_m DOUBLE PRECISION;

CREATE INDEX IF NOT EXISTS idx_vi_tri_xe_chuyen_sequence
  ON vi_tri_xe (chuyen_di_id, client_seq);

CREATE INDEX IF NOT EXISTS idx_vi_tri_xe_chuyen_thoi_diem_do
  ON vi_tri_xe (chuyen_di_id, (COALESCE(thoi_diem_do, thoi_diem)), id);

CREATE TABLE IF NOT EXISTS su_vu_lech_tuyen (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  phien_ban_tuyen_id BIGINT REFERENCES phien_ban_tuyen(id) ON DELETE SET NULL,
  loai VARCHAR(30) NOT NULL DEFAULT 'LECH_TUYEN'
    CHECK (loai IN (
      'LECH_TUYEN', 'MAT_TIN_HIEU', 'QUYEN_VI_TRI', 'GPS_NGHI_NGO', 'GPS_YEU'
    )),
  muc_do VARCHAR(20) NOT NULL DEFAULT 'THONG_TIN'
    CHECK (muc_do IN ('THONG_TIN', 'CANH_BAO', 'KHAN_CAP', 'NGHIEM_TRONG')),
  trang_thai VARCHAR(32) NOT NULL DEFAULT 'MOI'
    CHECK (trang_thai IN (
      'MOI', 'CANH_BAO_MEM', 'CANH_BAO_KHAN_CAP', 'CHO_PHE_DUYET',
      'TUYEN_THAY_THE_DA_DUYET', 'TU_CHOI', 'LEO_THANG', 'DA_HET_LECH', 'DA_DONG'
    )),
  vi_do DOUBLE PRECISION,
  kinh_do DOUBLE PRECISION,
  cross_track_m DOUBLE PRECISION,
  progress_m DOUBLE PRECISION,
  do_chinh_xac DOUBLE PRECISION,
  bat_dau_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  ket_thuc_luc TIMESTAMP,
  canh_bao_mem_luc TIMESTAMP,
  canh_bao_khan_cap_luc TIMESTAMP,
  su_vu_truoc_id BIGINT REFERENCES su_vu_lech_tuyen(id) ON DELETE SET NULL,
  ly_do_dong TEXT,
  du_lieu JSONB NOT NULL DEFAULT '{}'::jsonb,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_su_vu_chuyen_trang_thai
  ON su_vu_lech_tuyen (chuyen_di_id, trang_thai, id DESC);

CREATE UNIQUE INDEX IF NOT EXISTS uq_su_vu_lech_tuyen_dang_hoat_dong
  ON su_vu_lech_tuyen (chuyen_di_id)
  WHERE loai = 'LECH_TUYEN'
    AND trang_thai IN (
      'MOI', 'CANH_BAO_MEM', 'CANH_BAO_KHAN_CAP', 'CHO_PHE_DUYET',
      'TU_CHOI', 'LEO_THANG'
    );

CREATE TABLE IF NOT EXISTS yeu_cau_tuyen_thay_the (
  id BIGSERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  su_vu_id BIGINT,
  phien_ban_hien_tai_id BIGINT REFERENCES phien_ban_tuyen(id) ON DELETE SET NULL,
  phien_ban_de_xuat_id BIGINT REFERENCES phien_ban_tuyen(id) ON DELETE SET NULL,
  nguoi_gui_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  ly_do VARCHAR(80) NOT NULL,
  ghi_chu TEXT,
  vi_do DOUBLE PRECISION NOT NULL,
  kinh_do DOUBLE PRECISION NOT NULL,
  do_chinh_xac DOUBLE PRECISION,
  pham_vi_duyet VARCHAR(30) NOT NULL DEFAULT 'DEN_DIEM_DUNG_KE_TIEP'
    CHECK (pham_vi_duyet IN (
      'DEN_DIEM_DUNG_KE_TIEP', 'DEN_HET_CHUYEN', 'DEN_THOI_DIEM'
    )),
  hieu_luc_den TIMESTAMP,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'CHO_DUYET'
    CHECK (trang_thai IN ('CHO_DUYET', 'DA_DUYET', 'TU_CHOI', 'DA_HUY', 'HET_HAN')),
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_yeu_cau_tuyen_chuyen_trang_thai
  ON yeu_cau_tuyen_thay_the (chuyen_di_id, trang_thai, id DESC);

CREATE UNIQUE INDEX IF NOT EXISTS uq_yeu_cau_tuyen_cho_duyet
  ON yeu_cau_tuyen_thay_the (chuyen_di_id)
  WHERE trang_thai = 'CHO_DUYET';

CREATE TABLE IF NOT EXISTS quyet_dinh_tuyen (
  id BIGSERIAL PRIMARY KEY,
  yeu_cau_id BIGINT NOT NULL REFERENCES yeu_cau_tuyen_thay_the(id) ON DELETE CASCADE,
  admin_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  hanh_dong VARCHAR(24) NOT NULL
    CHECK (hanh_dong IN ('DA_XEM', 'DUYET', 'TU_CHOI', 'YEU_CAU_GIAI_TRINH')),
  pham_vi VARCHAR(30),
  hieu_luc_den TIMESTAMP,
  ly_do TEXT,
  idempotency_key VARCHAR(160) UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_quyet_dinh_tuyen_yeu_cau
  ON quyet_dinh_tuyen (yeu_cau_id, id DESC);

CREATE TABLE IF NOT EXISTS canh_bao_van_hanh (
  id BIGSERIAL PRIMARY KEY,
  su_vu_id BIGINT REFERENCES su_vu_lech_tuyen(id) ON DELETE CASCADE,
  yeu_cau_id BIGINT REFERENCES yeu_cau_tuyen_thay_the(id) ON DELETE CASCADE,
  muc_do VARCHAR(20) NOT NULL
    CHECK (muc_do IN ('THONG_TIN', 'CANH_BAO', 'KHAN_CAP', 'NGHIEM_TRONG')),
  kenh VARCHAR(20) NOT NULL DEFAULT 'UI'
    CHECK (kenh IN ('UI', 'WS', 'PUSH', 'SMS', 'CALL')),
  nguoi_nhan_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  trang_thai VARCHAR(20) NOT NULL DEFAULT 'DA_GUI'
    CHECK (trang_thai IN ('CHO_GUI', 'DA_GUI', 'DA_NHAN', 'DA_XEM', 'DA_XAC_NHAN', 'HET_HAN')),
  lan_thu INT NOT NULL DEFAULT 1,
  gui_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_xem_luc TIMESTAMP,
  da_xac_nhan_luc TIMESTAMP,
  leo_thang_luc TIMESTAMP,
  khoa_chong_trung VARCHAR(220) NOT NULL UNIQUE,
  loi TEXT
);

CREATE INDEX IF NOT EXISTS idx_canh_bao_van_hanh_su_vu
  ON canh_bao_van_hanh (su_vu_id, id DESC);

CREATE TABLE IF NOT EXISTS nhat_ky_kiem_toan (
  id BIGSERIAL PRIMARY KEY,
  actor_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  actor_vai_tro VARCHAR(20),
  hanh_dong VARCHAR(80) NOT NULL,
  entity_type VARCHAR(50) NOT NULL,
  entity_id BIGINT,
  du_lieu_truoc JSONB,
  du_lieu_sau JSONB,
  ly_do TEXT,
  ip VARCHAR(80),
  thoi_diem TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_nhat_ky_kiem_toan_entity
  ON nhat_ky_kiem_toan (entity_type, entity_id, thoi_diem DESC);

CREATE TABLE IF NOT EXISTS cau_hinh_giam_sat (
  id BIGSERIAL PRIMARY KEY,
  tuyen_id INT UNIQUE REFERENCES tuyen(id) ON DELETE CASCADE,
  loai_hinh VARCHAR(40) NOT NULL DEFAULT 'DO_THI',
  corridor_mem_m DOUBLE PRECISION NOT NULL DEFAULT 60,
  thoi_gian_mem_s DOUBLE PRECISION NOT NULL DEFAULT 15,
  corridor_khan_cap_m DOUBLE PRECISION NOT NULL DEFAULT 120,
  thoi_gian_khan_cap_s DOUBLE PRECISION NOT NULL DEFAULT 10,
  nguong_phuc_hoi_m DOUBLE PRECISION NOT NULL DEFAULT 30,
  thoi_gian_phuc_hoi_s DOUBLE PRECISION NOT NULL DEFAULT 10,
  do_chinh_xac_toi_da_m DOUBLE PRECISION NOT NULL DEFAULT 50,
  toc_do_toi_da_km_h DOUBLE PRECISION NOT NULL DEFAULT 140,
  heartbeat_mat_s DOUBLE PRECISION NOT NULL DEFAULT 30,
  heartbeat_khan_cap_s DOUBLE PRECISION NOT NULL DEFAULT 90,
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  CHECK (corridor_mem_m > 0 AND corridor_khan_cap_m > corridor_mem_m),
  CHECK (thoi_gian_mem_s >= 0 AND thoi_gian_khan_cap_s >= 0)
);

CREATE TABLE IF NOT EXISTS lien_he_truc (
  id BIGSERIAL PRIMARY KEY,
  nguoi_dung_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ho_ten VARCHAR(120) NOT NULL,
  so_dien_thoai VARCHAR(30) NOT NULL,
  vai_tro_truc VARCHAR(60) NOT NULL DEFAULT 'TRUC_VAN_HANH',
  kenh_uu_tien VARCHAR(20) NOT NULL DEFAULT 'SMS'
    CHECK (kenh_uu_tien IN ('SMS', 'CALL', 'PUSH', 'UI')),
  dang_hoat_dong BOOLEAN NOT NULL DEFAULT TRUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS heartbeat_thiet_bi (
  chuyen_di_id INT PRIMARY KEY REFERENCES chuyen_di(id) ON DELETE CASCADE,
  lan_cuoi_thay TIMESTAMP NOT NULL DEFAULT NOW(),
  client_seq BIGINT,
  app_state VARCHAR(24),
  location_permission VARCHAR(40),
  location_service BOOLEAN,
  is_mocked BOOLEAN,
  pin DOUBLE PRECISION,
  du_lieu JSONB NOT NULL DEFAULT '{}'::jsonb
);

REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated;

ALTER FUNCTION public.kiem_tra_diem_danh_thuoc_chuyen()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_thay_doi_chuyen_da_chot()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_sua_tuyen_khi_chuyen_da_chot()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_sua_diem_dung_khi_chuyen_da_chot()
  SET search_path = public, pg_temp;

DO $$
DECLARE
  table_record RECORD;
BEGIN
  FOR table_record IN
    SELECT schemaname, tablename
    FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format(
      'ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',
      table_record.schemaname,
      table_record.tablename
    );
  END LOOP;
END
$$;


-- Snapshot addition from 038_driver_ocr_workflow.sql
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

CREATE TABLE IF NOT EXISTS buscare_demo_config (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  che_do_demo BOOLEAN NOT NULL DEFAULT FALSE,
  cap_nhat_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO buscare_demo_config (id, che_do_demo)
VALUES (1, FALSE)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS buscare_demo_config_audit (
  id BIGSERIAL PRIMARY KEY,
  che_do_demo_cu BOOLEAN NOT NULL,
  che_do_demo_moi BOOLEAN NOT NULL,
  nguoi_thuc_hien_id INT NOT NULL REFERENCES nguoi_dung(id),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_buscare_demo_config_audit_tao_luc
  ON buscare_demo_config_audit (tao_luc DESC, id DESC);

ALTER TABLE buscare_demo_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE buscare_demo_config_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE buscare_demo_config FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON TABLE buscare_demo_config_audit FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE buscare_demo_config_audit_id_seq
  FROM anon, authenticated;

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

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_ocr_extraction (
  id BIGSERIAL PRIMARY KEY,
  ocr_job_id UUID NOT NULL
    REFERENCES tai_xe_ho_so_ocr_job(id) ON DELETE CASCADE,
  tai_xe_id INT NOT NULL
    REFERENCES tai_xe(id) ON DELETE CASCADE,
  tai_lieu_id BIGINT NOT NULL
    REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE CASCADE,
  phien_ban_tai_lieu_id BIGINT NOT NULL
    REFERENCES tai_xe_ho_so_tai_lieu_phien_ban(id) ON DELETE CASCADE,
  ten_truong VARCHAR(64) NOT NULL,
  gia_tri_tho VARCHAR(2048),
  gia_tri_chuan_hoa TEXT,
  source_type VARCHAR(20) NOT NULL CHECK (
    source_type IN ('OCR', 'MANUAL', 'SYSTEM')
  ),
  is_manual_override BOOLEAN NOT NULL DEFAULT FALSE,
  confidence_score NUMERIC(5, 4) CHECK (
    confidence_score IS NULL
    OR confidence_score BETWEEN 0 AND 1
  ),
  quality_status VARCHAR(24) NOT NULL CHECK (
    quality_status IN (
      'PASSED',
      'BLURRY',
      'OUT_OF_FOCUS',
      'GLARE',
      'CROP_MISSING',
      'LOW_CONFIDENCE',
      'OCR_FAILED',
      'MANUAL_REQUIRED'
    )
  ),
  fallback_required BOOLEAN NOT NULL DEFAULT FALSE,
  fallback_reason VARCHAR(500),
  extracted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  reviewed_by_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  reviewed_at TIMESTAMPTZ,
  request_id VARCHAR(64),
  provider_model VARCHAR(100),
  CHECK (
    (source_type = 'OCR'
      AND is_manual_override = FALSE
      AND (
        quality_status IN ('LOW_CONFIDENCE', 'OCR_FAILED', 'MANUAL_REQUIRED')
        OR confidence_score IS NOT NULL
      ))
    OR
    (source_type = 'MANUAL'
      AND is_manual_override = TRUE
      AND fallback_reason IS NOT NULL
      AND length(btrim(fallback_reason)) >= 3)
    OR
    (source_type = 'SYSTEM'
      AND is_manual_override = FALSE)
  )
);

CREATE INDEX IF NOT EXISTS idx_ocr_extraction_job_field
  ON tai_xe_ho_so_ocr_extraction (ocr_job_id, ten_truong);
CREATE INDEX IF NOT EXISTS idx_ocr_extraction_driver_time
  ON tai_xe_ho_so_ocr_extraction (tai_xe_id, extracted_at DESC);
CREATE INDEX IF NOT EXISTS idx_ocr_extraction_document_version
  ON tai_xe_ho_so_ocr_extraction (phien_ban_tai_lieu_id);
CREATE INDEX IF NOT EXISTS idx_ocr_extraction_manual
  ON tai_xe_ho_so_ocr_extraction (tai_xe_id, is_manual_override)
  WHERE is_manual_override = TRUE;

ALTER TABLE tai_xe_ho_so_truong_nguon
  ADD COLUMN IF NOT EXISTS source_type VARCHAR(20),
  ADD COLUMN IF NOT EXISTS is_manual_override BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS confidence_score NUMERIC(5, 4),
  ADD COLUMN IF NOT EXISTS ocr_extraction_id BIGINT
    REFERENCES tai_xe_ho_so_ocr_extraction(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS fallback_reason VARCHAR(500);

CREATE INDEX IF NOT EXISTS idx_truong_nguon_manual
  ON tai_xe_ho_so_truong_nguon (tai_xe_id, is_manual_override)
  WHERE is_manual_override = TRUE;

CREATE INDEX IF NOT EXISTS idx_tai_lieu_han_su_dung
  ON tai_xe_ho_so_tai_lieu (han_su_dung)
  WHERE han_su_dung IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_tai_lieu_active_expiry
  ON tai_xe_ho_so_tai_lieu (tai_xe_id, han_su_dung)
  WHERE da_xoa_luc IS NULL
    AND trang_thai IN ('CHO_XAC_MINH', 'DAT');
CREATE INDEX IF NOT EXISTS idx_tai_xe_gplx_expiry
  ON tai_xe (han_gplx)
  WHERE han_gplx IS NOT NULL;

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


-- Snapshot addition from 039_document_expiry_and_shift_checks.sql
ALTER TABLE tai_xe_ho_so_tai_lieu
  ADD COLUMN IF NOT EXISTS chuyen_di_id INT
    REFERENCES chuyen_di(id) ON DELETE RESTRICT;

ALTER TABLE tai_xe_ho_so_tai_lieu
  DROP CONSTRAINT IF EXISTS tai_xe_ho_so_tai_lieu_shift_scope_check,
  ADD CONSTRAINT tai_xe_ho_so_tai_lieu_shift_scope_check CHECK (
    (loai_tai_lieu = 'BIEN_BAN_NONG_DO_CON' AND chuyen_di_id IS NOT NULL)
    OR
    (loai_tai_lieu <> 'BIEN_BAN_NONG_DO_CON' AND chuyen_di_id IS NULL)
  );

DROP INDEX IF EXISTS uq_tai_xe_tai_lieu_loai;
CREATE UNIQUE INDEX IF NOT EXISTS uq_tai_xe_tai_lieu_loai_ca
  ON tai_xe_ho_so_tai_lieu (
    tai_xe_id,
    loai_tai_lieu,
    COALESCE(chuyen_di_id, 0)
  );

CREATE INDEX IF NOT EXISTS idx_tai_xe_tai_lieu_chuyen
  ON tai_xe_ho_so_tai_lieu (chuyen_di_id, loai_tai_lieu)
  WHERE chuyen_di_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_canh_bao (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  tai_lieu_id BIGINT NOT NULL
    REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE CASCADE,
  phien_ban_tai_lieu_id BIGINT NOT NULL
    REFERENCES tai_xe_ho_so_tai_lieu_phien_ban(id) ON DELETE CASCADE,
  han_su_dung DATE NOT NULL,
  moc_canh_bao SMALLINT NOT NULL CHECK (moc_canh_bao IN (60, 30, 7, 0)),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (phien_ban_tai_lieu_id, han_su_dung, moc_canh_bao)
);

CREATE INDEX IF NOT EXISTS idx_tai_xe_ho_so_canh_bao_recent
  ON tai_xe_ho_so_canh_bao (tai_xe_id, tao_luc DESC);

ALTER TABLE tai_xe_ho_so_canh_bao ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_ho_so_canh_bao
  FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_ho_so_canh_bao_id_seq
  FROM anon, authenticated;

ALTER TABLE thong_bao_cai_dat
  DROP CONSTRAINT IF EXISTS thong_bao_cai_dat_loai_su_kien_check;
ALTER TABLE thong_bao_cai_dat
  ADD CONSTRAINT thong_bao_cai_dat_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'BUS_NEAR_STOP', 'STUDENT_BOARDED',
      'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED', 'ASSIGNMENT_CREATED',
      'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED', 'LEAVE_REQUEST_CREATED',
      'LEAVE_APPROVED', 'LEAVE_REJECTED', 'ABSENCE_REPORT_CREATED',
      'ABSENCE_APPROVED', 'ABSENCE_REJECTED', 'INCIDENT_REPORT_CREATED',
      'TRIP_DELAYED', 'GPS_STALE', 'DRIVER_DOCUMENT_EXPIRING'
    )
  );
