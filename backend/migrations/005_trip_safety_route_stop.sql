SET LOCAL lock_timeout = '3s';

-- 1) Tài khoản: dùng cờ vô hiệu hóa thay cho xóa cứng để giữ dữ liệu lịch sử.
ALTER TABLE nguoi_dung
  ADD COLUMN IF NOT EXISTS dang_hoat_dong BOOLEAN NOT NULL DEFAULT TRUE;

-- 2) Báo nghỉ: chỉ bản ghi được quản lý chấp nhận rõ ràng mới miễn điểm danh.
ALTER TABLE bao_nghi
  ADD COLUMN IF NOT EXISTS da_chap_nhan BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE bao_nghi
  ADD COLUMN IF NOT EXISTS duyet_boi INT REFERENCES nguoi_dung(id);

ALTER TABLE bao_nghi
  ADD COLUMN IF NOT EXISTS duyet_luc TIMESTAMP;

-- 3) Điểm danh: lưu người thao tác để truy vết.
ALTER TABLE diem_danh
  ADD COLUMN IF NOT EXISTS nguoi_dung_id INT REFERENCES nguoi_dung(id);

-- 4) Kiểm tra trước dữ liệu mồ côi/không khớp tuyến. Migration không tự xóa
--    hay sửa dữ liệu; nếu có bản ghi sai, dừng lại với thông báo để người vận
--    hành xử lý thủ công.
DO $$
DECLARE
  so_ban_ghi INT;
BEGIN
  SELECT count(*) INTO so_ban_ghi
  FROM dang_ky_tuyen dk
  LEFT JOIN diem_dung dd
    ON dd.id = dk.diem_dung_id
   AND dd.tuyen_id = dk.tuyen_id
  WHERE dd.id IS NULL;

  IF so_ban_ghi > 0 THEN
    RAISE EXCEPTION
      'Phat hien % ban ghi dang_ky_tuyen co diem_dung_id khong thuoc tuyen_id. Hay sua hoac xoa cac ban ghi nay truoc khi chay migration; migration khong tu xoa du lieu.',
      so_ban_ghi;
  END IF;
END
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'diem_dung_id_tuyen_id_key'
      AND conrelid = 'diem_dung'::regclass
  ) THEN
    ALTER TABLE diem_dung
      ADD CONSTRAINT diem_dung_id_tuyen_id_key UNIQUE (id, tuyen_id);
  END IF;
END
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'dang_ky_tuyen_diem_dung_tuyen_fkey'
      AND conrelid = 'dang_ky_tuyen'::regclass
  ) THEN
    ALTER TABLE dang_ky_tuyen
      ADD CONSTRAINT dang_ky_tuyen_diem_dung_tuyen_fkey
      FOREIGN KEY (diem_dung_id, tuyen_id)
      REFERENCES diem_dung (id, tuyen_id)
      NOT VALID;
  END IF;
END
$$;

ALTER TABLE dang_ky_tuyen
  VALIDATE CONSTRAINT dang_ky_tuyen_diem_dung_tuyen_fkey;

-- Ràng buộc đơn cũ đã được ràng buộc composite thay thế.
ALTER TABLE dang_ky_tuyen
  DROP CONSTRAINT IF EXISTS dang_ky_tuyen_diem_dung_id_fkey;

-- 5) Chốt ở tầng dữ liệu: điểm danh chỉ nhận học sinh thuộc chuyến và
--    điểm dừng thuộc tuyến của chuyến đó.
CREATE OR REPLACE FUNCTION kiem_tra_diem_danh_thuoc_chuyen()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM chuyen_di cd
    JOIN dang_ky_tuyen dk
      ON dk.tuyen_id = cd.tuyen_id
     AND dk.chieu = cd.chieu
    WHERE cd.id = NEW.chuyen_di_id
      AND dk.hoc_sinh_id = NEW.hoc_sinh_id
  ) THEN
    RAISE EXCEPTION
      'Hoc sinh % khong thuoc danh sach dang ky cua chuyen %',
      NEW.hoc_sinh_id, NEW.chuyen_di_id
      USING ERRCODE = '23514';
  END IF;

  IF NEW.diem_dung_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM chuyen_di cd
    JOIN diem_dung dd ON dd.tuyen_id = cd.tuyen_id
    WHERE cd.id = NEW.chuyen_di_id
      AND dd.id = NEW.diem_dung_id
  ) THEN
    RAISE EXCEPTION
      'Diem dung % khong thuoc tuyen cua chuyen %',
      NEW.diem_dung_id, NEW.chuyen_di_id
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_kiem_tra_diem_danh_thuoc_chuyen ON diem_danh;
CREATE TRIGGER trg_kiem_tra_diem_danh_thuoc_chuyen
BEFORE INSERT OR UPDATE ON diem_danh
FOR EACH ROW EXECUTE FUNCTION kiem_tra_diem_danh_thuoc_chuyen();
