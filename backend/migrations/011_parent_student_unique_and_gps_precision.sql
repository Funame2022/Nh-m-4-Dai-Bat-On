DO $$
DECLARE
  duplicate_student_ids TEXT;
BEGIN
  SELECT string_agg(hoc_sinh_id::text || ' (' || parent_ids || ')', '; ')
  INTO duplicate_student_ids
  FROM (
    SELECT hoc_sinh_id,
      string_agg(phu_huynh_id::text, ', ' ORDER BY phu_huynh_id) AS parent_ids
    FROM phu_huynh_hoc_sinh
    GROUP BY hoc_sinh_id
    HAVING count(*) > 1
  ) AS duplicate_links;

  IF duplicate_student_ids IS NOT NULL THEN
    RAISE EXCEPTION
      'Cannot enforce one parent per student: duplicate student IDs %',
      duplicate_student_ids;
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS phu_huynh_hoc_sinh_hoc_sinh_id_key
  ON phu_huynh_hoc_sinh (hoc_sinh_id);

ALTER TABLE vi_tri_xe
  ADD COLUMN IF NOT EXISTS do_chinh_xac DOUBLE PRECISION;
ALTER TABLE vi_tri_xe
  ADD COLUMN IF NOT EXISTS thoi_diem_do TIMESTAMP;

CREATE INDEX IF NOT EXISTS idx_vi_tri_xe_chuyen_thoi_diem
  ON vi_tri_xe (chuyen_di_id, thoi_diem DESC);
