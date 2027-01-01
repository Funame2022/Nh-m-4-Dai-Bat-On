const HANG_GPLX_HOP_LE = new Set([
  'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE',
]);

function danhGiaTaiXeChoXe({
  taiXe,
  xe,
}) {
  const lyDo = [];
  if (taiXe?.dang_hoat_dong !== true) {
    lyDo.push('Tài khoản tài xế không hoạt động.');
  }
  if (!HANG_GPLX_HOP_LE.has(taiXe?.hang_gplx)) {
    lyDo.push('Chưa khai báo hạng giấy phép mô phỏng cho tài xế.');
  }
  if (!HANG_GPLX_HOP_LE.has(xe?.hang_gplx_yeu_cau)) {
    lyDo.push('Xe chưa được khai báo hạng giấy phép lái xe yêu cầu.');
  } else if (taiXe?.hang_gplx !== xe.hang_gplx_yeu_cau) {
    lyDo.push('Hạng giấy phép lái xe không khớp hạng đã khai báo cho xe.');
  }
  return { duDieuKien: lyDo.length === 0, lyDo };
}

async function docTaiXeChoXe(db, taiXeId, xeId) {
  const ketQua = await db.query(`
    SELECT nd.dang_hoat_dong AS tai_xe_dang_hoat_dong,
      tx.hang_gplx,
      x.id AS xe_id, x.hang_gplx_yeu_cau
    FROM tai_xe tx
    JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
    LEFT JOIN xe x ON x.id = $2
    WHERE tx.id = $1
  `, [taiXeId, xeId]);
  const row = ketQua.rows[0];
  if (!row) return null;
  return {
    taiXe: {
      dang_hoat_dong: row.tai_xe_dang_hoat_dong,
      hang_gplx: row.hang_gplx,
    },
    xe: row.xe_id == null ? null : {
      hang_gplx_yeu_cau: row.hang_gplx_yeu_cau,
    },
  };
}

async function kiemTraTaiXeChoXe(db, taiXeId, xeId) {
  const thongTin = await docTaiXeChoXe(db, taiXeId, xeId);
  if (!thongTin) {
    return { duDieuKien: false, lyDo: ['Không tìm thấy hồ sơ tài xế.'] };
  }
  return danhGiaTaiXeChoXe({
    taiXe: thongTin.taiXe,
    xe: thongTin.xe,
  });
}

module.exports = {
  HANG_GPLX_HOP_LE,
  danhGiaTaiXeChoXe,
  kiemTraTaiXeChoXe,
};
