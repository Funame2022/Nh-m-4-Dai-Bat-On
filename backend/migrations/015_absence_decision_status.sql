SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

-- Trạng thái quyết định đơn báo nghỉ: trước đây chỉ có boolean da_chap_nhan nên
-- đơn bị từ chối không thể phân biệt với đơn đang chờ và vẫn chấp nhận lại được.
ALTER TABLE bao_nghi
  ADD COLUMN IF NOT EXISTS trang_thai VARCHAR(20) NOT NULL DEFAULT 'PENDING';

-- Phân loại dữ liệu cũ: đã duyệt thì APPROVED; có duyệt bởi/lúc nhưng chưa duyệt
-- là đã từ chối; còn lại là đang chờ.
UPDATE bao_nghi
   SET trang_thai = CASE
     WHEN da_chap_nhan THEN 'APPROVED'
     WHEN duyet_luc IS NOT NULL OR duyet_boi IS NOT NULL THEN 'REJECTED'
     ELSE 'PENDING'
   END
 WHERE trang_thai = 'PENDING';

ALTER TABLE bao_nghi
  DROP CONSTRAINT IF EXISTS bao_nghi_trang_thai_check;

ALTER TABLE bao_nghi
  ADD CONSTRAINT bao_nghi_trang_thai_check
  CHECK (trang_thai IN ('PENDING', 'APPROVED', 'REJECTED')) NOT VALID;

ALTER TABLE bao_nghi
  VALIDATE CONSTRAINT bao_nghi_trang_thai_check;
