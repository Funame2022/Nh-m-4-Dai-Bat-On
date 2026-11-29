SET LOCAL lock_timeout = '3s';

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM dang_ky_tuyen cu
    JOIN dang_ky_tuyen moi
      ON cu.hoc_sinh_id = moi.hoc_sinh_id
     AND cu.ctid <> moi.ctid
     AND CASE cu.chieu
           WHEN 'DON' THEN 'DON_SANG'
           WHEN 'TRA' THEN 'TRA_CHIEU'
           ELSE cu.chieu
         END = moi.chieu
    WHERE cu.chieu IN ('DON', 'TRA')
      AND moi.chieu IN ('DON_SANG', 'TRA_CHIEU')
  ) THEN
    RAISE EXCEPTION
      'Trung phan cong khi chuan hoa dang_ky_tuyen; can gop cac ban ghi cung hoc sinh va chieu truoc';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM chuyen_di cu
    JOIN chuyen_di moi
      ON cu.tuyen_id = moi.tuyen_id
     AND cu.ngay = moi.ngay
     AND cu.ctid <> moi.ctid
     AND CASE cu.chieu
           WHEN 'DON' THEN 'DON_SANG'
           WHEN 'TRA' THEN 'TRA_CHIEU'
           ELSE cu.chieu
         END = moi.chieu
    WHERE cu.chieu IN ('DON', 'TRA')
      AND moi.chieu IN ('DON_SANG', 'TRA_CHIEU')
  ) THEN
    RAISE EXCEPTION
      'Trung chuyen di khi chuan hoa chuyen_di; can gop cac chuyen cung tuyen, ngay va chieu truoc';
  END IF;
END
$$;

ALTER TABLE dang_ky_tuyen
  DROP CONSTRAINT IF EXISTS dang_ky_tuyen_chieu_check;

ALTER TABLE chuyen_di
  DROP CONSTRAINT IF EXISTS chuyen_di_chieu_check;

UPDATE dang_ky_tuyen
SET chieu = CASE chieu
  WHEN 'DON' THEN 'DON_SANG'
  WHEN 'TRA' THEN 'TRA_CHIEU'
END
WHERE chieu IN ('DON', 'TRA');

UPDATE chuyen_di
SET chieu = CASE chieu
  WHEN 'DON' THEN 'DON_SANG'
  WHEN 'TRA' THEN 'TRA_CHIEU'
END
WHERE chieu IN ('DON', 'TRA');

ALTER TABLE dang_ky_tuyen
  ADD CONSTRAINT dang_ky_tuyen_chieu_check
  CHECK (chieu IN ('DON_SANG', 'TRA_CHIEU')) NOT VALID;

ALTER TABLE dang_ky_tuyen
  VALIDATE CONSTRAINT dang_ky_tuyen_chieu_check;

ALTER TABLE chuyen_di
  ADD CONSTRAINT chuyen_di_chieu_check
  CHECK (chieu IN ('DON_SANG', 'TRA_CHIEU')) NOT VALID;

ALTER TABLE chuyen_di
  VALIDATE CONSTRAINT chuyen_di_chieu_check;
