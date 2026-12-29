const jwt = require('jsonwebtoken');
const { guiLoi } = require('../apiErrors');
const { truyVan } = require('../db');

async function xacThuc(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return guiLoi(res, 401, 'THIEU_TOKEN', 'Thiếu thông tin xác thực.');

  let nguoiDung;
  try {
    nguoiDung = jwt.verify(token, process.env.JWT_SECRET);
  } catch (_) {
    return guiLoi(res, 401, 'PHIEN_KHONG_HOP_LE', 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn.');
  }

  try {
    const result = await truyVan(
      `SELECT vai_tro, dang_hoat_dong, auth_version
       FROM nguoi_dung
       WHERE id = $1 AND vai_tro = $2 AND dang_hoat_dong = TRUE`,
      [nguoiDung.id, nguoiDung.vaiTro],
    );
    const current = result.rows[0];
    if (
      !current ||
      current.dang_hoat_dong !== true ||
      current.vai_tro !== nguoiDung.vaiTro ||
      Number(current.auth_version ?? 0) !== Number(nguoiDung.authVersion ?? 0)
    ) {
      return guiLoi(
        res,
        401,
        'PHIEN_KHONG_HOP_LE',
        'Tài khoản không còn hoạt động hoặc quyền đã thay đổi.',
      );
    }
    if (nguoiDung.sid) {
      const sessionResult = await truyVan(
        `SELECT id, thu_hoi_luc, het_han_luc, lan_hoat_dong_luc
         FROM phien_dang_nhap
         WHERE id = $1 AND nguoi_dung_id = $2`,
        [nguoiDung.sid, nguoiDung.id],
      );
      const session = sessionResult.rows[0];
      if (
        !session ||
        session.thu_hoi_luc ||
        new Date(session.het_han_luc).getTime() <= Date.now()
      ) {
        return guiLoi(
          res,
          401,
          'PHIEN_KHONG_HOP_LE',
          'Phiên đăng nhập không còn hiệu lực.',
        );
      }
      if (
        !session.lan_hoat_dong_luc ||
        Date.now() - new Date(session.lan_hoat_dong_luc).getTime() >= 5 * 60 * 1000
      ) {
        await truyVan(
          `UPDATE phien_dang_nhap
           SET lan_hoat_dong_luc = NOW()
           WHERE id = $1 AND thu_hoi_luc IS NULL
             AND het_han_luc > NOW()`,
          [nguoiDung.sid],
        );
      }
    }
    req.nguoiDung = nguoiDung;
    return next();
  } catch (e) {
    // Không thể xác minh trạng thái tài khoản: từ chối truy cập (fail-closed)
    // nhưng trả 503 để phân biệt lỗi hệ thống với token không hợp lệ.
    return guiLoi(
      res,
      503,
      'LOI_HE_THONG',
      'Không thể xác minh tài khoản lúc này. Vui lòng thử lại.',
    );
  }
}

function choPhep(...vaiTroChoPhep) {
  return (req, res, next) => {
    if (!vaiTroChoPhep.includes(req.nguoiDung.vaiTro)) {
      return guiLoi(res, 403, 'KHONG_CO_QUYEN', 'Bạn không có quyền thực hiện chức năng này.');
    }
    next();
  };
}

module.exports = { xacThuc, choPhep };
