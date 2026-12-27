ALTER TABLE thong_bao_cai_dat
  DROP CONSTRAINT IF EXISTS thong_bao_cai_dat_loai_su_kien_check;
ALTER TABLE thong_bao_cai_dat
  ADD CONSTRAINT thong_bao_cai_dat_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'BUS_NEAR_STOP', 'STUDENT_BOARDED',
      'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED', 'PARENT_NOTE_CREATED',
      'LEAVE_REQUEST_CREATED', 'LEAVE_APPROVED', 'LEAVE_REJECTED',
      'ABSENCE_REPORT_CREATED', 'ABSENCE_APPROVED', 'ABSENCE_REJECTED'
    )
  );

ALTER TABLE thong_bao
  DROP CONSTRAINT IF EXISTS thong_bao_loai_su_kien_check;
ALTER TABLE thong_bao
  ADD CONSTRAINT thong_bao_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'BUS_NEAR_STOP', 'STUDENT_BOARDED',
      'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ABSENCE_APPROVED', 'ABSENCE_REJECTED'
    )
  );
