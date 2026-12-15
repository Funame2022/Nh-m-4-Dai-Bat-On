SET LOCAL lock_timeout = '3s';

-- Cài đặt sự kiện dùng chung cho mọi vai trò; giữ nguyên dữ liệu hiện có.
ALTER TABLE thong_bao_cai_dat
  DROP CONSTRAINT IF EXISTS thong_bao_cai_dat_loai_su_kien_check;
ALTER TABLE thong_bao_cai_dat
  ADD CONSTRAINT thong_bao_cai_dat_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED',
      'LEAVE_REQUEST_CREATED', 'LEAVE_APPROVED', 'LEAVE_REJECTED',
      'ABSENCE_REPORT_CREATED', 'ABSENCE_APPROVED', 'ABSENCE_REJECTED'
    )
  );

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
    CHECK (trang_thai IN ('PENDING', 'PROCESSING', 'DISPATCHED', 'SENT', 'FAILED')),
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
