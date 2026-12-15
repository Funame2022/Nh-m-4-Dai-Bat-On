ALTER TABLE diem_dung ALTER COLUMN vi_do DROP NOT NULL;
ALTER TABLE diem_dung ALTER COLUMN kinh_do DROP NOT NULL;
ALTER TABLE diem_dung
  ADD COLUMN IF NOT EXISTS google_place_id VARCHAR(512);

ALTER TABLE diem_dung
  DROP CONSTRAINT IF EXISTS diem_dung_vi_tri_hop_le_check;
ALTER TABLE diem_dung
  ADD CONSTRAINT diem_dung_vi_tri_hop_le_check CHECK (
    (google_place_id IS NOT NULL AND google_place_id <> '' AND vi_do IS NULL AND kinh_do IS NULL)
    OR
    (google_place_id IS NULL AND vi_do IS NOT NULL AND kinh_do IS NOT NULL)
  );

ALTER TABLE diem_dung
  DROP CONSTRAINT IF EXISTS diem_dung_google_place_id_khac_rong_check;
ALTER TABLE diem_dung
  ADD CONSTRAINT diem_dung_google_place_id_khac_rong_check CHECK (
    google_place_id IS NULL
    OR (google_place_id <> '' AND google_place_id NOT LIKE '% %')
  );
