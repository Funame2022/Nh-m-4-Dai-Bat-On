CREATE INDEX IF NOT EXISTS idx_vi_tri_xe_chuyen_thoi_diem_do
  ON vi_tri_xe (chuyen_di_id, (COALESCE(thoi_diem_do, thoi_diem)), id);
