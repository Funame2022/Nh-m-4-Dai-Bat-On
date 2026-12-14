SET LOCAL lock_timeout = '3s';

-- Không cho thay đổi đăng ký tuyến (thêm/sửa/xóa/di chuyển) khi tuyến còn
-- chuyến CHUA_CHAY hoặc DANG_CHAY. Trigger khóa dòng tuyen theo thứ tự id để
-- tuần tự hóa với việc tạo chuyến; không sửa/xóa dữ liệu hiện có.
CREATE OR REPLACE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  tuyen_cu INT;
  tuyen_moi INT;
  so_chuyen_chua_ket_thuc INT;
BEGIN
  IF TG_OP = 'DELETE' THEN
    tuyen_cu := OLD.tuyen_id;
  ELSIF TG_OP = 'UPDATE' THEN
    tuyen_cu := OLD.tuyen_id;
    tuyen_moi := NEW.tuyen_id;
  ELSE
    tuyen_moi := NEW.tuyen_id;
  END IF;

  -- Khóa cả tuyến cũ và tuyến mới (nếu có) theo thứ tự cố định.
  PERFORM 1
  FROM tuyen
  WHERE id = ANY(ARRAY[tuyen_cu, tuyen_moi])
  ORDER BY id
  FOR UPDATE;

  SELECT count(*) INTO so_chuyen_chua_ket_thuc
  FROM chuyen_di
  WHERE tuyen_id = ANY(ARRAY[tuyen_cu, tuyen_moi])
    AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY');

  IF so_chuyen_chua_ket_thuc > 0 THEN
    RAISE EXCEPTION
      'Khong the thay doi dang_ky_tuyen cho tuyen % khi con % chuyen CHUA_CHAY/DANG_CHAY. Hay ket thuc chuyen truoc khi thay doi danh sach hoc sinh.',
      COALESCE(tuyen_moi, tuyen_cu), so_chuyen_chua_ket_thuc
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc
  ON dang_ky_tuyen;
CREATE TRIGGER trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc
BEFORE INSERT OR UPDATE OR DELETE ON dang_ky_tuyen
FOR EACH ROW EXECUTE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc();
