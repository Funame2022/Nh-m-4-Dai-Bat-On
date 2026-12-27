ALTER TABLE thong_bao_cai_dat
  DROP CONSTRAINT IF EXISTS thong_bao_cai_dat_loai_su_kien_check;
ALTER TABLE thong_bao_cai_dat
  ADD CONSTRAINT thong_bao_cai_dat_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'BUS_NEAR_STOP', 'STUDENT_BOARDED',
      'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED',
      'LEAVE_REQUEST_CREATED', 'LEAVE_APPROVED', 'LEAVE_REJECTED',
      'ABSENCE_REPORT_CREATED', 'ABSENCE_APPROVED', 'ABSENCE_REJECTED',
      'INCIDENT_REPORT_CREATED', 'TRIP_DELAYED', 'GPS_STALE'
    )
  );

ALTER TABLE thong_bao_nhan_vien
  DROP CONSTRAINT IF EXISTS thong_bao_nhan_vien_loai_su_kien_check;
ALTER TABLE thong_bao_nhan_vien
  ADD CONSTRAINT thong_bao_nhan_vien_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED'
    )
  );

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
