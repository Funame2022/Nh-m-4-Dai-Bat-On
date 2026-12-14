const jwt = require('jsonwebtoken');
const { truyVan } = require('../db');
const { guiLoi } = require('../apiErrors');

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
    // Chỉ đọc hai cột cần thiết, không bao giờ trả hash mật khẩu.
    const kq = await truyVan(`
      SELECT vai_tro, dang_hoat_dong, auth_version
      FROM nguoi_dung
      WHERE id = $1 AND vai_tro = $2 AND dang_hoat_dong = TRUE
    `, [nguoiDung.id, nguoiDung.vaiTro]);
    const hienTai = kq.rows[0];
    if (
      !hienTai ||
      hienTai.dang_hoat_dong !== true ||
      hienTai.vai_tro !== nguoiDung.vaiTro ||
      Number(hienTai.auth_version ?? 0) !== Number(nguoiDung.authVersion ?? 0)
    ) {
      return guiLoi(
        res,
        401,
        'PHIEN_KHONG_HOP_LE',
        'Tài khoản không còn hoạt động hoặc quyền đã thay đổi.',
      );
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
