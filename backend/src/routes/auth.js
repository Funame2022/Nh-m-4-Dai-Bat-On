const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { truyVan } = require('../db');
const { xacThuc } = require('../middleware/auth');
const { guiLoi, guiLoiTuException } = require('../apiErrors');

const router = express.Router();
const HASH_MAT_KHAU_GIA = bcrypt.hashSync('khong-phai-mat-khau-that', 10);

function thoiHanToken(vaiTro) {
  if (vaiTro === 'PHU_HUYNH') {
    return process.env.JWT_PARENT_EXPIRES || '7d';
  }
  if (vaiTro === 'TAI_XE' || vaiTro === 'BAO_MAU') {
    return process.env.JWT_STAFF_EXPIRES || '12h';
  }
  return process.env.JWT_ADMIN_EXPIRES || '7d';
}

router.post('/dang-nhap', async (req, res) => {
  try {
    const { email, matKhau, ungDung } = req.body || {};
    if (
      typeof email !== 'string' ||
      !email.trim() ||
      typeof matKhau !== 'string' ||
      !matKhau
    ) {
      return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Vui lòng nhập email và mật khẩu.');
    }
    if (ungDung != null && !['ADMIN', 'CLIENT'].includes(ungDung)) {
      return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Ứng dụng đăng nhập không hợp lệ.');
    }
    const kq = await truyVan(
      'SELECT * FROM nguoi_dung WHERE lower(btrim(email)) = $1',
      [email.trim().toLowerCase()],
    );
    const user = kq.rows[0];
    const matKhauDung = await bcrypt.compare(
      matKhau,
      user?.mat_khau_hash || HASH_MAT_KHAU_GIA,
    );
    if (!user || !matKhauDung) {
      return guiLoi(res, 401, 'SAI_THONG_TIN_DANG_NHAP', 'Email hoặc mật khẩu không đúng.');
    }
    if (
      (ungDung === 'ADMIN' &&
        !['QUAN_LY', 'TAI_XE', 'BAO_MAU'].includes(user.vai_tro)) ||
      (ungDung === 'CLIENT' && user.vai_tro === 'QUAN_LY')
    ) {
      return guiLoi(
        res,
        403,
        'SAI_UNG_DUNG',
        ungDung === 'ADMIN'
          ? 'Tài khoản này không thuộc nhóm được phép dùng ứng dụng Admin.'
          : 'Tài khoản quản lý vui lòng dùng ứng dụng BusCare Admin.',
      );
    }
    if (user.dang_hoat_dong === false) {
      return guiLoi(
        res,
        403,
        'TAI_KHOAN_BI_KHOA',
        'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
      );
    }
    const token = jwt.sign(
      {
        id: user.id,
        vaiTro: user.vai_tro,
        hoTen: user.ho_ten,
        authVersion: user.auth_version ?? 0,
      },
      process.env.JWT_SECRET,
      { expiresIn: thoiHanToken(user.vai_tro) }
    );
    res.json({
      token,
      nguoiDung: { id: user.id, email: user.email, hoTen: user.ho_ten, sdt: user.sdt, vaiTro: user.vai_tro }
    });
  } catch (e) {
    console.error('Login failed:', { code: e?.code ?? null, name: e?.name ?? 'Error' });
    guiLoiTuException(res, e, 'Không thể đăng nhập lúc này. Vui lòng thử lại.');
  }
});

router.get('/toi', xacThuc, async (req, res) => {
  const kq = await truyVan('SELECT id, email, ho_ten, sdt, vai_tro FROM nguoi_dung WHERE id = $1', [req.nguoiDung.id]);
  res.json(kq.rows[0]);
});

router.patch('/toi', xacThuc, async (req, res) => {
  const hoTen = typeof req.body?.hoTen === 'string' ? req.body.hoTen.trim() : '';
  if (!hoTen || hoTen.length > 120) {
    return res.status(400).json({ loi: 'Tên phải có từ 1 đến 120 ký tự' });
  }

  try {
    const kq = await truyVan(
      'UPDATE nguoi_dung SET ho_ten = $1 WHERE id = $2 RETURNING id, email, ho_ten, sdt, vai_tro',
      [hoTen, req.nguoiDung.id],
    );
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài khoản' });
    res.json(kq.rows[0]);
  } catch (_) {
    res.status(500).json({ loi: 'Không thể cập nhật tên tài khoản' });
  }
});

router.patch('/mat-khau', xacThuc, async (req, res) => {
  const { matKhauHienTai, matKhauMoi } = req.body || {};
  if (typeof matKhauHienTai !== 'string' || typeof matKhauMoi !== 'string') {
    return res.status(400).json({ loi: 'Vui lòng nhập mật khẩu hiện tại và mật khẩu mới' });
  }
  if (matKhauMoi.length < 8 || Buffer.byteLength(matKhauMoi, 'utf8') > 72) {
    return res.status(400).json({ loi: 'Mật khẩu mới phải từ 8 đến 72 byte' });
  }

  try {
    const kq = await truyVan(
      'SELECT mat_khau_hash FROM nguoi_dung WHERE id = $1',
      [req.nguoiDung.id],
    );
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài khoản' });
    if (!(await bcrypt.compare(matKhauHienTai, kq.rows[0].mat_khau_hash))) {
      return res.status(400).json({ loi: 'Mật khẩu hiện tại không đúng' });
    }

    const hash = await bcrypt.hash(matKhauMoi, 10);
    await truyVan('UPDATE nguoi_dung SET mat_khau_hash = $1 WHERE id = $2', [
      hash,
      req.nguoiDung.id,
    ]);
    res.json({ thongBao: 'Đã đổi mật khẩu' });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể đổi mật khẩu' });
  }
});

module.exports = router;
