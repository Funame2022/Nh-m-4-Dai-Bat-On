DO $$
BEGIN
  IF to_regnamespace('storage') IS NOT NULL THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES (
      'staff-credentials',
      'staff-credentials',
      FALSE,
      10485760,
      ARRAY['image/jpeg', 'image/png', 'image/heic', 'application/pdf']
    )
    ON CONFLICT (id) DO UPDATE
    SET public = FALSE,
        file_size_limit = 10485760,
        allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/heic', 'application/pdf'];
  END IF;
END
$$;
