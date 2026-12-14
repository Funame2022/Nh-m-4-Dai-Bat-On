DO $$
DECLARE
  duplicate_user_ids TEXT;
BEGIN
  SELECT string_agg(user_ids, '; ')
  INTO duplicate_user_ids
  FROM (
    SELECT string_agg(id::text, ', ' ORDER BY id) AS user_ids
    FROM nguoi_dung
    GROUP BY lower(btrim(email))
    HAVING count(*) > 1
  ) AS duplicate_emails;

  IF duplicate_user_ids IS NOT NULL THEN
    RAISE EXCEPTION
      'Cannot enforce case-insensitive email uniqueness: normalized duplicate emails exist for user IDs %',
      duplicate_user_ids;
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS nguoi_dung_email_ci_key
  ON nguoi_dung (lower(btrim(email)));
