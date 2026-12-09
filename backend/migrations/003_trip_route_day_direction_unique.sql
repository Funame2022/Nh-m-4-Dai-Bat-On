SET LOCAL lock_timeout = '3s';

LOCK TABLE chuyen_di IN SHARE ROW EXCLUSIVE MODE;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM chuyen_di
    GROUP BY tuyen_id, ngay, chieu
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION
      'Trung chuyen di theo tuyen, ngay va chieu; can gop du lieu truoc khi them rang buoc';
  END IF;
END
$$;

ALTER TABLE chuyen_di
  ADD CONSTRAINT chuyen_di_tuyen_id_ngay_chieu_key
  UNIQUE (tuyen_id, ngay, chieu);
