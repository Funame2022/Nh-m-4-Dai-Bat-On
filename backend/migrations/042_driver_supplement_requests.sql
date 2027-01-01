ALTER TABLE thong_bao_nhan_vien
  ALTER COLUMN tuyen_id DROP NOT NULL,
  DROP CONSTRAINT IF EXISTS thong_bao_nhan_vien_loai_su_kien_check,
  ADD CONSTRAINT thong_bao_nhan_vien_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'ASSIGNMENT_CREATED',
      'ASSIGNMENT_CHANGED',
      'PARENT_NOTE_CREATED',
      'INCIDENT_REPORT_CREATED',
      'DRIVER_SUPPLEMENT_REQUEST'
    )
  );
