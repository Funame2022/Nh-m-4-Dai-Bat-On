const { taoOutbox } = require('./thongBaoHeThong');

async function guiThongBaoCanhBaoAdmin(db, {
  loaiSuKien,
  tieuDe,
  noiDung,
  duLieu = {},
  khoaChongTrung,
}) {
  if (!db || typeof db.query !== 'function' || !khoaChongTrung) return [];
  let nguoiNhan;
  try {
    nguoiNhan = await db.query(`
      SELECT id FROM nguoi_dung
      WHERE vai_tro = 'QUAN_LY' AND dang_hoat_dong = TRUE
    `);
  } catch (_) {
    return [];
  }
  const daTao = [];
  for (const row of nguoiNhan.rows || []) {
    const nguoiNhanId = Number(row.id);
    if (!Number.isSafeInteger(nguoiNhanId) || nguoiNhanId < 1) continue;
    try {
      const key = `${khoaChongTrung}:${nguoiNhanId}`;
      const kq = await db.query(`
        INSERT INTO thong_bao_he_thong (
          nguoi_nhan_id, loai_su_kien, tieu_de, noi_dung, du_lieu, khoa_chong_trung
        ) VALUES ($1, $2, $3, $4, $5::jsonb, $6)
        ON CONFLICT (khoa_chong_trung) DO NOTHING
        RETURNING id, nguoi_nhan_id
      `, [
        nguoiNhanId,
        loaiSuKien,
        tieuDe.slice(0, 160),
        noiDung,
        JSON.stringify(duLieu),
        key,
      ]);
      const thongBao = kq.rows?.[0];
      if (!thongBao) continue;
      daTao.push(thongBao);
      await taoOutbox(db, {
        loaiNguon: 'HE_THONG',
        nguonId: thongBao.id,
        nguoiNhanId,
        ungDung: 'ADMIN',
        loaiSuKien,
        tieuDe,
        noiDung,
        duLieu,
        khoaChongTrung: `outbox:HE_THONG:${thongBao.id}:${nguoiNhanId}`,
      });
    } catch (_) {
      // Lỗi ghi thông báo không được làm hỏng xử lý GPS/duyệt tuyến.
    }
  }
  return daTao;
}

module.exports = { guiThongBaoCanhBaoAdmin };
