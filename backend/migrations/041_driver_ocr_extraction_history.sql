CREATE TABLE IF NOT EXISTS tai_xe_ho_so_ocr_extraction (
  id BIGSERIAL PRIMARY KEY,
  ocr_job_id UUID NOT NULL
    REFERENCES tai_xe_ho_so_ocr_job(id) ON DELETE CASCADE,
  tai_xe_id INT NOT NULL
    REFERENCES tai_xe(id) ON DELETE CASCADE,
  tai_lieu_id BIGINT NOT NULL
    REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE CASCADE,
  phien_ban_tai_lieu_id BIGINT NOT NULL
    REFERENCES tai_xe_ho_so_tai_lieu_phien_ban(id) ON DELETE CASCADE,
  ten_truong VARCHAR(64) NOT NULL,
  gia_tri_tho VARCHAR(2048),
  gia_tri_chuan_hoa TEXT,
  source_type VARCHAR(20) NOT NULL CHECK (
    source_type IN ('OCR', 'MANUAL', 'SYSTEM')
  ),
  is_manual_override BOOLEAN NOT NULL DEFAULT FALSE,
  confidence_score NUMERIC(5, 4) CHECK (
    confidence_score IS NULL
    OR confidence_score BETWEEN 0 AND 1
  ),
  quality_status VARCHAR(24) NOT NULL CHECK (
    quality_status IN (
      'PASSED',
      'BLURRY',
      'OUT_OF_FOCUS',
      'GLARE',
      'CROP_MISSING',
      'LOW_CONFIDENCE',
      'OCR_FAILED',
      'MANUAL_REQUIRED'
    )
  ),
  fallback_required BOOLEAN NOT NULL DEFAULT FALSE,
  fallback_reason VARCHAR(500),
  extracted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  reviewed_by_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  reviewed_at TIMESTAMPTZ,
  request_id VARCHAR(64),
  provider_model VARCHAR(100),
  CHECK (
    (source_type = 'OCR'
      AND is_manual_override = FALSE
      AND (
        quality_status IN ('LOW_CONFIDENCE', 'OCR_FAILED', 'MANUAL_REQUIRED')
        OR confidence_score IS NOT NULL
      ))
    OR
    (source_type = 'MANUAL'
      AND is_manual_override = TRUE
      AND fallback_reason IS NOT NULL
      AND length(btrim(fallback_reason)) >= 3)
    OR
    (source_type = 'SYSTEM'
      AND is_manual_override = FALSE)
  )
);

CREATE INDEX IF NOT EXISTS idx_ocr_extraction_job_field
  ON tai_xe_ho_so_ocr_extraction (ocr_job_id, ten_truong);

CREATE INDEX IF NOT EXISTS idx_ocr_extraction_driver_time
  ON tai_xe_ho_so_ocr_extraction (tai_xe_id, extracted_at DESC);

CREATE INDEX IF NOT EXISTS idx_ocr_extraction_document_version
  ON tai_xe_ho_so_ocr_extraction (phien_ban_tai_lieu_id);

CREATE INDEX IF NOT EXISTS idx_ocr_extraction_manual
  ON tai_xe_ho_so_ocr_extraction (tai_xe_id, is_manual_override)
  WHERE is_manual_override = TRUE;

ALTER TABLE tai_xe_ho_so_truong_nguon
  ADD COLUMN IF NOT EXISTS source_type VARCHAR(20),
  ADD COLUMN IF NOT EXISTS is_manual_override BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS confidence_score NUMERIC(5, 4),
  ADD COLUMN IF NOT EXISTS ocr_extraction_id BIGINT
    REFERENCES tai_xe_ho_so_ocr_extraction(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS fallback_reason VARCHAR(500);

UPDATE tai_xe_ho_so_truong_nguon
SET source_type = nguon
WHERE source_type IS NULL;

ALTER TABLE tai_xe_ho_so_truong_nguon
  ALTER COLUMN source_type SET NOT NULL;

ALTER TABLE tai_xe_ho_so_truong_nguon
  DROP CONSTRAINT IF EXISTS chk_truong_nguon_source,
  ADD CONSTRAINT chk_truong_nguon_source CHECK (
    source_type IN ('OCR', 'MANUAL', 'SYSTEM_CONFIG')
  );

ALTER TABLE tai_xe_ho_so_truong_nguon
  DROP CONSTRAINT IF EXISTS chk_truong_nguon_manual,
  ADD CONSTRAINT chk_truong_nguon_manual CHECK (
    (source_type = 'MANUAL'
      AND is_manual_override = TRUE
      AND fallback_reason IS NOT NULL)
    OR
    (source_type <> 'MANUAL'
      AND is_manual_override = FALSE)
  );

ALTER TABLE tai_xe_ho_so_truong_nguon
  DROP CONSTRAINT IF EXISTS chk_truong_nguon_confidence,
  ADD CONSTRAINT chk_truong_nguon_confidence CHECK (
    source_type <> 'OCR'
    OR (
      confidence_score IS NOT NULL
      AND confidence_score BETWEEN 0 AND 1
    )
  );

CREATE INDEX IF NOT EXISTS idx_truong_nguon_manual
  ON tai_xe_ho_so_truong_nguon (tai_xe_id, is_manual_override)
  WHERE is_manual_override = TRUE;

CREATE INDEX IF NOT EXISTS idx_tai_lieu_han_su_dung
  ON tai_xe_ho_so_tai_lieu (han_su_dung)
  WHERE han_su_dung IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_tai_lieu_active_expiry
  ON tai_xe_ho_so_tai_lieu (tai_xe_id, han_su_dung)
  WHERE da_xoa_luc IS NULL
    AND trang_thai IN ('CHO_XAC_MINH', 'DAT');

CREATE INDEX IF NOT EXISTS idx_tai_xe_gplx_expiry
  ON tai_xe (han_gplx)
  WHERE han_gplx IS NOT NULL;

ALTER TABLE tai_xe_ho_so_ocr_extraction ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_ho_so_ocr_extraction
  FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_ho_so_ocr_extraction_id_seq
  FROM anon, authenticated;
