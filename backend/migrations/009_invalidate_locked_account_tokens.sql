ALTER TABLE nguoi_dung
  ADD COLUMN IF NOT EXISTS auth_version INT NOT NULL DEFAULT 0;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'nguoi_dung_auth_version_check'
  ) THEN
    ALTER TABLE nguoi_dung
      ADD CONSTRAINT nguoi_dung_auth_version_check CHECK (auth_version >= 0);
  END IF;
END
$$;
