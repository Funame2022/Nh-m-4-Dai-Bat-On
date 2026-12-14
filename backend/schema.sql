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
  vi_do DOUBLE PRECISION NOT NULL,
  kinh_do DOUBLE PRECISION NOT NULL,
  gio_du_kien VARCHAR(10),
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

CREATE TABLE IF NOT EXISTS vi_tri_xe (
  id SERIAL PRIMARY KEY,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  vi_do DOUBLE PRECISION NOT NULL,
  kinh_do DOUBLE PRECISION NOT NULL,
  thoi_diem TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bao_nghi (
  id SERIAL PRIMARY KEY,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  ngay DATE NOT NULL,
  ly_do TEXT,
  tao_boi INT REFERENCES nguoi_dung(id),
  da_chap_nhan BOOLEAN NOT NULL DEFAULT FALSE,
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
    loai_su_kien IN ('TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED')
  ),
  bat BOOLEAN NOT NULL DEFAULT TRUE,
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  PRIMARY KEY (nguoi_dung_id, loai_su_kien)
);

CREATE TABLE IF NOT EXISTS thong_bao (
  id BIGSERIAL PRIMARY KEY,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  hoc_sinh_id INT NOT NULL REFERENCES hoc_sinh(id) ON DELETE CASCADE,
  chuyen_di_id INT NOT NULL REFERENCES chuyen_di(id) ON DELETE CASCADE,
  loai_su_kien VARCHAR(30) NOT NULL CHECK (
    loai_su_kien IN ('TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED')
  ),
  tieu_de VARCHAR(160) NOT NULL,
  noi_dung TEXT NOT NULL,
  khoa_chong_trung VARCHAR(180) NOT NULL UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_doc_luc TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_nguoi_nhan_id
  ON thong_bao (nguoi_nhan_id, id DESC);

CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien (
  id BIGSERIAL PRIMARY KEY,
  nguoi_nhan_id INT NOT NULL REFERENCES nguoi_dung(id),
  tuyen_id INT NOT NULL REFERENCES tuyen(id),
  loai_su_kien VARCHAR(30) NOT NULL
    CHECK (loai_su_kien IN ('ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED')),
  tieu_de VARCHAR(160) NOT NULL,
  noi_dung TEXT NOT NULL,
  khoa_chong_trung VARCHAR(200) NOT NULL UNIQUE,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  da_doc_luc TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_thong_bao_nhan_vien_nguoi_nhan
  ON thong_bao_nhan_vien (nguoi_nhan_id, id DESC);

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

-- Chốt ở tầng dữ liệu: không thay đổi đăng ký tuyến khi tuyến còn chuyến
-- CHUA_CHAY/DANG_CHAY. Khóa tuyen theo thứ tự id để tuần tự hóa với tạo chuyến.
CREATE OR REPLACE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  tuyen_cu INT;
  tuyen_moi INT;
  so_chuyen_chua_ket_thuc INT;
BEGIN
  IF TG_OP = 'DELETE' THEN
    tuyen_cu := OLD.tuyen_id;
  ELSIF TG_OP = 'UPDATE' THEN
    tuyen_cu := OLD.tuyen_id;
    tuyen_moi := NEW.tuyen_id;
  ELSE
    tuyen_moi := NEW.tuyen_id;
  END IF;

  PERFORM 1
  FROM tuyen
  WHERE id = ANY(ARRAY[tuyen_cu, tuyen_moi])
  ORDER BY id
  FOR UPDATE;

  SELECT count(*) INTO so_chuyen_chua_ket_thuc
  FROM chuyen_di
  WHERE tuyen_id = ANY(ARRAY[tuyen_cu, tuyen_moi])
    AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY');

  IF so_chuyen_chua_ket_thuc > 0 THEN
    RAISE EXCEPTION
      'Khong the thay doi dang_ky_tuyen cho tuyen % khi con % chuyen CHUA_CHAY/DANG_CHAY. Hay ket thuc chuyen truoc khi thay doi danh sach hoc sinh.',
      COALESCE(tuyen_moi, tuyen_cu), so_chuyen_chua_ket_thuc
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc
  ON dang_ky_tuyen;
CREATE TRIGGER trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc
BEFORE INSERT OR UPDATE OR DELETE ON dang_ky_tuyen
FOR EACH ROW EXECUTE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc();
