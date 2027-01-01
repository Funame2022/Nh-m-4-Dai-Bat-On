DROP TABLE IF EXISTS buscare_demo_config_audit;
DROP TABLE IF EXISTS buscare_demo_config;
DROP TABLE IF EXISTS tai_xe_demo_phe_duyet;

WITH expired_document_profiles AS (
  SELECT driver.id, driver.nguoi_dung_id
  FROM tai_xe driver
  JOIN nguoi_dung account ON account.id = driver.nguoi_dung_id
  WHERE driver.trang_thai_ho_so = 'SUSPENDED'
    AND driver.ho_so_ly_do IN (
      'Giấy tờ bắt buộc đã hết hạn.',
      'Thông tin hồ sơ thay đổi; cần duyệt lại.',
      'Có trường nhập tay cần duyệt độc lập.',
      'Có ngày giấy tờ nhập tay cần duyệt độc lập.',
      'Tài liệu mới cần kiểm tra và duyệt lại.',
      'Kết quả OCR đã được xác nhận; cần duyệt hồ sơ.',
      'Tài liệu đã bị gỡ khỏi hồ sơ.'
    )
    AND account.dang_hoat_dong = FALSE
),
reactivated_profiles AS (
  UPDATE tai_xe driver
  SET trang_thai_ho_so = 'ACTIVE',
      ho_so_ly_do = NULL,
      ho_so_phien_ban = ho_so_phien_ban + 1,
      ho_so_cap_nhat_luc = NOW()
  FROM expired_document_profiles expired
  WHERE driver.id = expired.id
  RETURNING driver.nguoi_dung_id
)
UPDATE nguoi_dung account
SET dang_hoat_dong = TRUE,
    auth_version = auth_version + 1
FROM reactivated_profiles reactivated
WHERE account.id = reactivated.nguoi_dung_id;
