SET LOCAL lock_timeout = '3s';

-- Báo nghỉ không gắn với chuyến cụ thể nên chuyến đi là tùy chọn trong hộp thư phụ huynh.
ALTER TABLE thong_bao
  ALTER COLUMN chuyen_di_id DROP NOT NULL;

ALTER TABLE thong_bao
  DROP CONSTRAINT IF EXISTS thong_bao_loai_su_kien_check;
ALTER TABLE thong_bao
  ADD CONSTRAINT thong_bao_loai_su_kien_check CHECK (
    loai_su_kien IN (
      'TRIP_STARTED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'TRIP_COMPLETED',
      'ABSENCE_APPROVED', 'ABSENCE_REJECTED'
    )
  );
