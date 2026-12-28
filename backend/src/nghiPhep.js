// Kiểm tra tuyến có tài xế/bảo mẫu đang được phân công nghỉ phép đã duyệt
// trong ngày hay không. `db` có thể là pg client hoặc đối tượng có query().
async function tuyenCoNhanSuNghiPhep(db, tuyenId, ngay) {
  const kq = await db.query(`
    SELECT 1
    FROM tuyen t
    JOIN tai_xe tx ON tx.id = t.tai_xe_id
    LEFT JOIN bao_mau bm ON bm.id = t.bao_mau_id
    WHERE t.id = $1
      AND (
        EXISTS (
          SELECT 1
          FROM don_nghi dn
          WHERE dn.nguoi_dung_id = tx.nguoi_dung_id
            AND dn.trang_thai = 'APPROVED'
            AND COALESCE($2::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date) BETWEEN dn.tu_ngay AND dn.den_ngay
        )
        OR (
          t.bao_mau_id IS NOT NULL
          AND EXISTS (
            SELECT 1
            FROM don_nghi dn
            WHERE dn.nguoi_dung_id = bm.nguoi_dung_id
              AND dn.trang_thai = 'APPROVED'
              AND COALESCE($2::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date) BETWEEN dn.tu_ngay AND dn.den_ngay
          )
        )
      )
  `, [tuyenId, ngay || null]);
  return kq.rows.length > 0;
}

module.exports = { tuyenCoNhanSuNghiPhep };
