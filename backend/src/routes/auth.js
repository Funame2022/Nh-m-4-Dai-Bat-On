const express = require('express');
const bcrypt = require('bcryptjs');
const crypto = require('node:crypto');
const jwt = require('jsonwebtoken');
const { truyVan } = require('../db');
const { xacThuc } = require('../middleware/auth');
const { guiLoi, guiLoiTuException } = require('../apiErrors');
const {
  dongCacPhien,
  dongPhienNguoiDung,
} = require('../giamSatSocket');
const {
  thongTinDangNhap,
  kiemTraGioiHan,
  ghiNhanDangNhapThatBai,
  xoaGioiHanTheoTaiKhoan,
} = require('../authSecurity');

const router = express.Router();
const HASH_MAT_KHAU_GIA = bcrypt.hashSync('khong-phai-mat-khau-that', 10);

function metadataYeuCau(req) {
  const userAgent = typeof req.get('user-agent') === 'string'
    ? req.get('user-agent').slice(0, 1000)
    : null;
  const requestId = typeof req.get('x-request-id') === 'string'
    && req.get('x-request-id').trim()
    ? req.get('x-request-id').trim().slice(0, 64)
    : crypto.randomUUID();
  const ua = (userAgent || '').toLowerCase();
  let loaiThietBi = 'UNKNOWN';
  if (/mobile|android|iphone|ipad|ipod/.test(ua)) {
    loaiThietBi = /ipad|tablet/.test(ua) ? 'TABLET' : 'MOBILE';
  } else if (ua) {
    loaiThietBi = 'DESKTOP';
  }
  let heDieuHanh = null;
  if (/windows/.test(ua)) heDieuHanh = 'Windows';
  else if (/android/.test(ua)) heDieuHanh = 'Android';
  else if (/iphone|ipad|ipod/.test(ua)) heDieuHanh = 'iOS';
  else if (/mac os/.test(ua)) heDieuHanh = 'macOS';
  else if (/linux/.test(ua)) heDieuHanh = 'Linux';
  let trinhDuyet = null;
  if (/edg\//.test(ua)) trinhDuyet = 'Edge';
  else if (/chrome|crios/.test(ua)) trinhDuyet = 'Chrome';
  else if (/safari/.test(ua)) trinhDuyet = 'Safari';
  else if (/firefox|fxios/.test(ua)) trinhDuyet = 'Firefox';
  return { userAgent, requestId, loaiThietBi, heDieuHanh, trinhDuyet };
}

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
    const emailChuanHoa = email.trim().toLowerCase();
    const thongTin = thongTinDangNhap(req, emailChuanHoa);
    const metadata = metadataYeuCau(req);
    const blockedUntil = await kiemTraGioiHan([
      thongTin.accountKey,
      thongTin.ipKey,
    ]);
    if (blockedUntil && blockedUntil.getTime() > Date.now()) {
      const retryAfter = Math.max(
        1,
        Math.ceil((blockedUntil.getTime() - Date.now()) / 1000),
      );
      res.set('Retry-After', String(retryAfter));
      await truyVan(
        `INSERT INTO su_kien_bao_mat
           (nguoi_dung_id, loai, trang_thai, ung_dung, ip_bam,
            phuong_thuc_xac_thuc, loai_thiet_bi, he_dieu_hanh, trinh_duyet,
            user_agent, muc_rui_ro, ma_loi, request_id)
         VALUES ($1, 'DANG_NHAP_BI_CHAN', 'BI_CHAN', $2, $3,
                 'MAT_KHAU', $4, $5, $6, $7, 'CAO', 'DANG_NHAP_BI_GIOI_HAN', $8)`,
        [
          null,
          ungDung || null,
          thongTin.ipHash,
          metadata.loaiThietBi,
          metadata.heDieuHanh,
          metadata.trinhDuyet,
          metadata.userAgent,
          metadata.requestId,
        ],
      );
      return guiLoi(
        res,
        429,
        'DANG_NHAP_BI_GIOI_HAN',
        'Đăng nhập tạm thời bị giới hạn. Vui lòng thử lại sau.',
      );
    }
    const kq = await truyVan(
      'SELECT * FROM nguoi_dung WHERE lower(btrim(email)) = $1',
      [emailChuanHoa],
    );
    const user = kq.rows[0];
    const matKhauDung = await bcrypt.compare(
      matKhau,
      user?.mat_khau_hash || HASH_MAT_KHAU_GIA,
    );
    if (!user || !matKhauDung) {
      await ghiNhanDangNhapThatBai({
        keys: [thongTin.accountKey, thongTin.ipKey],
        userId: user?.id,
        app: ungDung,
        ipHash: thongTin.ipHash,
      });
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
    const app = ungDung || (user.vai_tro === 'QUAN_LY' ? 'ADMIN' : 'CLIENT');
    const sid = crypto.randomUUID();
    const platform = [
      'android',
      'ios',
      'web',
      'windows',
      'macos',
      'linux',
    ].includes(req.body?.nenTang)
      ? req.body.nenTang
      : null;
    const appVersion =
      typeof req.body?.phienBanApp === 'string'
        ? req.body.phienBanApp.trim().slice(0, 32) || null
        : null;
    const deviceName =
      typeof req.body?.tenThietBi === 'string'
        ? req.body.tenThietBi.trim().slice(0, 120) || null
        : null;
    const previousSessions = await truyVan(
      `SELECT COUNT(*)::int AS total FROM phien_dang_nhap
       WHERE nguoi_dung_id = $1`,
      [user.id],
    );
    const deviceLabel = [
      metadata.heDieuHanh,
      metadata.trinhDuyet,
      metadata.loaiThietBi === 'MOBILE'
        ? 'mobile'
        : metadata.loaiThietBi === 'TABLET'
          ? 'tablet'
          : null,
    ].filter(Boolean).join(' · ') || deviceName || 'Thiết bị';
    const alertCandidate = previousSessions.rows[0]?.total > 0;
    const token = jwt.sign(
      {
        id: user.id,
        vaiTro: user.vai_tro,
        hoTen: user.ho_ten,
        authVersion: user.auth_version ?? 0,
        sid,
      },
      process.env.JWT_SECRET,
      { expiresIn: thoiHanToken(user.vai_tro) }
    );
    const decodedToken = jwt.decode(token);
    await truyVan(
      `WITH phien AS (
         INSERT INTO phien_dang_nhap
           (id, nguoi_dung_id, auth_version, ung_dung, nen_tang,
            phien_ban_app, ten_thiet_bi, ip_bam, het_han_luc,
            lan_hoat_dong_luc, user_agent, loai_thiet_bi, he_dieu_hanh,
            trinh_duyet, thiet_bi_label, request_id)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, to_timestamp($9),
                 NOW(), $10, $11, $12, $13, $14, $15)
         RETURNING id
       )
       INSERT INTO su_kien_bao_mat
         (nguoi_dung_id, phien_id, loai, trang_thai, ung_dung, ip_bam,
          phuong_thuc_xac_thuc, loai_thiet_bi, he_dieu_hanh, trinh_duyet,
          user_agent, muc_rui_ro, request_id)
       SELECT $2, id, 'DANG_NHAP_THANH_CONG', 'THANH_CONG', $4, $8,
              'MAT_KHAU', $11, $12, $13, $10, 'THAP', $15 FROM phien`,
      [
        sid,
        user.id,
        user.auth_version ?? 0,
        app,
        platform,
        appVersion,
        deviceName,
        thongTin.ipHash,
        decodedToken.exp,
        metadata.userAgent,
        metadata.loaiThietBi,
        metadata.heDieuHanh,
        metadata.trinhDuyet,
        deviceLabel,
        metadata.requestId,
      ],
    );
    if (alertCandidate) {
      await truyVan(
        `INSERT INTO canh_bao_bao_mat
           (nguoi_dung_id, loai, muc_do, trang_thai, ly_do)
         SELECT $1, 'THIET_BI_MOI', 'THAP', 'MO',
                'Phát hiện đăng nhập từ cấu hình thiết bị hoặc trình duyệt mới.'
         WHERE NOT EXISTS (
           SELECT 1 FROM phien_dang_nhap
           WHERE nguoi_dung_id = $1
             AND id <> $2::uuid
             AND nen_tang IS NOT DISTINCT FROM $3
             AND loai_thiet_bi IS NOT DISTINCT FROM $4
             AND he_dieu_hanh IS NOT DISTINCT FROM $5
             AND trinh_duyet IS NOT DISTINCT FROM $6
         )`,
        [
          user.id,
          sid,
          platform,
          metadata.loaiThietBi,
          metadata.heDieuHanh,
          metadata.trinhDuyet,
        ],
      );
    }
    await xoaGioiHanTheoTaiKhoan(thongTin.accountKey);
    res.json({
      token,
      nguoiDung: { id: user.id, email: user.email, hoTen: user.ho_ten, sdt: user.sdt, vaiTro: user.vai_tro }
    });
  } catch (e) {
    console.error('Login failed:', { code: e?.code ?? null, name: e?.name ?? 'Error' });
    guiLoiTuException(res, e, 'Không thể đăng nhập lúc này. Vui lòng thử lại.');
  }
});

router.get('/phien-dang-nhap', xacThuc, async (req, res) => {
  const parsedLimit = Number.parseInt(req.query.limit, 10);
  const parsedPage = Number.parseInt(req.query.page, 10);
  const limit = Number.isInteger(parsedLimit)
    ? Math.max(1, Math.min(parsedLimit, 50))
    : 20;
  const page = Number.isInteger(parsedPage) ? Math.max(parsedPage, 1) : 1;
  const offset = (page - 1) * limit;
  if (!Number.isSafeInteger(offset)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Số trang không hợp lệ.');
  }
  try {
    const result = await truyVan(
      `SELECT s.id::text, s.ung_dung, s.nen_tang, s.phien_ban_app,
              s.ten_thiet_bi, s.tao_luc, s.het_han_luc, s.thu_hoi_luc,
              s.lan_hoat_dong_luc, s.loai_thiet_bi, s.he_dieu_hanh,
              s.trinh_duyet, s.thiet_bi_label,
              (s.auth_version = nd.auth_version
                AND s.thu_hoi_luc IS NULL
                AND s.het_han_luc > NOW()) AS dang_hoat_dong,
              COALESCE(s.id = $2::uuid, FALSE) AS hien_tai
       FROM phien_dang_nhap s
       JOIN nguoi_dung nd ON nd.id = s.nguoi_dung_id
       WHERE s.nguoi_dung_id = $1
         AND s.tao_luc >= NOW() - INTERVAL '90 days'
       ORDER BY s.tao_luc DESC, s.id DESC
       LIMIT $3 OFFSET $4`,
      [req.nguoiDung.id, req.nguoiDung.sid, limit + 1, offset],
    );
    const hasMore = result.rows.length > limit;
    res.json({
      items: result.rows.slice(0, limit),
      hasMore,
      page,
    });
  } catch (error) {
    console.error('Could not load login sessions:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể tải lịch sử đăng nhập lúc này.');
  }
});

router.get('/lich-su-dang-nhap', xacThuc, async (req, res) => {
  const parsedLimit = Number.parseInt(req.query.limit, 10);
  const parsedPage = Number.parseInt(req.query.page, 10);
  const limit = Number.isInteger(parsedLimit)
    ? Math.max(1, Math.min(parsedLimit, 50))
    : 20;
  const page = Number.isInteger(parsedPage) ? Math.max(parsedPage, 1) : 1;
  const offset = (page - 1) * limit;
  const allowedStatus = new Set(['THANH_CONG', 'THAT_BAI', 'BI_CHAN', 'DANG_NGO', 'THONG_TIN']);
  const status = allowedStatus.has(String(req.query.status || '').toUpperCase())
    ? String(req.query.status).toUpperCase()
    : null;
  const from = req.query.from ? new Date(String(req.query.from)) : null;
  const to = req.query.to ? new Date(String(req.query.to)) : null;
  if (
    !Number.isSafeInteger(offset) ||
    (req.query.from && (!from || Number.isNaN(from.getTime()))) ||
    (req.query.to && (!to || Number.isNaN(to.getTime())))
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Bộ lọc lịch sử không hợp lệ.');
  }
  try {
    const result = await truyVan(
      `SELECT id, loai, trang_thai, ung_dung, phuong_thuc_xac_thuc,
              loai_thiet_bi, he_dieu_hanh, trinh_duyet, user_agent,
              ip_bam, muc_rui_ro, ma_loi, request_id, tao_luc, phien_id
       FROM su_kien_bao_mat
       WHERE nguoi_dung_id = $1
         AND ($2::varchar IS NULL OR trang_thai = $2)
         AND ($3::timestamptz IS NULL OR tao_luc >= $3)
         AND ($4::timestamptz IS NULL OR tao_luc <= $4)
       ORDER BY tao_luc DESC, id DESC
       LIMIT $5 OFFSET $6`,
      [req.nguoiDung.id, status, from, to, limit + 1, offset],
    );
    const hasMore = result.rows.length > limit;
    res.json({
      items: result.rows.slice(0, limit),
      hasMore,
      page,
      limit,
    });
  } catch (error) {
    console.error('Could not load login history:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể tải lịch sử đăng nhập lúc này.');
  }
});

router.get('/lich-su-dang-nhap/:eventId', xacThuc, async (req, res) => {
  const eventId = Number.parseInt(req.params.eventId, 10);
  if (!Number.isSafeInteger(eventId) || eventId <= 0) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã sự kiện không hợp lệ.');
  }
  try {
    const result = await truyVan(
      `SELECT id, loai, trang_thai, ung_dung, phuong_thuc_xac_thuc,
              loai_thiet_bi, he_dieu_hanh, trinh_duyet, user_agent,
              ip_bam, muc_rui_ro, ma_loi, request_id, tao_luc, phien_id
       FROM su_kien_bao_mat
       WHERE id = $1 AND nguoi_dung_id = $2`,
      [eventId, req.nguoiDung.id],
    );
    if (!result.rows[0]) {
      return guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy sự kiện.');
    }
    res.json(result.rows[0]);
  } catch (error) {
    console.error('Could not load login event:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể tải chi tiết sự kiện lúc này.');
  }
});

router.delete('/phien-dang-nhap/:sessionId', xacThuc, async (req, res) => {
  const sessionId = String(req.params.sessionId || '');
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(sessionId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã phiên không hợp lệ.');
  }
  try {
    const result = await truyVan(
      `WITH thu_hoi AS (
         UPDATE phien_dang_nhap
         SET thu_hoi_luc = NOW(), ly_do_thu_hoi = 'THU_HOI_TU_XA'
         WHERE id = $1 AND nguoi_dung_id = $2
           AND thu_hoi_luc IS NULL
         RETURNING id, nguoi_dung_id, ung_dung, ip_bam
       ),
       ghi_su_kien AS (
         INSERT INTO su_kien_bao_mat
           (nguoi_dung_id, phien_id, loai, trang_thai, ung_dung, ip_bam)
         SELECT nguoi_dung_id, id, 'THU_HOI_PHIEN', 'THONG_TIN', ung_dung, ip_bam
         FROM thu_hoi
         RETURNING id
       )
       SELECT id FROM thu_hoi`,
      [sessionId, req.nguoiDung.id],
    );
    if (!result.rows[0]) {
      return guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy phiên thuộc tài khoản của bạn.');
    }
    dongCacPhien([sessionId]);
    res.json({ daThuHoi: true, sessionId });
  } catch (error) {
    console.error('Could not revoke login session:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể thu hồi phiên lúc này.');
  }
});

router.get('/canh-bao-bao-mat', xacThuc, async (req, res) => {
  try {
    const result = await truyVan(
      `SELECT id, su_kien_id, loai, muc_do, trang_thai, ly_do, tao_luc, xu_ly_luc
       FROM canh_bao_bao_mat
       WHERE nguoi_dung_id = $1
       ORDER BY tao_luc DESC, id DESC
       LIMIT 50`,
      [req.nguoiDung.id],
    );
    res.json({ items: result.rows });
  } catch (error) {
    console.error('Could not load security alerts:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể tải cảnh báo bảo mật lúc này.');
  }
});

router.post('/canh-bao-bao-mat/:alertId/:action', xacThuc, async (req, res) => {
  const alertId = Number.parseInt(req.params.alertId, 10);
  const action = req.params.action;
  const allowedAction = action === 'xac-nhan'
    ? 'DA_XAC_NHAN'
    : action === 'bao-cao'
      ? 'BAO_CAO_KHONG_PHAI_TOI'
      : null;
  if (!Number.isSafeInteger(alertId) || alertId <= 0 || !allowedAction) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Yêu cầu cảnh báo không hợp lệ.');
  }
  try {
    const result = await truyVan(
      `UPDATE canh_bao_bao_mat
       SET trang_thai = $1, xu_ly_luc = NOW(), xu_ly_boi = 'NGUOI_DUNG'
       WHERE id = $2 AND nguoi_dung_id = $3
       RETURNING id, trang_thai`,
      [allowedAction, alertId, req.nguoiDung.id],
    );
    if (!result.rows[0]) {
      return guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy cảnh báo.');
    }
    if (allowedAction === 'BAO_CAO_KHONG_PHAI_TOI') {
      const revoked = await truyVan(
        `WITH thu_hoi AS (
           UPDATE phien_dang_nhap
           SET thu_hoi_luc = NOW(), ly_do_thu_hoi = 'CANH_BAO_KHONG_PHAI_TOI'
           WHERE nguoi_dung_id = $1
             AND id <> $2::uuid
             AND thu_hoi_luc IS NULL
           RETURNING id, nguoi_dung_id, ung_dung, ip_bam
         ),
         ghi_su_kien AS (
           INSERT INTO su_kien_bao_mat
             (nguoi_dung_id, phien_id, loai, trang_thai, ung_dung, ip_bam)
           SELECT nguoi_dung_id, id, 'THU_HOI_PHIEN', 'THONG_TIN', ung_dung, ip_bam
           FROM thu_hoi
           RETURNING id
         )
         SELECT id FROM thu_hoi`,
        [req.nguoiDung.id, req.nguoiDung.sid || crypto.randomUUID()],
      );
      dongCacPhien(revoked.rows.map((row) => row.id));
    }
    res.json(result.rows[0]);
  } catch (error) {
    console.error('Could not update security alert:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể cập nhật cảnh báo lúc này.');
  }
});

router.post('/dang-xuat-khac', xacThuc, async (req, res) => {
  try {
    const result = await truyVan(
      `WITH cap_nhat_tai_khoan AS (
         UPDATE nguoi_dung
         SET auth_version = auth_version + 1
         WHERE id = $1
         RETURNING id, auth_version
       ),
       thu_hoi AS (
         UPDATE phien_dang_nhap
         SET thu_hoi_luc = NOW(), ly_do_thu_hoi = 'DANG_XUAT_KHAC'
         WHERE nguoi_dung_id = $1 AND thu_hoi_luc IS NULL
         RETURNING id, nguoi_dung_id, ung_dung, ip_bam
       ),
       ghi_su_kien AS (
         INSERT INTO su_kien_bao_mat
           (nguoi_dung_id, phien_id, loai, ung_dung, ip_bam)
         SELECT nguoi_dung_id, id, 'THU_HOI_PHIEN', ung_dung, ip_bam
         FROM thu_hoi
         RETURNING id
       )
       SELECT id, auth_version,
              (SELECT count(*) FROM thu_hoi)::int AS so_phien_thu_hoi
       FROM cap_nhat_tai_khoan`,
      [req.nguoiDung.id],
    );
    if (result.rows.length === 0) {
      return guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy tài khoản.');
    }
    dongPhienNguoiDung(req.nguoiDung.id);
    res.json({
      thongBao: 'Đã đăng xuất tất cả thiết bị. Vui lòng đăng nhập lại.',
      canDangNhapLai: true,
      soPhienThuHoi: result.rows[0].so_phien_thu_hoi,
    });
  } catch (error) {
    console.error('Could not revoke other login sessions:', {
      code: error?.code ?? null,
      name: error?.name ?? 'Error',
    });
    guiLoiTuException(res, error, 'Không thể đăng xuất các thiết bị khác lúc này.');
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
    const updated = await truyVan(
      `WITH doi_mat_khau AS (
         UPDATE nguoi_dung
         SET mat_khau_hash = $1, auth_version = auth_version + 1
         WHERE id = $2
         RETURNING id
       ),
       thu_hoi AS (
         UPDATE phien_dang_nhap
         SET thu_hoi_luc = NOW(), ly_do_thu_hoi = 'DOI_MAT_KHAU'
         WHERE nguoi_dung_id = $2 AND thu_hoi_luc IS NULL
         RETURNING id, nguoi_dung_id, ung_dung, ip_bam
       ),
       ghi_su_kien AS (
         INSERT INTO su_kien_bao_mat (nguoi_dung_id, loai)
         SELECT id, 'DOI_MAT_KHAU' FROM doi_mat_khau
         RETURNING id
       )
       SELECT id AS nguoi_dung_id,
              COALESCE(
                (SELECT array_agg(id) FROM thu_hoi),
                ARRAY[]::uuid[]
              ) AS phien_ids
       FROM doi_mat_khau`,
      [hash, req.nguoiDung.id],
    );
    if (updated.rows.length === 0) {
      return res.status(404).json({ loi: 'Không tìm thấy tài khoản' });
    }
    dongCacPhien(updated.rows[0].phien_ids || []);
    dongPhienNguoiDung(req.nguoiDung.id);
    res.json({ thongBao: 'Đã đổi mật khẩu. Vui lòng đăng nhập lại.', canDangNhapLai: true });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể đổi mật khẩu' });
  }
});

module.exports = router;
