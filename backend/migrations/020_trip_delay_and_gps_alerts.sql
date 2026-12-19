SET LOCAL lock_timeout = '3s';

ALTER TABLE thong_bao_cai_dat
  DROP CONSTRAINT IF EXISTS thong_bao_cai_dat_loai_su_kien_check;
ALTER TABLE thong_bao_cai_dat
  ADD CONSTRAINT thong_bao_cai_dat_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED',
      'LEAVE_REQUEST_CREATED', 'LEAVE_APPROVED', 'LEAVE_REJECTED',
      'ABSENCE_REPORT_CREATED', 'ABSENCE_APPROVED', 'ABSENCE_REJECTED',
      'TRIP_DELAYED', 'GPS_STALE'
    )
  );

ALTER TABLE thong_bao
  DROP CONSTRAINT IF EXISTS thong_bao_loai_su_kien_check;
ALTER TABLE thong_bao
  ADD CONSTRAINT thong_bao_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ABSENCE_APPROVED', 'ABSENCE_REJECTED', 'TRIP_DELAYED'
    )
  );
