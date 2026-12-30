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
