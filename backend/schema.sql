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

CREATE TABLE IF NOT EXISTS tai_xe (
  id SERIAL PRIMARY KEY,
  nguoi_dung_id INT UNIQUE NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  so_gplx VARCHAR(50) NOT NULL,
  han_gplx DATE
);

CREATE TABLE IF NOT EXISTS bao_mau (
  id SERIAL PRIMARY KEY,
  nguoi_dung_id INT UNIQUE NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS xe (
  id SERIAL PRIMARY KEY,
  bien_so VARCHAR(30) UNIQUE NOT NULL,
  suc_chua INT NOT NULL DEFAULT 29,
  han_dang_kiem DATE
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
  tuyen_id INT NOT NULL REFERENCES tuyen(id),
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
      'INCIDENT_REPORT_CREATED'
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
    IF OLD.chot_luc IS NOT NULL THEN
      RAISE EXCEPTION 'Khong the xoa chuyen da duoc quan ly chot'
        USING ERRCODE = '23514';
    END IF;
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
