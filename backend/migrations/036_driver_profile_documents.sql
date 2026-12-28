CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu (
  id BIGSERIAL PRIMARY KEY,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  loai_tai_lieu VARCHAR(32) NOT NULL CHECK (
    loai_tai_lieu IN (
      'CCCD_TREN',
      'CCCD_DUOI',
      'GPLX_TREN',
      'GPLX_DUOI',
      'KHAM_SUCKHOE',
      'NGHIEPVU_VANTAI',
      'HOPDONG',
      'DAO_TAO',
      'SO_CAP_CUU'
    )
  ),
  ten_goc VARCHAR(255),
  duong_dan_luu_tru TEXT NOT NULL,
  content_type VARCHAR(100) NOT NULL,
  kich_thuoc BIGINT NOT NULL CHECK (kich_thuoc > 0 AND kich_thuoc <= 10485760),
  so_tai_lieu VARCHAR(80),
  ngay_cap DATE,
  han_su_dung DATE,
  trang_thai VARCHAR(24) NOT NULL DEFAULT 'CHO_XAC_MINH' CHECK (
    trang_thai IN ('CHO_XAC_MINH', 'DAT', 'TU_CHOI', 'BI_THU_HOI')
  ),
  ly_do_tu_choi TEXT,
  nguoi_tai_len_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  nguoi_xac_minh_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  tai_len_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  xac_minh_luc TIMESTAMPTZ,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_tai_xe_tai_lieu_loai
  ON tai_xe_ho_so_tai_lieu (tai_xe_id, loai_tai_lieu);

CREATE INDEX IF NOT EXISTS idx_tai_xe_tai_lieu_trang_thai
  ON tai_xe_ho_so_tai_lieu (tai_xe_id, trang_thai, han_su_dung);

CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu_lich_su (
  id BIGSERIAL PRIMARY KEY,
  tai_lieu_id BIGINT REFERENCES tai_xe_ho_so_tai_lieu(id) ON DELETE SET NULL,
  tai_xe_id INT NOT NULL REFERENCES tai_xe(id) ON DELETE CASCADE,
  loai_tai_lieu VARCHAR(32) NOT NULL,
  hanh_dong VARCHAR(24) NOT NULL CHECK (
    hanh_dong IN ('TAI_LEN', 'THAY_THE', 'XEM', 'XAC_MINH', 'TU_CHOI', 'THU_HOI', 'XOA')
  ),
  duong_dan_cu TEXT,
  duong_dan_moi TEXT,
  nguoi_thuc_hien_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ghi_chu TEXT,
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tai_lieu_lich_su_tai_xe
  ON tai_xe_ho_so_tai_lieu_lich_su (tai_xe_id, tao_luc DESC, id DESC);

ALTER TABLE tai_xe
  ADD COLUMN IF NOT EXISTS trang_thai_ho_so VARCHAR(24) NOT NULL DEFAULT 'CHO_BO_SUNG',
  ADD COLUMN IF NOT EXISTS ho_so_xac_minh_luc TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ho_so_xac_minh_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS ho_so_ly_do TEXT;

ALTER TABLE tai_xe
  DROP CONSTRAINT IF EXISTS tai_xe_trang_thai_ho_so_check,
  ADD CONSTRAINT tai_xe_trang_thai_ho_so_check CHECK (
    trang_thai_ho_so IN (
      'NHAP',
      'CHO_BO_SUNG',
      'CHO_DUYET',
      'DAT',
      'SAP_HET_HAN',
      'KHONG_DU_DIEU_KIEN',
      'KHOA'
    )
  );

UPDATE tai_xe
SET trang_thai_ho_so =
  CASE
    WHEN trang_thai_gplx = 'DAT'
      AND hang_gplx IS NOT NULL
      AND han_gplx IS NOT NULL
      AND han_gplx >= CURRENT_DATE
    THEN 'CHO_BO_SUNG'
    ELSE 'CHO_BO_SUNG'
  END;

ALTER TABLE tai_xe_ho_so_tai_lieu ENABLE ROW LEVEL SECURITY;
ALTER TABLE tai_xe_ho_so_tai_lieu_lich_su ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE tai_xe_ho_so_tai_lieu,
  tai_xe_ho_so_tai_lieu_lich_su FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE tai_xe_ho_so_tai_lieu_id_seq,
  tai_xe_ho_so_tai_lieu_lich_su_id_seq FROM anon, authenticated;
