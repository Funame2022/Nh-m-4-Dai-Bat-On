ALTER TABLE thong_bao_outbox
  DROP CONSTRAINT IF EXISTS thong_bao_outbox_trang_thai_check;
ALTER TABLE thong_bao_outbox
  ADD CONSTRAINT thong_bao_outbox_trang_thai_check CHECK (
    trang_thai IN ('PENDING', 'PROCESSING', 'DISPATCHED', 'SENT', 'PARTIAL', 'FAILED')
  );
