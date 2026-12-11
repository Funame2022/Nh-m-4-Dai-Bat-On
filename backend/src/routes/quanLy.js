const express = require('express');
const bcrypt = require('bcryptjs');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const {
  LoiKhoLuuTru,
  khoLuuTruBaoMau,
  khoLuuTruTaiXe,
} = require('../khoLuuTru');
const { taoThongBaoPhanCongTuyen } = require('../thongBao');

const router = express.Router();
router.use(xacThuc, choPhep('QUAN_LY'));

const COT_TAI_LIEU_TAI_XE = Object.freeze({
  anh_chan_dung: 'anh_chan_dung_path',
  cccd_truoc: 'cccd_truoc_path',
  cccd_sau: 'cccd_sau_path',
  gplx_truoc: 'gplx_truoc_path',
  gplx_sau: 'gplx_sau_path',
});
const COT_TAI_LIEU_BAO_MAU = Object.freeze({
  anh_chan_dung: 'anh_chan_dung_path',
  cccd_truoc: 'cccd_truoc_path',
  cccd_sau: 'cccd_sau_path',
  chung_chi_so_cuu: 'chung_chi_so_cuu_path',
});
const CAC_COT_TAI_LIEU = Object.values(COT_TAI_LIEU_TAI_XE);
const MIME_ANH = new Set(['image/jpeg', 'image/png', 'image/webp']);

function boDuongDanTaiLieu(hoSo) {
  const duLieu = { ...hoSo };
  for (const cot of CAC_COT_TAI_LIEU) delete duLieu[cot];
  return duLieu;
}

function ngayHopLe(giaTri) {
  if (giaTri == null || giaTri === '') return true;
  if (typeof giaTri !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(giaTri)) {
    return false;
  }
  const ngay = new Date(`${giaTri}T00:00:00.000Z`);
  return Number.isFinite(ngay.getTime()) && ngay.toISOString().slice(0, 10) === giaTri;
}

function chuanHoaHoSoTaiXe(body = {}) {
  const email = typeof body.email === 'string' ? body.email.trim() : null;
  const hoTen = typeof body.hoTen === 'string' ? body.hoTen.trim() : '';
  const soGplx = typeof body.soGplx === 'string' ? body.soGplx.trim() : '';
  const trangThai = body.trangThai || 'DANG_HOAT_DONG';
  const maCccd = typeof body.maCccd === 'string' ? body.maCccd.trim() : '';
  const nguoiLienHe = typeof body.nguoiLienHeKhanCap === 'string'
    ? body.nguoiLienHeKhanCap.trim()
    : '';
  const sdtLienHe = typeof body.sdtLienHeKhanCap === 'string'
    ? body.sdtLienHeKhanCap.trim()
    : '';
  const cacNgay = [
    body.hanGplx,
    body.ngayVaoLam,
    body.ngayCapCccd,
    body.hanCccd,
    body.ngayCapGplx,
  ];

  if (body.email != null &&
      (typeof body.email !== 'string' || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))) {
    return { loi: 'Email không hợp lệ.' };
  }
  if (!hoTen || hoTen.length > 120) return { loi: 'Họ tên không hợp lệ.' };
  if (!soGplx || soGplx.length > 50) return { loi: 'Số GPLX không hợp lệ.' };
  if (!['DANG_HOAT_DONG', 'NGUNG_HOAT_DONG'].includes(trangThai)) {
    return { loi: 'Trạng thái tài xế không hợp lệ.' };
  }
  if (maCccd && !/^(?:\d{9}|\d{12})$/.test(maCccd)) {
    return { loi: 'Số CCCD phải gồm 9 hoặc 12 chữ số.' };
  }
  if (nguoiLienHe.length > 120 || sdtLienHe.length > 20) {
    return { loi: 'Thông tin liên hệ khẩn cấp không hợp lệ.' };
  }
  if (Boolean(nguoiLienHe) !== Boolean(sdtLienHe)) {
    return { loi: 'Vui lòng nhập đủ tên và số điện thoại liên hệ khẩn cấp.' };
  }
  if (cacNgay.some((ngay) => !ngayHopLe(ngay))) {
    return { loi: 'Ngày trong hồ sơ không hợp lệ.' };
  }

  const hangGplx = typeof body.hangGplx === 'string' ? body.hangGplx.trim() : '';
  if (hangGplx.length > 30) return { loi: 'Hạng GPLX không hợp lệ.' };

  return {
    duLieu: {
      email,
      hoTen,
      sdt: typeof body.sdt === 'string' && body.sdt.trim()
        ? body.sdt.trim()
        : null,
      soGplx,
      hanGplx: body.hanGplx || null,
      ngayVaoLam: body.ngayVaoLam || null,
      trangThai,
      maCccd: maCccd || null,
      ngayCapCccd: body.ngayCapCccd || null,
      hanCccd: body.hanCccd || null,
      hangGplx: hangGplx || null,
      ngayCapGplx: body.ngayCapGplx || null,
      nguoiLienHeKhanCap: nguoiLienHe || null,
      sdtLienHeKhanCap: sdtLienHe || null,
    },
  };
}

function chuanHoaHoSoBaoMau(body = {}) {
  const email = typeof body.email === 'string' ? body.email.trim() : '';
  const hoTen = typeof body.hoTen === 'string' ? body.hoTen.trim() : '';
  const sdt = typeof body.sdt === 'string' ? body.sdt.trim() : '';
  const nguoiLienHe = typeof body.nguoiLienHeKhanCap === 'string'
    ? body.nguoiLienHeKhanCap.trim()
    : '';
  const sdtLienHe = typeof body.sdtLienHeKhanCap === 'string'
    ? body.sdtLienHeKhanCap.trim()
    : '';
  const chungChi = typeof body.chungChiSoCuu === 'string'
    ? body.chungChiSoCuu.trim()
    : '';
  const maCccd = typeof body.maCccd === 'string' ? body.maCccd.trim() : '';
  const ngayVaoLam = body.ngayVaoLam || null;
  const hanChungChi = body.hanChungChiSoCuu || null;
  const ngayCapCccd = body.ngayCapCccd || null;
  const hanCccd = body.hanCccd || null;
  const trangThai = body.trangThai || 'DANG_HOAT_DONG';

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return { loi: 'Email không hợp lệ.' };
  }
  if (!hoTen || hoTen.length > 120) return { loi: 'Họ tên không hợp lệ.' };
  if (sdt.length > 20 || nguoiLienHe.length > 120 || sdtLienHe.length > 20) {
    return { loi: 'Thông tin liên hệ không hợp lệ.' };
  }
  if (Boolean(nguoiLienHe) !== Boolean(sdtLienHe)) {
    return { loi: 'Vui lòng nhập đủ tên và số điện thoại liên hệ khẩn cấp.' };
  }
  if (chungChi.length > 150) return { loi: 'Thông tin chứng chỉ sơ cứu không hợp lệ.' };
  if (maCccd && !/^(?:[0-9]{9}|[0-9]{12})$/.test(maCccd)) {
    return { loi: 'Số CCCD phải gồm 9 hoặc 12 chữ số.' };
  }
  if (
    !ngayHopLe(ngayVaoLam) ||
    !ngayHopLe(hanChungChi) ||
    !ngayHopLe(ngayCapCccd) ||
    !ngayHopLe(hanCccd)
  ) {
    return { loi: 'Ngày trong hồ sơ không hợp lệ.' };
  }
  if (!['DANG_HOAT_DONG', 'NGUNG_HOAT_DONG'].includes(trangThai)) {
    return { loi: 'Trạng thái bảo mẫu không hợp lệ.' };
  }
  return {
    duLieu: {
      email,
      hoTen,
      sdt: sdt || null,
      ngayVaoLam,
      trangThai,
      nguoiLienHe: nguoiLienHe || null,
      sdtLienHe: sdtLienHe || null,
      chungChi: chungChi || null,
      hanChungChi,
      maCccd: maCccd || null,
      ngayCapCccd,
      hanCccd,
    },
  };
}

function laAnhHopLe(noiDung, mimeType) {
  if (!Buffer.isBuffer(noiDung) || noiDung.length === 0 || !MIME_ANH.has(mimeType)) {
    return false;
  }
  if (mimeType === 'image/jpeg') {
    return noiDung.length >= 3 &&
      noiDung[0] === 0xff && noiDung[1] === 0xd8 && noiDung[2] === 0xff;
  }
  if (mimeType === 'image/png') {
    return noiDung.length >= 8 &&
      noiDung.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
  }
  return noiDung.length >= 12 &&
    noiDung.toString('ascii', 0, 4) === 'RIFF' &&
    noiDung.toString('ascii', 8, 12) === 'WEBP';
}

function loiKho(res, error) {
  const status = error instanceof LoiKhoLuuTru ? error.statusCode : 500;
  return res.status(status).json({
    loi: error instanceof LoiKhoLuuTru
      ? error.message
      : 'Không thể hoàn tất thao tác hồ sơ tài xế.',
  });
}

function loiKhoBaoMau(res, error) {
  const status = error instanceof LoiKhoLuuTru ? error.statusCode : 500;
  return res.status(status).json({
    loi: error instanceof LoiKhoLuuTru
      ? error.message
      : 'Không thể hoàn tất thao tác tài liệu bảo mẫu.',
  });
}

const DS_CHIEU = ['DON_SANG', 'TRA_CHIEU'];
const CHIEU_TUONG_THICH = {
  DON_SANG: 'DON',
  TRA_CHIEU: 'TRA',
};

function laLoiRangBuocChieu(error) {
  return (
    error?.code === '23514' &&
    /dang_ky_tuyen_chieu_check/.test(error.message || '')
  );
}

async function luuDangKyTuyen(hocSinhId, tuyenId, diemDungId, chieu) {
  const capNhat = await truyVan(`
    UPDATE dang_ky_tuyen
    SET tuyen_id = $2, diem_dung_id = $3
    WHERE hoc_sinh_id = $1 AND chieu = $4
    RETURNING *
  `, [hocSinhId, tuyenId, diemDungId, chieu]);
  if (capNhat.rows[0]) return capNhat.rows[0];

  const chen = await truyVan(`
    INSERT INTO dang_ky_tuyen (hoc_sinh_id, tuyen_id, diem_dung_id, chieu)
    VALUES ($1, $2, $3, $4)
    RETURNING *
  `, [hocSinhId, tuyenId, diemDungId, chieu]);
  return chen.rows[0];
}

function laIdDuong(giaTri) {
  if (typeof giaTri !== 'string' || !/^[1-9]\d*$/.test(giaTri)) return false;
  const so = Number(giaTri);
  return Number.isSafeInteger(so) && so <= 2147483647;
}

function laSoNguyenDuong(giaTri) {
  if (typeof giaTri !== 'number' && typeof giaTri !== 'string') return false;
  if (typeof giaTri === 'string' && !/^[1-9]\d*$/.test(giaTri)) return false;
  const so = Number(giaTri);
  return Number.isSafeInteger(so) && so >= 1 && so <= 2147483647;
}

function laToaDo(giaTri, nhoNhat, lonNhat) {
  if (typeof giaTri !== 'number' && typeof giaTri !== 'string') return false;
  if (typeof giaTri === 'string' && giaTri.trim() === '') return false;
  const so = Number(giaTri);
  return Number.isFinite(so) && so >= nhoNhat && so <= lonNhat;
}

function laGioHopLe(giaTri) {
  return typeof giaTri === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(giaTri);
}

async function ganThuTuDiemDung(client, tuyenId, danhSachIds, thuTuCaoNhat) {
  if (danhSachIds.length === 0) return;
  if (thuTuCaoNhat + danhSachIds.length > 2147483647) {
    const loi = new Error('Không thể sắp xếp điểm dừng do vượt giới hạn thứ tự.');
    loi.trangThai = 409;
    throw loi;
  }

  for (let index = 0; index < danhSachIds.length; index += 1) {
    await client.query(
      'UPDATE diem_dung SET thu_tu = $1 WHERE id = $2 AND tuyen_id = $3',
      [thuTuCaoNhat + index + 1, danhSachIds[index], tuyenId],
    );
  }
  for (let index = 0; index < danhSachIds.length; index += 1) {
    await client.query(
      'UPDATE diem_dung SET thu_tu = $1 WHERE id = $2 AND tuyen_id = $3',
      [index + 1, danhSachIds[index], tuyenId],
    );
  }
}

// ================= 1. QUẢN LÝ TÀI XẾ & BẢO MẪU =================
router.get('/tai-xe', async (req, res) => {
  const kq = await truyVan(`
    SELECT tx.id, tx.nguoi_dung_id, nd.ho_ten, nd.email, nd.sdt,
      tx.so_gplx, tx.han_gplx, tx.ngay_vao_lam, tx.trang_thai,
      tx.hang_gplx,
      tx.anh_chan_dung_path,
      tx.ma_cccd IS NOT NULL AS co_cccd,
      ((tx.anh_chan_dung_path IS NOT NULL)::int
        + (tx.cccd_truoc_path IS NOT NULL)::int
        + (tx.cccd_sau_path IS NOT NULL)::int
        + (tx.gplx_truoc_path IS NOT NULL)::int
        + (tx.gplx_sau_path IS NOT NULL)::int) AS so_anh_ho_so,
      tx.ngay_cap_gplx
    FROM tai_xe tx
    JOIN nguoi_dung nd ON tx.nguoi_dung_id = nd.id
    ORDER BY tx.id DESC
  `);
  try {
    const danhSach = await Promise.all(kq.rows.map(async (taiXe) => {
      const { anh_chan_dung_path: path, ...hoSo } = taiXe;
      return {
        ...hoSo,
        tai_lieu_urls: path
          ? { anh_chan_dung: await khoLuuTruTaiXe.taoUrlKy(path) }
          : {},
      };
    }));
    res.json(danhSach);
  } catch (error) {
    return loiKho(res, error);
  }
});

router.get('/tai-xe/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã tài xế không hợp lệ.' });
  }
  try {
    const kq = await truyVan(`
      SELECT tx.*, nd.ho_ten, nd.email, nd.sdt
      FROM tai_xe tx
      JOIN nguoi_dung nd ON tx.nguoi_dung_id = nd.id
      WHERE tx.id = $1
    `, [req.params.id]);
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài xế.' });

    const taiLieuUrls = {};
    for (const [loai, cot] of Object.entries(COT_TAI_LIEU_TAI_XE)) {
      const path = kq.rows[0][cot];
      if (path) taiLieuUrls[loai] = await khoLuuTruTaiXe.taoUrlKy(path);
    }
    res.json({
      ...boDuongDanTaiLieu(kq.rows[0]),
      tai_lieu_urls: taiLieuUrls,
    });
  } catch (error) {
    return loiKho(res, error);
  }
});

router.post('/tai-xe', async (req, res) => {
  try {
    const { email, matKhau } = req.body || {};
    if (typeof email !== 'string' || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())) {
      return res.status(400).json({ loi: 'Email không hợp lệ.' });
    }
    if (typeof matKhau !== 'string' || matKhau.length < 6) {
      return res.status(400).json({ loi: 'Mật khẩu phải có ít nhất 6 ký tự.' });
    }
    const { duLieu, loi } = chuanHoaHoSoTaiXe(req.body);
    if (loi) return res.status(400).json({ loi });
    const hash = await bcrypt.hash(matKhau, 10);
    const kq = await trongGiaoDich(async (client) => {
      const nd = await client.query(
        `INSERT INTO nguoi_dung (email, mat_khau_hash, ho_ten, sdt, vai_tro)
         VALUES ($1, $2, $3, $4, 'TAI_XE') RETURNING id, email, ho_ten, sdt`,
        [email.trim(), hash, duLieu.hoTen, duLieu.sdt]
      );
      const tx = await client.query(
        `INSERT INTO tai_xe (
          nguoi_dung_id, so_gplx, han_gplx, ngay_vao_lam, trang_thai,
          ma_cccd, ngay_cap_cccd, han_cccd, hang_gplx, ngay_cap_gplx,
          nguoi_lien_he_khan_cap, sdt_lien_he_khan_cap
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
        RETURNING *`,
        [
          nd.rows[0].id, duLieu.soGplx, duLieu.hanGplx, duLieu.ngayVaoLam,
          duLieu.trangThai, duLieu.maCccd, duLieu.ngayCapCccd, duLieu.hanCccd,
          duLieu.hangGplx, duLieu.ngayCapGplx, duLieu.nguoiLienHeKhanCap,
          duLieu.sdtLienHeKhanCap,
        ]
      );
      return {
        ...boDuongDanTaiLieu(tx.rows[0]),
        ...nd.rows[0],
        id: tx.rows[0].id,
        nguoi_dung_id: nd.rows[0].id,
      };
    });
    res.status(201).json(kq);
  } catch (e) {
    res.status(400).json({ loi: e.message });
  }
});

router.put('/tai-xe/:id', async (req, res) => {
  try {
    if (!laIdDuong(req.params.id)) {
      return res.status(400).json({ loi: 'Mã tài xế không hợp lệ.' });
    }
    const { duLieu, loi } = chuanHoaHoSoTaiXe(req.body);
    if (loi) return res.status(400).json({ loi });
    const kq = await trongGiaoDich(async (client) => {
      const tx = await client.query(
        `UPDATE tai_xe SET
          so_gplx = $1, han_gplx = $2, ngay_vao_lam = $3, trang_thai = $4,
          ma_cccd = $5, ngay_cap_cccd = $6, han_cccd = $7, hang_gplx = $8,
          ngay_cap_gplx = $9, nguoi_lien_he_khan_cap = $10,
          sdt_lien_he_khan_cap = $11
         WHERE id = $12 RETURNING *`,
        [
          duLieu.soGplx, duLieu.hanGplx, duLieu.ngayVaoLam, duLieu.trangThai,
          duLieu.maCccd, duLieu.ngayCapCccd, duLieu.hanCccd, duLieu.hangGplx,
          duLieu.ngayCapGplx, duLieu.nguoiLienHeKhanCap,
          duLieu.sdtLienHeKhanCap, req.params.id,
        ]
      );
      if (!tx.rows[0]) {
        const error = new Error('Không tìm thấy tài xế.');
        error.statusCode = 404;
        throw error;
      }
      const nguoiDung = await client.query(
        `UPDATE nguoi_dung SET email = COALESCE($1, email), ho_ten = $2, sdt = $3
         WHERE id = $4 RETURNING email, ho_ten, sdt`,
        [duLieu.email, duLieu.hoTen, duLieu.sdt, tx.rows[0].nguoi_dung_id]
      );
      return boDuongDanTaiLieu({
        ...tx.rows[0],
        ...nguoiDung.rows[0],
      });
    });
    res.json(kq);
  } catch (e) {
    if (e.code === '23505' && e.constraint === 'nguoi_dung_email_key') {
      return res.status(409).json({ loi: 'Email này đã được tài khoản khác sử dụng.' });
    }
    res.status(e.statusCode || 400).json({ loi: e.message });
  }
});

router.get('/tai-xe/:id/tai-lieu/:loai', async (req, res) => {
  if (!laIdDuong(req.params.id) || !COT_TAI_LIEU_TAI_XE[req.params.loai]) {
    return res.status(400).json({ loi: 'Loại tài liệu hoặc mã tài xế không hợp lệ.' });
  }
  try {
    const cot = COT_TAI_LIEU_TAI_XE[req.params.loai];
    const kq = await truyVan(`SELECT ${cot} AS path FROM tai_xe WHERE id = $1`, [req.params.id]);
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài xế.' });
    if (!kq.rows[0].path) return res.status(404).json({ loi: 'Tài liệu chưa được tải lên.' });
    res.json({ url: await khoLuuTruTaiXe.taoUrlKy(kq.rows[0].path) });
  } catch (error) {
    return loiKho(res, error);
  }
});

router.post(
  '/tai-xe/:id/tai-lieu/:loai',
  express.raw({ type: [...MIME_ANH], limit: '5mb' }),
  async (req, res) => {
    if (!laIdDuong(req.params.id) || !COT_TAI_LIEU_TAI_XE[req.params.loai]) {
      return res.status(400).json({ loi: 'Loại tài liệu hoặc mã tài xế không hợp lệ.' });
    }
    const mimeType = (req.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
    if (!laAnhHopLe(req.body, mimeType)) {
      return res.status(400).json({ loi: 'Tệp phải là ảnh JPEG, PNG hoặc WebP hợp lệ.' });
    }

    try {
      const cot = COT_TAI_LIEU_TAI_XE[req.params.loai];
      const hienTai = await truyVan(`SELECT ${cot} AS path FROM tai_xe WHERE id = $1`, [req.params.id]);
      if (!hienTai.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài xế.' });

      const pathMoi = await khoLuuTruTaiXe.taiLen({
        taiXeId: req.params.id,
        loai: req.params.loai,
        noiDung: req.body,
        mimeType,
      });
      try {
        await truyVan(`UPDATE tai_xe SET ${cot} = $1 WHERE id = $2`, [pathMoi, req.params.id]);
      } catch (error) {
        await khoLuuTruTaiXe.xoa(pathMoi).catch(() => {});
        throw error;
      }
      if (hienTai.rows[0].path) {
        await khoLuuTruTaiXe.xoa(hienTai.rows[0].path).catch(() => {});
      }
      res.json({ url: await khoLuuTruTaiXe.taoUrlKy(pathMoi) });
    } catch (error) {
      return loiKho(res, error);
    }
  },
);

router.delete('/tai-xe/:id/tai-lieu/:loai', async (req, res) => {
  if (!laIdDuong(req.params.id) || !COT_TAI_LIEU_TAI_XE[req.params.loai]) {
    return res.status(400).json({ loi: 'Loại tài liệu hoặc mã tài xế không hợp lệ.' });
  }
  try {
    const cot = COT_TAI_LIEU_TAI_XE[req.params.loai];
    const hienTai = await truyVan(`SELECT ${cot} AS path FROM tai_xe WHERE id = $1`, [req.params.id]);
    if (!hienTai.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài xế.' });
    if (hienTai.rows[0].path) {
      await truyVan(`UPDATE tai_xe SET ${cot} = NULL WHERE id = $1`, [req.params.id]);
      try {
        await khoLuuTruTaiXe.xoa(hienTai.rows[0].path);
      } catch (error) {
        await truyVan(`UPDATE tai_xe SET ${cot} = $1 WHERE id = $2`, [
          hienTai.rows[0].path,
          req.params.id,
        ]).catch(() => {});
        throw error;
      }
    }
    res.json({ thongBao: 'Đã xóa ảnh tài liệu.' });
  } catch (error) {
    return loiKho(res, error);
  }
});

router.delete('/tai-xe/:id', async (req, res) => {
  try {
    if (!laIdDuong(req.params.id)) {
      return res.status(400).json({ loi: 'Mã tài xế không hợp lệ.' });
    }
    const tx = await truyVan(`
      SELECT nguoi_dung_id, anh_chan_dung_path, cccd_truoc_path, cccd_sau_path,
        gplx_truoc_path, gplx_sau_path
      FROM tai_xe WHERE id = $1
    `, [req.params.id]);
    if (!tx.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tài xế' });
    await trongGiaoDich(async (client) => {
      await client.query('DELETE FROM tai_xe WHERE id = $1', [req.params.id]);
      await client.query('DELETE FROM nguoi_dung WHERE id = $1', [tx.rows[0].nguoi_dung_id]);
    });
    await Promise.all(Object.values(COT_TAI_LIEU_TAI_XE)
      .map((cot) => tx.rows[0][cot])
      .filter(Boolean)
      .map((path) => khoLuuTruTaiXe.xoa(path).catch(() => {})));
    res.json({ thongBao: 'Đã xóa tài xế' });
  } catch (e) {
    res.status(e.statusCode || 400).json({
      loi: e instanceof LoiKhoLuuTru
        ? e.message
        : 'Không thể xóa tài xế.',
    });
  }
});

function duLieuBaoMauAnToan(hoSo, taiLieuUrls) {
  const duLieu = { ...hoSo, tai_lieu_urls: taiLieuUrls };
  for (const cot of Object.values(COT_TAI_LIEU_BAO_MAU)) delete duLieu[cot];
  return duLieu;
}

async function taoTaiLieuUrlsBaoMau(hoSo, chiAnhChanDung = false) {
  const taiLieuUrls = {};
  for (const [loai, cot] of Object.entries(COT_TAI_LIEU_BAO_MAU)) {
    if (chiAnhChanDung && loai !== 'anh_chan_dung') continue;
    if (hoSo[cot]) taiLieuUrls[loai] = await khoLuuTruBaoMau.taoUrlKy(hoSo[cot]);
  }
  return taiLieuUrls;
}

router.get('/bao-mau', async (req, res) => {
  try {
    const kq = await truyVan(`
      SELECT bm.id, bm.nguoi_dung_id, nd.ho_ten, nd.email, nd.sdt,
        bm.ngay_vao_lam, bm.trang_thai, bm.nguoi_lien_he_khan_cap,
        bm.sdt_lien_he_khan_cap, bm.chung_chi_so_cuu, bm.han_chung_chi_so_cuu,
        bm.anh_chan_dung_path,
        ((bm.anh_chan_dung_path IS NOT NULL)::int
          + (bm.cccd_truoc_path IS NOT NULL)::int
          + (bm.cccd_sau_path IS NOT NULL)::int
          + (bm.chung_chi_so_cuu_path IS NOT NULL)::int) AS so_anh_ho_so
      FROM bao_mau bm
      JOIN nguoi_dung nd ON bm.nguoi_dung_id = nd.id
      ORDER BY bm.id DESC
    `);
    const danhSach = await Promise.all(kq.rows.map(async (hoSo) => {
      const taiLieuUrls = await taoTaiLieuUrlsBaoMau(hoSo, true);
      return duLieuBaoMauAnToan(hoSo, taiLieuUrls);
    }));
    res.json(danhSach);
  } catch (error) {
    return loiKhoBaoMau(res, error);
  }
});

router.get('/bao-mau/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã bảo mẫu không hợp lệ.' });
  }
  try {
    const kq = await truyVan(`
      SELECT bm.*, nd.ho_ten, nd.email, nd.sdt
      FROM bao_mau bm
      JOIN nguoi_dung nd ON bm.nguoi_dung_id = nd.id
      WHERE bm.id = $1
    `, [req.params.id]);
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu.' });
    const taiLieuUrls = await taoTaiLieuUrlsBaoMau(kq.rows[0]);
    return res.json(duLieuBaoMauAnToan(kq.rows[0], taiLieuUrls));
  } catch (error) {
    return loiKhoBaoMau(res, error);
  }
});

router.post('/bao-mau', async (req, res) => {
  const matKhau = req.body?.matKhau;
  if (typeof matKhau !== 'string' || matKhau.length < 6) {
    return res.status(400).json({ loi: 'Mật khẩu phải có ít nhất 6 ký tự.' });
  }
  const { duLieu, loi } = chuanHoaHoSoBaoMau(req.body);
  if (loi) return res.status(400).json({ loi });

  try {
    const hash = await bcrypt.hash(matKhau, 10);
    const hoSo = await trongGiaoDich(async (client) => {
      const nguoiDung = await client.query(
        `INSERT INTO nguoi_dung (email, mat_khau_hash, ho_ten, sdt, vai_tro)
         VALUES ($1, $2, $3, $4, 'BAO_MAU') RETURNING id, email, ho_ten, sdt`,
        [duLieu.email, hash, duLieu.hoTen, duLieu.sdt],
      );
      const baoMau = await client.query(
        `INSERT INTO bao_mau (
          nguoi_dung_id, ngay_vao_lam, trang_thai, nguoi_lien_he_khan_cap,
          sdt_lien_he_khan_cap, chung_chi_so_cuu, han_chung_chi_so_cuu,
          ma_cccd, ngay_cap_cccd, han_cccd
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) RETURNING *`,
        [
          nguoiDung.rows[0].id,
          duLieu.ngayVaoLam,
          duLieu.trangThai,
          duLieu.nguoiLienHe,
          duLieu.sdtLienHe,
          duLieu.chungChi,
          duLieu.hanChungChi,
          duLieu.maCccd,
          duLieu.ngayCapCccd,
          duLieu.hanCccd,
        ],
      );
      return duLieuBaoMauAnToan(
        { ...baoMau.rows[0], ...nguoiDung.rows[0] },
        {},
      );
    });
    return res.status(201).json(hoSo);
  } catch (error) {
    if (error.code === '23505' && error.constraint === 'nguoi_dung_email_key') {
      return res.status(409).json({ loi: 'Email này đã được tài khoản khác sử dụng.' });
    }
    return res.status(400).json({ loi: error.message });
  }
});

router.put('/bao-mau/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã bảo mẫu không hợp lệ.' });
  }
  const { duLieu, loi } = chuanHoaHoSoBaoMau(req.body);
  if (loi) return res.status(400).json({ loi });

  try {
    const hoSo = await trongGiaoDich(async (client) => {
      const capNhat = await client.query(
        `UPDATE bao_mau SET ngay_vao_lam = $1, trang_thai = $2,
          nguoi_lien_he_khan_cap = $3, sdt_lien_he_khan_cap = $4,
          chung_chi_so_cuu = $5, han_chung_chi_so_cuu = $6,
          ma_cccd = $7, ngay_cap_cccd = $8, han_cccd = $9
         WHERE id = $10 RETURNING *`,
        [
          duLieu.ngayVaoLam,
          duLieu.trangThai,
          duLieu.nguoiLienHe,
          duLieu.sdtLienHe,
          duLieu.chungChi,
          duLieu.hanChungChi,
          duLieu.maCccd,
          duLieu.ngayCapCccd,
          duLieu.hanCccd,
          req.params.id,
        ],
      );
      if (!capNhat.rows[0]) return null;
      const nguoiDung = await client.query(
        `UPDATE nguoi_dung SET email = $1, ho_ten = $2, sdt = $3
         WHERE id = $4 RETURNING email, ho_ten, sdt`,
        [duLieu.email, duLieu.hoTen, duLieu.sdt, capNhat.rows[0].nguoi_dung_id],
      );
      return duLieuBaoMauAnToan(
        { ...capNhat.rows[0], ...nguoiDung.rows[0] },
        {},
      );
    });
    if (!hoSo) return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu.' });
    return res.json(hoSo);
  } catch (error) {
    if (error.code === '23505' && error.constraint === 'nguoi_dung_email_key') {
      return res.status(409).json({ loi: 'Email này đã được tài khoản khác sử dụng.' });
    }
    return res.status(400).json({ loi: error.message });
  }
});

router.get('/bao-mau/:id/tai-lieu/:loai', async (req, res) => {
  if (!laIdDuong(req.params.id) || !COT_TAI_LIEU_BAO_MAU[req.params.loai]) {
    return res.status(400).json({ loi: 'Loại tài liệu hoặc mã bảo mẫu không hợp lệ.' });
  }
  try {
    const cot = COT_TAI_LIEU_BAO_MAU[req.params.loai];
    const kq = await truyVan(
      `SELECT ${cot} AS path FROM bao_mau WHERE id = $1`,
      [req.params.id],
    );
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu.' });
    if (!kq.rows[0].path) return res.status(404).json({ loi: 'Tài liệu chưa được tải lên.' });
    return res.json({ url: await khoLuuTruBaoMau.taoUrlKy(kq.rows[0].path) });
  } catch (error) {
    return loiKhoBaoMau(res, error);
  }
});

router.post(
  '/bao-mau/:id/tai-lieu/:loai',
  express.raw({ type: [...MIME_ANH], limit: '5mb' }),
  async (req, res) => {
    if (!laIdDuong(req.params.id) || !COT_TAI_LIEU_BAO_MAU[req.params.loai]) {
      return res.status(400).json({ loi: 'Loại tài liệu hoặc mã bảo mẫu không hợp lệ.' });
    }
    const mimeType = (req.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
    if (!laAnhHopLe(req.body, mimeType)) {
      return res.status(400).json({ loi: 'Tệp phải là ảnh JPEG, PNG hoặc WebP hợp lệ.' });
    }

    try {
      const cot = COT_TAI_LIEU_BAO_MAU[req.params.loai];
      const hienTai = await truyVan(
        `SELECT ${cot} AS path FROM bao_mau WHERE id = $1`,
        [req.params.id],
      );
      if (!hienTai.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu.' });

      const pathMoi = await khoLuuTruBaoMau.taiLenBaoMau({
        baoMauId: req.params.id,
        loai: req.params.loai,
        noiDung: req.body,
        mimeType,
      });
      let capNhat;
      try {
        capNhat = await truyVan(
          `UPDATE bao_mau SET ${cot} = $1 WHERE id = $2 RETURNING id`,
          [pathMoi, req.params.id],
        );
      } catch (error) {
        await khoLuuTruBaoMau.xoa(pathMoi).catch(() => {});
        throw error;
      }
      if (!capNhat.rows[0]) {
        await khoLuuTruBaoMau.xoa(pathMoi).catch(() => {});
        return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu.' });
      }
      if (hienTai.rows[0].path) {
        await khoLuuTruBaoMau.xoa(hienTai.rows[0].path).catch(() => {});
      }
      return res.json({ url: await khoLuuTruBaoMau.taoUrlKy(pathMoi) });
    } catch (error) {
      return loiKhoBaoMau(res, error);
    }
  },
);

router.delete('/bao-mau/:id/tai-lieu/:loai', async (req, res) => {
  if (!laIdDuong(req.params.id) || !COT_TAI_LIEU_BAO_MAU[req.params.loai]) {
    return res.status(400).json({ loi: 'Loại tài liệu hoặc mã bảo mẫu không hợp lệ.' });
  }
  try {
    const cot = COT_TAI_LIEU_BAO_MAU[req.params.loai];
    const hienTai = await truyVan(
      `SELECT ${cot} AS path FROM bao_mau WHERE id = $1`,
      [req.params.id],
    );
    if (!hienTai.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu.' });
    const pathHienTai = hienTai.rows[0].path;
    if (pathHienTai) {
      await truyVan(
        `UPDATE bao_mau SET ${cot} = NULL WHERE id = $1`,
        [req.params.id],
      );
      try {
        await khoLuuTruBaoMau.xoa(pathHienTai);
      } catch (error) {
        await truyVan(
          `UPDATE bao_mau SET ${cot} = $1 WHERE id = $2`,
          [pathHienTai, req.params.id],
        ).catch(() => {});
        throw error;
      }
    }
    return res.json({ thongBao: 'Đã xóa ảnh tài liệu.' });
  } catch (error) {
    return loiKhoBaoMau(res, error);
  }
});

// ================= 2. QUẢN LÝ XE (CRUD ĐẦY ĐỦ) =================
router.get('/xe', async (req, res) => {
  const kq = await truyVan('SELECT * FROM xe ORDER BY id DESC');
  res.json(kq.rows);
});

router.post('/xe', async (req, res) => {
  try {
    const { bienSo, sucChua, hanDangKiem } = req.body;
    const kq = await truyVan(
      'INSERT INTO xe (bien_so, suc_chua, han_dang_kiem) VALUES ($1, $2, $3) RETURNING *',
      [bienSo, sucChua, hanDangKiem]
    );
    res.status(201).json(kq.rows[0]);
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

router.put('/xe/:id', async (req, res) => {
  try {
    const { bienSo, sucChua, hanDangKiem } = req.body;
    const kq = await truyVan(
      'UPDATE xe SET bien_so = $1, suc_chua = $2, han_dang_kiem = $3 WHERE id = $4 RETURNING *',
      [bienSo, sucChua, hanDangKiem, req.params.id]
    );
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy xe' });
    res.json(kq.rows[0]);
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

router.delete('/xe/:id', async (req, res) => {
  try {
    await truyVan('DELETE FROM xe WHERE id = $1', [req.params.id]);
    res.json({ thongBao: 'Đã xóa xe' });
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

// ================= 3. QUẢN LÝ TUYẾN & ĐIỂM DỪNG =================
router.get('/tuyen', async (req, res) => {
  const kq = await truyVan(`
    SELECT t.*, x.bien_so, nd_tx.ho_ten AS ten_tai_xe, nd_bm.ho_ten AS ten_bao_mau
    FROM tuyen t
    JOIN xe x ON t.xe_id = x.id
    JOIN tai_xe tx ON t.tai_xe_id = tx.id
    JOIN nguoi_dung nd_tx ON tx.nguoi_dung_id = nd_tx.id
    LEFT JOIN bao_mau bm ON t.bao_mau_id = bm.id
    LEFT JOIN nguoi_dung nd_bm ON bm.nguoi_dung_id = nd_bm.id
    ORDER BY t.id DESC
  `);
  res.json(kq.rows);
});

router.get('/tuyen/:id/diem-dung', async (req, res) => {
  const kq = await truyVan('SELECT * FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu ASC', [req.params.id]);
  res.json(kq.rows);
});

async function kiemTraTaiXeHoatDong(client, taiXeId) {
  const kq = await client.query(
    'SELECT trang_thai FROM tai_xe WHERE id = $1 FOR SHARE',
    [taiXeId],
  );
  if (!kq.rows[0]) {
    const error = new Error('Không tìm thấy tài xế.');
    error.statusCode = 404;
    throw error;
  }
  if (kq.rows[0].trang_thai !== 'DANG_HOAT_DONG') {
    const error = new Error('Không thể phân công tài xế đã ngừng hoạt động.');
    error.statusCode = 400;
    throw error;
  }
}

async function kiemTraBaoMauHoatDong(client, baoMauId) {
  if (baoMauId == null) return;
  const kq = await client.query(
    'SELECT trang_thai FROM bao_mau WHERE id = $1 FOR SHARE',
    [baoMauId],
  );
  if (!kq.rows[0]) {
    const error = new Error('Không tìm thấy bảo mẫu.');
    error.statusCode = 404;
    throw error;
  }
  if (kq.rows[0].trang_thai !== 'DANG_HOAT_DONG') {
    const error = new Error('Không thể phân công bảo mẫu đã ngừng hoạt động.');
    error.statusCode = 400;
    throw error;
  }
}

router.post('/tuyen', async (req, res) => {
  try {
    const { tenTuyen, xeId, taiXeId, baoMauId, danhSachDiemDung } = req.body;
    if (!laSoNguyenDuong(taiXeId)) {
      return res.status(400).json({ loi: 'Mã tài xế không hợp lệ.' });
    }
    if (baoMauId != null && !laSoNguyenDuong(baoMauId)) {
      return res.status(400).json({ loi: 'Mã bảo mẫu không hợp lệ.' });
    }
    const tuyen = await trongGiaoDich(async (client) => {
      await kiemTraTaiXeHoatDong(client, taiXeId);
      await kiemTraBaoMauHoatDong(client, baoMauId);
      const r = await client.query(
        'INSERT INTO tuyen (ten_tuyen, xe_id, tai_xe_id, bao_mau_id) VALUES ($1, $2, $3, $4) RETURNING *',
        [tenTuyen, xeId, taiXeId, baoMauId || null]
      );
      if (Array.isArray(danhSachDiemDung)) {
        for (const dd of danhSachDiemDung) {
          await client.query(
            'INSERT INTO diem_dung (tuyen_id, thu_tu, ten, vi_do, kinh_do, gio_du_kien) VALUES ($1, $2, $3, $4, $5, $6)',
            [r.rows[0].id, dd.thuTu, dd.ten, dd.viDo, dd.kinhDo, dd.gioDuKien]
          );
        }
      }
      await taoThongBaoPhanCongTuyen(client, { tuyenId: r.rows[0].id });
      return r.rows[0];
    });
    res.status(201).json(tuyen);
  } catch (e) {
    res.status(e.statusCode || 400).json({ loi: e.message });
  }
});

router.put('/tuyen/:id', async (req, res) => {
  try {
    const { tenTuyen, xeId, taiXeId, baoMauId = null } = req.body;
    if (!laIdDuong(req.params.id) ||
        !laSoNguyenDuong(taiXeId) ||
        (baoMauId != null && !laSoNguyenDuong(baoMauId))) {
      return res.status(400).json({ loi: 'Mã tuyến, tài xế hoặc bảo mẫu không hợp lệ.' });
    }
    const kq = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        'SELECT tai_xe_id, bao_mau_id FROM tuyen WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!hienTai.rows[0]) {
        const error = new Error('Không tìm thấy tuyến.');
        error.statusCode = 404;
        throw error;
      }
      if (Number(hienTai.rows[0].tai_xe_id) !== Number(taiXeId)) {
        await kiemTraTaiXeHoatDong(client, taiXeId);
      }
      if (Number(hienTai.rows[0].bao_mau_id) !== Number(baoMauId)) {
        await kiemTraBaoMauHoatDong(client, baoMauId);
      }
      const capNhat = await client.query(
        'UPDATE tuyen SET ten_tuyen = $1, xe_id = $2, tai_xe_id = $3, bao_mau_id = $4 WHERE id = $5 RETURNING *',
        [tenTuyen, xeId, taiXeId, baoMauId || null, req.params.id],
      );
      if (
        Number(hienTai.rows[0].tai_xe_id) !== Number(taiXeId) ||
        Number(hienTai.rows[0].bao_mau_id) !== Number(baoMauId)
      ) {
        await taoThongBaoPhanCongTuyen(client, { tuyenId: req.params.id });
      }
      return capNhat.rows[0];
    });
    res.json(kq);
  } catch (e) {
    res.status(e.statusCode || 400).json({ loi: e.message });
  }
});

router.put('/tuyen/:tuyenId/diem-dung/:diemDungId', async (req, res) => {
  const { tuyenId, diemDungId } = req.params;
  if (!laIdDuong(tuyenId) || !laIdDuong(diemDungId)) {
    return res.status(400).json({ loi: 'Ma tuyen hoac diem dung khong hop le' });
  }

  const body = req.body || {};
  const { thuTu, ten, viDo, kinhDo, gioDuKien } = body;
  const coGioDuKien = Object.prototype.hasOwnProperty.call(body, 'gioDuKien');

  if (!laSoNguyenDuong(thuTu)) {
    return res.status(400).json({ loi: 'thuTu phai la so nguyen duong' });
  }
  if (typeof ten !== 'string' || ten.trim() === '') {
    return res.status(400).json({ loi: 'ten khong duoc de trong' });
  }
  if (!laToaDo(viDo, -90, 90)) {
    return res.status(400).json({ loi: 'viDo phai nam trong khoang -90 den 90' });
  }
  if (!laToaDo(kinhDo, -180, 180)) {
    return res.status(400).json({ loi: 'kinhDo phai nam trong khoang -180 den 180' });
  }
  if (!coGioDuKien || (gioDuKien !== null && !laGioHopLe(gioDuKien))) {
    return res.status(400).json({ loi: 'gioDuKien phai la null hoac dinh dang HH:mm' });
  }

  const soTuyenId = Number(tuyenId);
  const soDiemDungId = Number(diemDungId);
  const soThuTu = Number(thuTu);
  const tenDiemDung = ten.trim();
  const soViDo = Number(viDo);
  const soKinhDo = Number(kinhDo);

  try {
    const kq = await trongGiaoDich(async (client) => {
      const tuyen = await client.query('SELECT id FROM tuyen WHERE id = $1 FOR UPDATE', [soTuyenId]);
      if (!tuyen.rows[0]) {
        const loi = new Error('Khong tim thay tuyen');
        loi.trangThai = 404;
        throw loi;
      }

      const diemDung = await client.query(
        'SELECT id FROM diem_dung WHERE id = $1 AND tuyen_id = $2',
        [soDiemDungId, soTuyenId]
      );
      if (!diemDung.rows[0]) {
        const loi = new Error('Khong tim thay diem dung trong tuyen');
        loi.trangThai = 404;
        throw loi;
      }

      const trungThuTu = await client.query(
        'SELECT id FROM diem_dung WHERE tuyen_id = $1 AND thu_tu = $2 AND id <> $3',
        [soTuyenId, soThuTu, soDiemDungId]
      );
      if (trungThuTu.rows[0]) {
        const loi = new Error('Thu tu diem dung da ton tai trong tuyen');
        loi.trangThai = 409;
        throw loi;
      }

      const capNhat = await client.query(
        `UPDATE diem_dung
         SET thu_tu = $1, ten = $2, vi_do = $3, kinh_do = $4, gio_du_kien = $5
         WHERE id = $6 AND tuyen_id = $7
         RETURNING *`,
        [soThuTu, tenDiemDung, soViDo, soKinhDo, gioDuKien, soDiemDungId, soTuyenId]
      );
      return capNhat.rows[0];
    });
    res.json(kq);
  } catch (e) {
    res.status(e.trangThai || 400).json({ loi: e.message });
  }
});

router.put('/tuyen/:tuyenId/diem-dung-thu-tu', async (req, res) => {
  const { tuyenId } = req.params;
  const danhSachNhap = req.body?.danhSachIds;
  if (
    !laIdDuong(tuyenId) ||
    !Array.isArray(danhSachNhap) ||
    danhSachNhap.length === 0 ||
    danhSachNhap.some((id) => !laSoNguyenDuong(id)) ||
    new Set(danhSachNhap.map(Number)).size !== danhSachNhap.length
  ) {
    return res.status(400).json({ loi: 'Danh sách điểm dừng không hợp lệ.' });
  }

  const soTuyenId = Number(tuyenId);
  const danhSachIds = danhSachNhap.map(Number);
  try {
    const diemDungSapXep = await trongGiaoDich(async (client) => {
      const tuyen = await client.query(
        'SELECT id FROM tuyen WHERE id = $1 FOR UPDATE',
        [soTuyenId],
      );
      if (!tuyen.rows[0]) {
        const loi = new Error('Không tìm thấy tuyến.');
        loi.trangThai = 404;
        throw loi;
      }

      const hienTai = await client.query(
        'SELECT id, thu_tu FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu, id FOR UPDATE',
        [soTuyenId],
      );
      const idsHienTai = hienTai.rows.map((diem) => Number(diem.id));
      if (
        idsHienTai.length !== danhSachIds.length ||
        danhSachIds.some((id) => !idsHienTai.includes(id))
      ) {
        const loi = new Error('Danh sách điểm dừng đã thay đổi. Hãy tải lại tuyến.');
        loi.trangThai = 409;
        throw loi;
      }

      const thuTuCaoNhat = hienTai.rows.reduce(
        (caoNhat, diem) => Math.max(caoNhat, Number(diem.thu_tu)),
        0,
      );
      await ganThuTuDiemDung(
        client,
        soTuyenId,
        danhSachIds,
        thuTuCaoNhat,
      );
      const ketQua = await client.query(
        'SELECT * FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu, id',
        [soTuyenId],
      );
      return ketQua.rows;
    });
    res.json(diemDungSapXep);
  } catch (e) {
    res.status(e.trangThai || 400).json({ loi: e.message });
  }
});

router.post('/tuyen/:tuyenId/diem-dung', async (req, res) => {
  const { tuyenId } = req.params;
  if (!laIdDuong(tuyenId)) {
    return res.status(400).json({ loi: 'Ma tuyen khong hop le' });
  }

  const body = req.body || {};
  const { thuTu, ten, viDo, kinhDo, gioDuKien } = body;

  if (!laSoNguyenDuong(thuTu)) {
    return res.status(400).json({ loi: 'thuTu phai la so nguyen duong' });
  }
  if (typeof ten !== 'string' || ten.trim() === '') {
    return res.status(400).json({ loi: 'ten khong duoc de trong' });
  }
  if (!laToaDo(viDo, -90, 90)) {
    return res.status(400).json({ loi: 'viDo phai nam trong khoang -90 den 90' });
  }
  if (!laToaDo(kinhDo, -180, 180)) {
    return res.status(400).json({ loi: 'kinhDo phai nam trong khoang -180 den 180' });
  }
  if (gioDuKien !== null && gioDuKien !== undefined && !laGioHopLe(gioDuKien)) {
    return res.status(400).json({ loi: 'gioDuKien phai la null hoac dinh dang HH:mm' });
  }

  const soTuyenId = Number(tuyenId);
  const soThuTu = Number(thuTu);
  const tenDiemDung = ten.trim();
  const soViDo = Number(viDo);
  const soKinhDo = Number(kinhDo);
  const gio = gioDuKien ?? null;

  try {
    const kq = await trongGiaoDich(async (client) => {
      const tuyen = await client.query(
        'SELECT id FROM tuyen WHERE id = $1 FOR UPDATE',
        [soTuyenId],
      );
      if (!tuyen.rows[0]) {
        const loi = new Error('Khong tim thay tuyen');
        loi.trangThai = 404;
        throw loi;
      }

      const trungThuTu = await client.query(
        'SELECT id FROM diem_dung WHERE tuyen_id = $1 AND thu_tu = $2',
        [soTuyenId, soThuTu],
      );
      if (trungThuTu.rows[0]) {
        const loi = new Error('Thu tu diem dung da ton tai trong tuyen');
        loi.trangThai = 409;
        throw loi;
      }

      const chen = await client.query(
        `INSERT INTO diem_dung (tuyen_id, thu_tu, ten, vi_do, kinh_do, gio_du_kien)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING *`,
        [soTuyenId, soThuTu, tenDiemDung, soViDo, soKinhDo, gio],
      );
      return chen.rows[0];
    });
    res.status(201).json(kq);
  } catch (e) {
    res.status(e.trangThai || 400).json({ loi: e.message });
  }
});

router.delete('/tuyen/:tuyenId/diem-dung/:diemDungId', async (req, res) => {
  const { tuyenId, diemDungId } = req.params;
  if (!laIdDuong(tuyenId) || !laIdDuong(diemDungId)) {
    return res.status(400).json({ loi: 'Mã tuyến hoặc điểm dừng không hợp lệ.' });
  }

  const soTuyenId = Number(tuyenId);
  const soDiemDungId = Number(diemDungId);
  try {
    await trongGiaoDich(async (client) => {
      const tuyen = await client.query(
        'SELECT id FROM tuyen WHERE id = $1 FOR UPDATE',
        [soTuyenId],
      );
      if (!tuyen.rows[0]) {
        const loi = new Error('Không tìm thấy tuyến.');
        loi.trangThai = 404;
        throw loi;
      }

      const diemDung = await client.query(
        'SELECT id FROM diem_dung WHERE id = $1 AND tuyen_id = $2 FOR UPDATE',
        [soDiemDungId, soTuyenId],
      );
      if (!diemDung.rows[0]) {
        const loi = new Error('Không tìm thấy điểm dừng trong tuyến.');
        loi.trangThai = 404;
        throw loi;
      }

      const thamChieu = await client.query(
        `SELECT
          EXISTS(SELECT 1 FROM dang_ky_tuyen WHERE diem_dung_id = $1) AS co_dang_ky,
          EXISTS(SELECT 1 FROM diem_danh WHERE diem_dung_id = $1) AS co_diem_danh`,
        [soDiemDungId],
      );
      if (
        thamChieu.rows[0].co_dang_ky ||
        thamChieu.rows[0].co_diem_danh
      ) {
        const loi = new Error(
          'Không thể xóa điểm dừng đang được dùng trong đăng ký hoặc điểm danh.',
        );
        loi.trangThai = 409;
        throw loi;
      }

      await client.query(
        'DELETE FROM diem_dung WHERE id = $1 AND tuyen_id = $2',
        [soDiemDungId, soTuyenId],
      );
      const conLai = await client.query(
        'SELECT id, thu_tu FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu, id FOR UPDATE',
        [soTuyenId],
      );
      const thuTuCaoNhat = conLai.rows.reduce(
        (caoNhat, diem) => Math.max(caoNhat, Number(diem.thu_tu)),
        0,
      );
      await ganThuTuDiemDung(
        client,
        soTuyenId,
        conLai.rows.map((diem) => Number(diem.id)),
        thuTuCaoNhat,
      );
    });
    res.json({ thongBao: 'Đã xóa điểm dừng.' });
  } catch (e) {
    if (e.code === '23503') {
      return res.status(409).json({
        loi: 'Không thể xóa điểm dừng đang được đăng ký hoặc điểm danh.',
      });
    }
    res.status(e.trangThai || 400).json({ loi: e.message });
  }
});

router.delete('/tuyen/:id', async (req, res) => {
  try {
    const ketQua = await trongGiaoDich(async (client) => {
      const tuyen = await client.query(
        'SELECT id FROM tuyen WHERE id = $1 FOR UPDATE',
        [req.params.id]
      );
      if (!tuyen.rows[0]) {
        const loi = new Error('Không tìm thấy tuyến');
        loi.trangThai = 404;
        throw loi;
      }

      const thamChieu = await client.query(`
        SELECT
          EXISTS(SELECT 1 FROM chuyen_di WHERE tuyen_id = $1) AS co_chuyen_di,
          EXISTS(SELECT 1 FROM dang_ky_tuyen WHERE tuyen_id = $1) AS co_dang_ky
      `, [req.params.id]);
      if (thamChieu.rows[0].co_chuyen_di || thamChieu.rows[0].co_dang_ky) {
        const loi = new Error(
          'Không thể xóa tuyến vì vẫn còn chuyến đi hoặc học sinh đã đăng ký. ' +
          'Vui lòng xử lý dữ liệu liên quan trước.'
        );
        loi.trangThai = 409;
        throw loi;
      }

      await client.query(
        'DELETE FROM diem_dung WHERE tuyen_id = $1',
        [req.params.id]
      );
      await client.query(
        'DELETE FROM tuyen WHERE id = $1',
        [req.params.id]
      );
      return { thongBao: 'Đã xóa tuyến' };
    });

    res.json(ketQua);
  } catch (e) { res.status(e.trangThai || 400).json({ loi: e.message }); }
});

// ================= 4. HỌC SINH, CHUYẾN ĐI & GIÁM SÁT =================
router.get('/hoc-sinh', async (req, res) => {
  const kq = await truyVan(`
    SELECT hs.*, l.ten_lop, tr.ten AS ten_truong
    FROM hoc_sinh hs
    JOIN lop l ON hs.lop_id = l.id
    JOIN truong tr ON l.truong_id = tr.id
    ORDER BY hs.id DESC
  `);
  res.json(kq.rows);
});

router.post('/hoc-sinh', async (req, res) => {
  try {
    const { maHs, hoTen, lopId, anhUrl } = req.body;
    const kq = await truyVan(
      'INSERT INTO hoc_sinh (ma_hs, ho_ten, lop_id, anh_url) VALUES ($1, $2, $3, $4) RETURNING *',
      [maHs, hoTen, lopId, anhUrl || null]
    );
    res.status(201).json(kq.rows[0]);
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

router.get('/dang-ky-tuyen', async (req, res) => {
  const { hocSinhId, tuyenId, chieu } = req.query;
  if (hocSinhId !== undefined && !laIdDuong(hocSinhId)) {
    return res.status(400).json({ loi: 'hocSinhId khong hop le' });
  }
  if (tuyenId !== undefined && !laIdDuong(tuyenId)) {
    return res.status(400).json({ loi: 'tuyenId khong hop le' });
  }
  if (chieu !== undefined && !DS_CHIEU.includes(chieu)) {
    return res.status(400).json({ loi: 'chieu khong hop le' });
  }

  const dieuKien = [];
  const thamSo = [];
  if (hocSinhId !== undefined) {
    thamSo.push(Number(hocSinhId));
    dieuKien.push(`dk.hoc_sinh_id = $${thamSo.length}`);
  }
  if (tuyenId !== undefined) {
    thamSo.push(Number(tuyenId));
    dieuKien.push(`dk.tuyen_id = $${thamSo.length}`);
  }
  if (chieu !== undefined) {
    thamSo.push(chieu);
    dieuKien.push(`dk.chieu = $${thamSo.length}`);
  }

  try {
    const kq = await truyVan(`
      SELECT dk.hoc_sinh_id, dk.tuyen_id, dk.diem_dung_id, dk.chieu,
        hs.ma_hs, hs.ho_ten, hs.anh_url,
        l.ten_lop, tr.ten AS ten_truong,
        t.ten_tuyen,
        dd.ten AS ten_diem_dung, dd.thu_tu AS thu_tu_diem_dung, dd.gio_du_kien
      FROM dang_ky_tuyen dk
      JOIN hoc_sinh hs ON dk.hoc_sinh_id = hs.id
      JOIN lop l ON hs.lop_id = l.id
      JOIN truong tr ON l.truong_id = tr.id
      JOIN tuyen t ON dk.tuyen_id = t.id
      JOIN diem_dung dd ON dk.diem_dung_id = dd.id
      ${dieuKien.length ? `WHERE ${dieuKien.join(' AND ')}` : ''}
      ORDER BY dk.hoc_sinh_id ASC, dk.chieu ASC
    `, thamSo);
    res.json(kq.rows);
  } catch (e) {
    res.status(500).json({ loi: e.message });
  }
});

router.post('/dang-ky-tuyen', async (req, res) => {
  try {
    const { hocSinhId, tuyenId, diemDungId, chieu } = req.body || {};
    if (
      !laSoNguyenDuong(hocSinhId) ||
      !laSoNguyenDuong(tuyenId) ||
      !laSoNguyenDuong(diemDungId) ||
      !DS_CHIEU.includes(chieu)
    ) {
      return res.status(400).json({ loi: 'Thông tin phân công học sinh không hợp lệ' });
    }

    let banGhi;
    try {
      banGhi = await luuDangKyTuyen(hocSinhId, tuyenId, diemDungId, chieu);
    } catch (error) {
      if (!laLoiRangBuocChieu(error)) throw error;
      banGhi = await luuDangKyTuyen(
        hocSinhId,
        tuyenId,
        diemDungId,
        CHIEU_TUONG_THICH[chieu],
      );
    }
    res.status(201).json(banGhi);
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

router.delete('/dang-ky-tuyen/:hocSinhId/:tuyenId/:chieu', async (req, res) => {
  const { hocSinhId, tuyenId, chieu } = req.params;
  if (
    !laIdDuong(hocSinhId) ||
    !laIdDuong(tuyenId) ||
    (!DS_CHIEU.includes(chieu) &&
      !Object.values(CHIEU_TUONG_THICH).includes(chieu))
  ) {
    return res.status(400).json({ loi: 'Thông tin đăng ký không hợp lệ.' });
  }

  try {
    const kq = await truyVan(
      `DELETE FROM dang_ky_tuyen
       WHERE hoc_sinh_id = $1 AND tuyen_id = $2 AND chieu = $3
       RETURNING hoc_sinh_id`,
      [Number(hocSinhId), Number(tuyenId), chieu],
    );
    if (!kq.rows[0]) {
      return res.status(404).json({ loi: 'Không tìm thấy đăng ký tuyến.' });
    }
    res.json({ thongBao: 'Đã xóa đăng ký tuyến.' });
  } catch (e) {
    res.status(500).json({ loi: e.message });
  }
});

router.post('/chuyen-di', async (req, res) => {
  try {
    const { tuyenId, ngay, chieu } = req.body;
    const kq = await truyVan(`
      INSERT INTO chuyen_di (tuyen_id, ngay, chieu, trang_thai)
      VALUES ($1, COALESCE($2::date, CURRENT_DATE), $3, 'CHUA_CHAY')
      RETURNING *
    `, [tuyenId, ngay || null, chieu || 'DON_SANG']);
    res.status(201).json(kq.rows[0]);
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

router.get('/giam-sat', async (req, res) => {
  const chuyen = await truyVan(`
    SELECT cd.*, t.ten_tuyen, x.bien_so,
      vt.vi_do, vt.kinh_do, vt.thoi_diem AS vi_tri_cap_nhat_luc
    FROM chuyen_di cd
    JOIN tuyen t ON cd.tuyen_id = t.id
    JOIN xe x ON t.xe_id = x.id
    LEFT JOIN LATERAL (
      SELECT vi_do, kinh_do, thoi_diem
      FROM vi_tri_xe
      WHERE chuyen_di_id = cd.id
      ORDER BY thoi_diem DESC, id DESC
      LIMIT 1
    ) vt ON TRUE
    WHERE cd.ngay = CURRENT_DATE
    ORDER BY cd.id DESC
  `);
  res.json(chuyen.rows);
});

// ================= 5. BÁO CÁO THỐNG KÊ =================
router.get('/thong-ke', async (req, res) => {
  const ngay = req.query.ngay || null;
  const kq = await truyVan(`
    SELECT
      (SELECT COUNT(*)::int FROM xe) AS tong_xe,
      (SELECT COUNT(*)::int FROM tuyen) AS tong_tuyen,
      (SELECT COUNT(*)::int FROM hoc_sinh) AS tong_hoc_sinh,
      (SELECT COUNT(*)::int FROM chuyen_di WHERE ngay = COALESCE($1::date, CURRENT_DATE)) AS tong_chuyen_ngay,
      (SELECT COUNT(*)::int FROM chuyen_di WHERE ngay = COALESCE($1::date, CURRENT_DATE) AND trang_thai = 'HOAN_THANH') AS chuyen_hoan_thanh,
      (SELECT COUNT(*)::int FROM bao_nghi WHERE ngay = COALESCE($1::date, CURRENT_DATE)) AS so_bao_nghi,
      (SELECT COUNT(DISTINCT dd.hoc_sinh_id)::int FROM diem_danh dd
        JOIN chuyen_di cd ON dd.chuyen_di_id = cd.id
        WHERE cd.ngay = COALESCE($1::date, CURRENT_DATE) AND dd.su_kien = 'LEN_XE') AS so_da_len_xe
  `, [ngay]);
  res.json(kq.rows[0]);
});

module.exports = router;
