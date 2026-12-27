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
  su_vu_id BIGINT REFERENCES su_vu_lech_tuyen(id) ON DELETE SET NULL,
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
