const HANG_GPLX_HOP_LE = new Set([
  'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE',
]);

function ngayHienTaiIso(now = new Date()) {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

function danhGiaTaiXeChoXe({ taiXe, xe, now = new Date() }) {
  const ngay = ngayHienTaiIso(now);
  const lyDo = [];
  if (taiXe?.dang_hoat_dong !== true) {
    lyDo.push('Tài khoản tài xế không hoạt động.');
  }
  if (!taiXe?.so_gplx?.trim()) {
    lyDo.push('Chưa có số giấy phép lái xe.');
  }
  if (taiXe?.trang_thai_gplx !== 'DAT') {
    lyDo.push('Giấy phép lái xe chưa được Admin xác minh đạt.');
  }
  if (!taiXe?.han_gplx || taiXe.han_gplx < ngay) {
    lyDo.push('Giấy phép lái xe đã hết hạn hoặc chưa có ngày hết hạn.');
  }
  if (!HANG_GPLX_HOP_LE.has(taiXe?.hang_gplx)) {
    lyDo.push('Chưa có hạng giấy phép lái xe hợp lệ.');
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
      tx.so_gplx,
      tx.hang_gplx, tx.han_gplx::text AS han_gplx,
      tx.trang_thai_gplx, tx.han_ho_so::text AS han_ho_so,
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
      so_gplx: row.so_gplx,
      hang_gplx: row.hang_gplx,
      han_gplx: row.han_gplx,
      trang_thai_gplx: row.trang_thai_gplx,
      han_ho_so: row.han_ho_so,
    },
    xe: row.xe_id == null ? null : {
      hang_gplx_yeu_cau: row.hang_gplx_yeu_cau,
    },
  };
}

async function kiemTraTaiXeChoXe(db, taiXeId, xeId, {
  choPhepGiaiDoanRasoat = false,
  now = new Date(),
} = {}) {
  const thongTin = await docTaiXeChoXe(db, taiXeId, xeId);
  if (!thongTin) {
    return { duDieuKien: false, lyDo: ['Không tìm thấy hồ sơ tài xế.'] };
  }
  const ngay = ngayHienTaiIso(now);
  const hanRasoat = thongTin.taiXe.han_ho_so;
  if (
    choPhepGiaiDoanRasoat &&
    hanRasoat &&
    hanRasoat >= ngay
  ) {
    return { duDieuKien: true, dangTrongGiaiDoanRasoat: true, lyDo: [] };
  }
  return {
    ...danhGiaTaiXeChoXe({
      taiXe: thongTin.taiXe,
      xe: thongTin.xe,
      now,
    }),
    dangTrongGiaiDoanRasoat: false,
  };
}

module.exports = {
  HANG_GPLX_HOP_LE,
  danhGiaTaiXeChoXe,
  kiemTraTaiXeChoXe,
};
