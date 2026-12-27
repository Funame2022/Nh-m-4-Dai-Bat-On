CREATE OR REPLACE FUNCTION chan_thay_doi_chuyen_da_chot()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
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
