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
      'TRIP_DELAYED', 'GPS_STALE'
    )
  );

ALTER TABLE thong_bao_nhan_vien
  DROP CONSTRAINT IF EXISTS thong_bao_nhan_vien_loai_su_kien_check;
ALTER TABLE thong_bao_nhan_vien
  ADD CONSTRAINT thong_bao_nhan_vien_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED',
      'INCIDENT_REPORT_CREATED'
    )
  );
