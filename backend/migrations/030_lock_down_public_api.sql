REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated;

DO $$
DECLARE
  table_record RECORD;
BEGIN
  FOR table_record IN
    SELECT schemaname, tablename
    FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format(
      'ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',
      table_record.schemaname,
      table_record.tablename
    );
  END LOOP;
END
$$;

ALTER FUNCTION public.kiem_tra_diem_danh_thuoc_chuyen()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_thay_doi_chuyen_da_chot()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_sua_tuyen_khi_chuyen_da_chot()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.chan_sua_diem_dung_khi_chuyen_da_chot()
  SET search_path = public, pg_temp;
