SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

ALTER TABLE diem_dung
  ADD COLUMN IF NOT EXISTS goong_place_id VARCHAR(512);
ALTER TABLE diem_dung
  ADD COLUMN IF NOT EXISTS dia_chi TEXT;

ALTER TABLE diem_dung
  DROP CONSTRAINT IF EXISTS diem_dung_vi_tri_hop_le_check;
ALTER TABLE diem_dung
  ADD CONSTRAINT diem_dung_vi_tri_hop_le_check CHECK (
    (vi_do IS NULL AND kinh_do IS NULL)
    OR (vi_do IS NOT NULL AND kinh_do IS NOT NULL)
  );

ALTER TABLE diem_dung
  DROP CONSTRAINT IF EXISTS diem_dung_goong_place_id_khac_rong_check;
ALTER TABLE diem_dung
  ADD CONSTRAINT diem_dung_goong_place_id_khac_rong_check CHECK (
    goong_place_id IS NULL
    OR (goong_place_id <> '' AND goong_place_id NOT LIKE '% %')
  );
