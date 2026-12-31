const HANG_GPLX_HOP_LE = new Set([
  'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE',
]);
const { kiemTraThongTinBatBuoc } = require('./driverDocumentWorkflow');

function laMoiTruongDemoDuocPhep(env = process.env) {
  if (
    String(env.BUSCARE_DEMO_SWITCH_ALLOWED || '').trim().toLowerCase() !== 'true' ||
    String(env.BUSCARE_DEPLOYMENT_ENV || '').trim().toLowerCase() !== 'demo' ||
    String(env.NODE_ENV || '').trim().toLowerCase() === 'production' ||
    !env.DATABASE_URL ||
    !env.BUSCARE_DEMO_DATABASE_HOST
  ) {
    return false;
  }
  try {
    const databaseUrl = new URL(env.DATABASE_URL);
    return databaseUrl.hostname.toLowerCase() ===
        String(env.BUSCARE_DEMO_DATABASE_HOST).trim().toLowerCase() &&
      databaseUrl.pathname.toLowerCase() === '/buscare_demo';
  } catch {
    return false;
  }
}

async function docCheDoDemo(db) {
  if (!laMoiTruongDemoDuocPhep()) return false;
  const result = await db.query(`
    SELECT che_do_demo
    FROM buscare_demo_config
    WHERE id = 1
  `);
  if (!result.rows[0]) {
    throw new Error('Thiếu cấu hình database demo; không thể xác định chế độ demo.');
  }
  return result.rows[0].che_do_demo === true;
}

function ngayHienTaiIso(now = new Date()) {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

function danhGiaTaiXeChoXe({
  taiXe,
  xe,
  now = new Date(),
}) {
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
  if (taiXe?.trang_thai_ho_so !== 'ACTIVE') {
    lyDo.push(taiXe?.ho_so_ly_do || 'Hồ sơ tài xế chưa được duyệt và kích hoạt.');
  }
  const missingFields = kiemTraThongTinBatBuoc(taiXe);
  if (missingFields.length > 0) {
    lyDo.push(`Thiếu thông tin hồ sơ bắt buộc: ${missingFields.join(', ')}.`);
  }
  const missingDocuments = Array.isArray(taiXe?.giay_to_bat_buoc_thieu)
    ? taiXe.giay_to_bat_buoc_thieu
    : [];
  if (missingDocuments.length > 0) {
    lyDo.push(`Thiếu hoặc hết hạn giấy tờ bắt buộc: ${missingDocuments.join(', ')}.`);
  }
  if (!taiXe?.han_cccd || taiXe.han_cccd < ngay) {
    lyDo.push('CCCD đã hết hạn hoặc chưa có ngày hết hạn.');
  }
  return { duDieuKien: lyDo.length === 0, lyDo };
}

function danhGiaTaiXeDemoChoXe({ taiXe, xe }) {
  const lyDo = [];
  if (taiXe?.dang_hoat_dong !== true) {
    lyDo.push('Tài khoản tài xế không hoạt động.');
  }
  if (!HANG_GPLX_HOP_LE.has(xe?.hang_gplx_yeu_cau)) {
    lyDo.push('Xe chưa được khai báo hạng giấy phép lái xe yêu cầu.');
  } else if (!HANG_GPLX_HOP_LE.has(taiXe?.hang_gplx)) {
    lyDo.push('Cần khai báo hạng giấy phép mô phỏng cho tài xế.');
  } else if (taiXe.hang_gplx !== xe.hang_gplx_yeu_cau) {
    lyDo.push('Hạng giấy phép mô phỏng không khớp hạng đã khai báo cho xe.');
  }
  return { duDieuKien: lyDo.length === 0, lyDo };
}

async function docTaiXeChoXe(db, taiXeId, xeId, now = new Date(), chuyenDiId = null) {
  const ketQua = await db.query(`
    SELECT nd.dang_hoat_dong AS tai_xe_dang_hoat_dong,
      nd.ho_ten,
      tx.so_gplx,
      tx.hang_gplx, tx.han_gplx::text AS han_gplx,
      tx.trang_thai_gplx, tx.han_ho_so::text AS han_ho_so,
      tx.trang_thai_ho_so, tx.ho_so_ly_do,
      tx.ho_so_phien_ban,
      tx.ma_cccd, tx.han_cccd::text AS han_cccd,
      tx.ngay_sinh::text AS ngay_sinh, tx.que_quan,
      tx.dia_chi_thuong_tru, tx.nguoi_lien_he_khan_cap,
      tx.sdt_lien_he_khan_cap,
      demo.trang_thai AS demo_trang_thai,
      demo.phien_ban_ho_so AS demo_phien_ban_ho_so,
      demo.ghi_chu AS demo_ghi_chu,
      COALESCE(required_docs.missing, ARRAY[]::text[]) AS giay_to_bat_buoc_thieu,
      x.id AS xe_id, x.hang_gplx_yeu_cau
    FROM tai_xe tx
    JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
    LEFT JOIN xe x ON x.id = $2
    LEFT JOIN LATERAL (
      SELECT trang_thai, phien_ban_ho_so, ghi_chu
      FROM tai_xe_demo_phe_duyet
      WHERE tai_xe_id = tx.id
      ORDER BY id DESC
      LIMIT 1
    ) demo ON TRUE
    LEFT JOIN LATERAL (
      SELECT array_agg(required_doc.type) FILTER (WHERE NOT EXISTS (
        SELECT 1
        FROM tai_xe_ho_so_tai_lieu document
        JOIN tai_xe_ho_so_tai_lieu_phien_ban version
          ON version.id = document.phien_ban_hien_tai_id
        WHERE document.tai_xe_id = tx.id
          AND document.loai_tai_lieu = required_doc.type
          AND document.da_xoa_luc IS NULL
          AND (
            (required_doc.type = 'BIEN_BAN_NONG_DO_CON'
              AND document.chuyen_di_id = $4)
            OR
            (required_doc.type <> 'BIEN_BAN_NONG_DO_CON'
              AND document.chuyen_di_id IS NULL)
          )
          AND document.trang_thai = 'DAT'
          AND version.trang_thai_chat_luong = 'DAT'
          AND (
            required_doc.type IN ('CCCD_TREN', 'CCCD_DUOI', 'ANH_CHAN_DUNG')
            OR (document.han_su_dung IS NOT NULL AND document.han_su_dung >= $3::date)
          )
      )) AS missing
      FROM unnest(ARRAY[
        'CCCD_TREN', 'CCCD_DUOI', 'GPLX_TREN', 'GPLX_DUOI',
        'KHAM_SUCKHOE', 'XET_NGHIEM_MA_TUY',
        'BIEN_BAN_NONG_DO_CON', 'ANH_CHAN_DUNG'
      ]::text[]) AS required_doc(type)
      WHERE required_doc.type <> 'BIEN_BAN_NONG_DO_CON'
        OR $4::int IS NOT NULL
    ) required_docs ON TRUE
    WHERE tx.id = $1
  `, [taiXeId, xeId, ngayHienTaiIso(now), chuyenDiId]);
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
      ho_ten: row.ho_ten,
      trang_thai_ho_so: row.trang_thai_ho_so,
      ho_so_ly_do: row.ho_so_ly_do,
      ho_so_phien_ban: row.ho_so_phien_ban,
      ma_cccd: row.ma_cccd,
      han_cccd: row.han_cccd,
      ngay_sinh: row.ngay_sinh,
      que_quan: row.que_quan,
      dia_chi_thuong_tru: row.dia_chi_thuong_tru,
      nguoi_lien_he_khan_cap: row.nguoi_lien_he_khan_cap,
      sdt_lien_he_khan_cap: row.sdt_lien_he_khan_cap,
      giay_to_bat_buoc_thieu: row.giay_to_bat_buoc_thieu,
      demo_trang_thai: row.demo_trang_thai,
      demo_phien_ban_ho_so: row.demo_phien_ban_ho_so,
      demo_ghi_chu: row.demo_ghi_chu,
    },
    xe: row.xe_id == null ? null : {
      hang_gplx_yeu_cau: row.hang_gplx_yeu_cau,
    },
  };
}

async function kiemTraTaiXeChoXe(db, taiXeId, xeId, {
  now = new Date(),
  chuyenDiId = null,
} = {}) {
  const thongTin = await docTaiXeChoXe(db, taiXeId, xeId, now, chuyenDiId);
  if (!thongTin) {
    return { duDieuKien: false, lyDo: ['Không tìm thấy hồ sơ tài xế.'] };
  }
  if (await docCheDoDemo(db)) {
    return {
      ...danhGiaTaiXeDemoChoXe({
        taiXe: thongTin.taiXe,
        xe: thongTin.xe,
      }),
      duocDuyetDemo: true,
      dangTrongGiaiDoanRasoat: false,
    };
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
  danhGiaTaiXeDemoChoXe,
  docCheDoDemo,
  kiemTraTaiXeChoXe,
  laMoiTruongDemoDuocPhep,
};
