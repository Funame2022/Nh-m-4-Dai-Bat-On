SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE diem_dung
  ADD COLUMN IF NOT EXISTS gio_du_kien_don_sang VARCHAR(5),
  ADD COLUMN IF NOT EXISTS gio_du_kien_tra_chieu VARCHAR(5);

-- Dữ liệu cũ chỉ có một giờ nên dùng làm mặc định cho cả hai chiều.
UPDATE diem_dung
SET gio_du_kien_don_sang = COALESCE(
      gio_du_kien_don_sang,
      CASE WHEN gio_du_kien::text ~ '^([01][0-9]|2[0-3]):[0-5][0-9]'
        THEN LEFT(gio_du_kien::text, 5) ELSE NULL END
    ),
    gio_du_kien_tra_chieu = COALESCE(
      gio_du_kien_tra_chieu,
      CASE WHEN gio_du_kien::text ~ '^([01][0-9]|2[0-3]):[0-5][0-9]'
        THEN LEFT(gio_du_kien::text, 5) ELSE NULL END
    )
WHERE gio_du_kien IS NOT NULL
  AND (
    gio_du_kien_don_sang IS NULL OR gio_du_kien_tra_chieu IS NULL
  );
