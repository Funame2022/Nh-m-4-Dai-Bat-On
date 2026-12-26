SET LOCAL lock_timeout = '3s';

ALTER TABLE chuyen_di
  ADD COLUMN IF NOT EXISTS chot_luc TIMESTAMP,
  ADD COLUMN IF NOT EXISTS chot_boi INT REFERENCES nguoi_dung(id),
  ADD COLUMN IF NOT EXISTS cau_hinh_chot JSONB;

CREATE OR REPLACE FUNCTION chan_thay_doi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.chot_luc IS NOT NULL THEN
      RAISE EXCEPTION 'Khong the xoa chuyen da duoc quan ly chot'
        USING ERRCODE = '23514';
    END IF;
    RETURN OLD;
  END IF;

  IF OLD.chot_luc IS NOT NULL THEN
    IF (to_jsonb(NEW) - ARRAY['trang_thai', 'bat_dau_luc', 'ket_thuc_luc'])
       IS DISTINCT FROM
       (to_jsonb(OLD) - ARRAY['trang_thai', 'bat_dau_luc', 'ket_thuc_luc']) THEN
      RAISE EXCEPTION 'Khong the sua cau hinh chuyen da duoc quan ly chot'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.trang_thai IS DISTINCT FROM OLD.trang_thai
       AND NOT (
         (OLD.trang_thai = 'CHUA_CHAY' AND NEW.trang_thai = 'DANG_CHAY')
         OR (OLD.trang_thai = 'DANG_CHAY' AND NEW.trang_thai = 'HOAN_THANH')
       ) THEN
      RAISE EXCEPTION 'Trang thai chuyen da chot khong the quay lui'
        USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
  END IF;

  IF NEW.chot_luc IS NOT NULL THEN
    IF OLD.trang_thai <> 'CHUA_CHAY'
       OR NEW.trang_thai <> 'CHUA_CHAY'
       OR NEW.chot_boi IS NULL
       OR NEW.cau_hinh_chot IS NULL
       OR (to_jsonb(NEW) - ARRAY['chot_luc', 'chot_boi', 'cau_hinh_chot'])
          IS DISTINCT FROM
          (to_jsonb(OLD) - ARRAY['chot_luc', 'chot_boi', 'cau_hinh_chot']) THEN
      RAISE EXCEPTION 'Chi duoc chot cau hinh cho chuyen chua chay va co snapshot'
        USING ERRCODE = '23514';
    END IF;
  ELSIF NEW.trang_thai = 'DANG_CHAY' THEN
    RAISE EXCEPTION 'Quan ly phai chot cau hinh truoc khi bat dau chuyen'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_thay_doi_chuyen_da_chot ON chuyen_di;
CREATE TRIGGER trg_chan_thay_doi_chuyen_da_chot
BEFORE UPDATE OR DELETE ON chuyen_di
FOR EACH ROW EXECUTE FUNCTION chan_thay_doi_chuyen_da_chot();

CREATE OR REPLACE FUNCTION chan_sua_tuyen_khi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  so_tuyen_id INT;
BEGIN
  so_tuyen_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END;

  PERFORM 1 FROM tuyen WHERE id = so_tuyen_id FOR UPDATE;

  IF EXISTS (
    SELECT 1 FROM chuyen_di
    WHERE tuyen_id = so_tuyen_id
      AND chot_luc IS NOT NULL
      AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
  ) THEN
    RAISE EXCEPTION 'Khong the sua tuyen khi con chuyen da chot chua hoan tat'
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_sua_tuyen_khi_chuyen_da_chot ON tuyen;
CREATE TRIGGER trg_chan_sua_tuyen_khi_chuyen_da_chot
BEFORE UPDATE OR DELETE ON tuyen
FOR EACH ROW EXECUTE FUNCTION chan_sua_tuyen_khi_chuyen_da_chot();

CREATE OR REPLACE FUNCTION chan_sua_diem_dung_khi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  tuyen_cu INT;
  tuyen_moi INT;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    tuyen_cu := OLD.tuyen_id;
  END IF;
  IF TG_OP <> 'DELETE' THEN
    tuyen_moi := NEW.tuyen_id;
  END IF;

  PERFORM 1
  FROM tuyen
  WHERE id = ANY(ARRAY[tuyen_cu, tuyen_moi])
  ORDER BY id
  FOR UPDATE;

  IF EXISTS (
    SELECT 1 FROM chuyen_di
    WHERE tuyen_id = ANY(ARRAY[tuyen_cu, tuyen_moi])
      AND chot_luc IS NOT NULL
      AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
  ) THEN
    RAISE EXCEPTION 'Khong the sua diem dung khi con chuyen da chot chua hoan tat'
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_chan_sua_diem_dung_khi_chuyen_da_chot ON diem_dung;
CREATE TRIGGER trg_chan_sua_diem_dung_khi_chuyen_da_chot
BEFORE INSERT OR UPDATE OR DELETE ON diem_dung
FOR EACH ROW EXECUTE FUNCTION chan_sua_diem_dung_khi_chuyen_da_chot();

CREATE OR REPLACE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  tuyen_cu INT;
  tuyen_moi INT;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    tuyen_cu := OLD.tuyen_id;
  END IF;
  IF TG_OP <> 'DELETE' THEN
    tuyen_moi := NEW.tuyen_id;
  END IF;

  PERFORM 1
  FROM tuyen
  WHERE id = ANY(ARRAY[tuyen_cu, tuyen_moi])
  ORDER BY id
  FOR UPDATE;

  IF EXISTS (
    SELECT 1 FROM chuyen_di
    WHERE tuyen_id = ANY(ARRAY[tuyen_cu, tuyen_moi])
      AND chot_luc IS NOT NULL
      AND trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
  ) THEN
    RAISE EXCEPTION 'Khong the thay doi phan cong khi con chuyen da chot chua hoan tat'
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
