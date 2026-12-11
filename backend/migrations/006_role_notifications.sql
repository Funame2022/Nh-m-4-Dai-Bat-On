SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE thong_bao
  ALTER COLUMN hoc_sinh_id DROP NOT NULL,
  ALTER COLUMN chuyen_di_id DROP NOT NULL,
  ADD COLUMN loai_doi_tuong VARCHAR(30) NOT NULL DEFAULT 'CHUYEN',
  ADD COLUMN doi_tuong_id BIGINT,
  ADD COLUMN muc_do VARCHAR(12) NOT NULL DEFAULT 'THUONG';

UPDATE thong_bao
SET doi_tuong_id = chuyen_di_id
WHERE loai_doi_tuong = 'CHUYEN' AND doi_tuong_id IS NULL;

ALTER TABLE thong_bao
  ADD CONSTRAINT thong_bao_loai_doi_tuong_check
    CHECK (loai_doi_tuong IN ('CHUYEN', 'HOC_SINH', 'PHAN_CONG', 'HO_SO'));

ALTER TABLE thong_bao
  ADD CONSTRAINT thong_bao_muc_do_check
    CHECK (muc_do IN ('THUONG', 'QUAN_TRONG', 'KHAN'));

ALTER TABLE thong_bao
  DROP CONSTRAINT thong_bao_loai_su_kien_check,
  ADD CONSTRAINT thong_bao_loai_su_kien_check
    CHECK (loai_su_kien IN (
      'TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ROUTE_ASSIGNED', 'ATTENDANCE_RECORDED', 'TRIP_ALERT', 'PROFILE_EXPIRING'
    ));

ALTER TABLE thong_bao_cai_dat
  DROP CONSTRAINT thong_bao_cai_dat_loai_su_kien_check,
  ADD CONSTRAINT thong_bao_cai_dat_loai_su_kien_check
    CHECK (loai_su_kien IN (
      'TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ROUTE_ASSIGNED', 'ATTENDANCE_RECORDED', 'TRIP_ALERT', 'PROFILE_EXPIRING'
    ));

CREATE TABLE thong_bao_thiet_bi (
  id BIGSERIAL PRIMARY KEY,
  nguoi_dung_id INT NOT NULL REFERENCES nguoi_dung(id) ON DELETE CASCADE,
  fcm_token TEXT NOT NULL UNIQUE,
  nen_tang VARCHAR(16) NOT NULL CHECK (nen_tang IN ('ANDROID', 'IOS')),
  cap_nhat_luc TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_thong_bao_thiet_bi_nguoi_dung
  ON thong_bao_thiet_bi (nguoi_dung_id);

CREATE TABLE thong_bao_outbox (
  id BIGSERIAL PRIMARY KEY,
  thong_bao_id BIGINT NOT NULL UNIQUE REFERENCES thong_bao(id) ON DELETE CASCADE,
  trang_thai VARCHAR(16) NOT NULL DEFAULT 'CHO_GUI'
    CHECK (trang_thai IN ('CHO_GUI', 'DANG_GUI', 'DA_GUI', 'THAT_BAI')),
  so_lan_thu SMALLINT NOT NULL DEFAULT 0 CHECK (so_lan_thu >= 0),
  thu_lai_sau TIMESTAMP NOT NULL DEFAULT NOW(),
  khoa_den TIMESTAMP,
  loi_cuoi TEXT,
  tao_luc TIMESTAMP NOT NULL DEFAULT NOW(),
  gui_luc TIMESTAMP
);

CREATE INDEX idx_thong_bao_outbox_cho_gui
  ON thong_bao_outbox (thu_lai_sau, id)
  WHERE trang_thai <> 'DA_GUI';
