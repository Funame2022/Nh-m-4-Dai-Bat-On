const express = require('express');
const bcrypt = require('bcryptjs');
const { randomBytes } = require('node:crypto');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { tuyenCoNhanSuNghiPhep } = require('../nghiPhep');
const { SU_KIEN } = require('../thongBaoCatalog');
const { taoOutboxTuThongBaoCu, taoThongBaoHeThong } = require('../thongBaoHeThong');
const { baoThayDoiHopThu } = require('../hopThuRealtime');
const { guiLoi, guiLoiTuException } = require('../apiErrors');
const goongMaps = require('../goongMaps');
const { boSungToaDoDiemDung } = require('../diemDungToaDo');
const {
  dongPhienNguoiDung,
  phatSuKienAdmin,
} = require('../giamSatSocket');
const { xuLyQuyetDinh } = require('../routeApproval');
const {
  HANG_GPLX_HOP_LE,
  kiemTraTaiXeChoXe,
  laMoiTruongDemoDuocPhep,
} = require('../staffEligibility');

const router = express.Router();
router.use(xacThuc, choPhep('QUAN_LY'));

const DS_CHIEU = ['DON_SANG', 'TRA_CHIEU'];
const CHIEU_TUONG_THICH = {
  DON_SANG: 'DON',
  TRA_CHIEU: 'TRA',
};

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

function ganGioTheoChieu(diem, chieu = 'DON_SANG') {
  if (!diem) return diem;
  const chuanHoa = (value) => {
    if (typeof value !== 'string') return value ?? null;
    return /^\d{2}:\d{2}/.test(value) ? value.slice(0, 5) : value;
  };
  const legacy = chuanHoa(diem.gio_du_kien);
  const don = chuanHoa(diem.gio_du_kien_don_sang ?? legacy);
  const tra = chuanHoa(diem.gio_du_kien_tra_chieu ?? legacy);
  const laTra = chieu === 'TRA_CHIEU' || chieu === 'TRA';
  return {
    ...diem,
    gio_du_kien: laTra ? tra : don,
    gio_du_kien_don_sang: don,
    gio_du_kien_tra_chieu: tra,
  };
}

function docGioDiemDung(body, { batBuoc = false } = {}) {
  const has = (key) => Object.prototype.hasOwnProperty.call(body, key);
  const coDon = has('gioDuKienDonSang');
  const coTra = has('gioDuKienTraChieu');
  const coLegacy = has('gioDuKien');
  if (batBuoc && !coDon && !coTra && !coLegacy) {
    return { ok: false, loi: 'Cần nhập giờ dự kiến theo chiều' };
  }
  const hopLe = (value) => value === null || value === undefined || laGioHopLe(value);
  if (
    (coDon && !hopLe(body.gioDuKienDonSang)) ||
    (coTra && !hopLe(body.gioDuKienTraChieu)) ||
    (coLegacy && !hopLe(body.gioDuKien))
  ) {
    return { ok: false, loi: 'gioDuKien phai la null hoac dinh dang HH:mm' };
  }
  const legacyVal = coLegacy ? (body.gioDuKien ?? null) : undefined;
  const donVal = coDon
    ? (body.gioDuKienDonSang ?? null)
    : coLegacy
      ? legacyVal
      : undefined;
  const traVal = coTra
    ? (body.gioDuKienTraChieu ?? null)
    : coLegacy
      ? legacyVal
      : undefined;
  return {
    ok: true,
    legacyProvided: coLegacy || coDon || coTra,
    legacyVal: coLegacy
      ? legacyVal
      : coDon
        ? donVal
        : coTra
          ? traVal
          : undefined,
    donProvided: coDon || coLegacy,
    traProvided: coTra || coLegacy,
    donVal,
    traVal,
  };
}

function docPlaceId(body) {
  if (!body || typeof body !== 'object') return null;
  for (const key of ['placeId', 'goongPlaceId', 'goong_place_id']) {
    if (!Object.prototype.hasOwnProperty.call(body, key)) continue;
    const value = body[key];
    if (value !== undefined && value !== null && value !== '') return value;
  }
  return null;
}

function docDiaChi(body) {
  if (!body || typeof body !== 'object') return { ok: true, value: null };
  const raw = Object.prototype.hasOwnProperty.call(body, 'diaChi')
    ? body.diaChi
    : body.dia_chi;
  if (raw === undefined || raw === null) return { ok: true, value: null };
  if (typeof raw !== 'string') return { ok: false, loi: 'diaChi khong hop le' };
  const value = raw.trim();
  if (!value) return { ok: true, value: null };
  if (value.length > 1000) return { ok: false, loi: 'diaChi qua dai' };
  return { ok: true, value };
}

async function xacDinhViTriDiemDung(body) {
  const rawPlaceId = docPlaceId(body);
  if (rawPlaceId !== null && !goongMaps.laPlaceIdHopLe(rawPlaceId)) {
    return { loi: 'placeId khong hop le' };
  }
  const placeId = rawPlaceId !== null ? rawPlaceId.trim() : null;
  const diaChiKetQua = docDiaChi(body);
  if (!diaChiKetQua.ok) return { loi: diaChiKetQua.loi };
  let diaChi = diaChiKetQua.value;

  const coViDo = body?.viDo !== undefined && body?.viDo !== null && body?.viDo !== '';
  const coKinhDo = body?.kinhDo !== undefined && body?.kinhDo !== null && body?.kinhDo !== '';
  if (coViDo !== coKinhDo) {
    return { loi: 'Cần gửi đủ viDo và kinhDo' };
  }

  let viDo = null;
  let kinhDo = null;
  if (coViDo) {
    if (!laToaDo(body.viDo, -90, 90)) {
      return { loi: 'viDo phai nam trong khoang -90 den 90' };
    }
    if (!laToaDo(body.kinhDo, -180, 180)) {
      return { loi: 'kinhDo phai nam trong khoang -180 den 180' };
    }
    viDo = Number(body.viDo);
    kinhDo = Number(body.kinhDo);
  } else if (placeId) {
    const chiTiet = await goongMaps.layChiTietDiaDiem(placeId);
    viDo = chiTiet.viDo;
    kinhDo = chiTiet.kinhDo;
    if (!diaChi) diaChi = chiTiet.diaChi || null;
  } else {
    return { loi: 'Cần gửi tọa độ hoặc placeId' };
  }

  return { placeId, viDo, kinhDo, diaChi };
}

function laMatKhauHopLe(matKhau) {
  return (
    typeof matKhau === 'string' &&
    matKhau.length >= 8 &&
    Buffer.byteLength(matKhau, 'utf8') <= 72
  );
}

function chuanHoaEmail(email) {
  return typeof email === 'string' ? email.trim().toLowerCase() : '';
}

function chuanHoaSdt(sdt) {
  const giaTri = typeof sdt === 'string' ? sdt.trim() : '';
  return giaTri === '' ? null : giaTri;
}

// Mỗi ràng buộc duy nhất có thể là email hoặc số điện thoại; báo đúng trường
// bị trùng thay vì luôn quy về email.
function guiLoiTrungDuLieu(res, error) {
  if (
    error?.constraint === 'nguoi_dung_email_key' ||
    error?.constraint === 'nguoi_dung_email_ci_key'
  ) {
    return res.status(409).json({ loi: 'Email đã được sử dụng' });
  }
  if (error?.constraint === 'nguoi_dung_sdt_key') {
    return res.status(409).json({ loi: 'Số điện thoại đã được sử dụng' });
  }
  return res
    .status(409)
    .json({ loi: 'Email hoặc số điện thoại đã được sử dụng' });
}

function laViPhamLienKetHocSinh(error) {
  return (
    error?.code === '23505' &&
    error?.constraint === 'phu_huynh_hoc_sinh_hoc_sinh_id_key'
  );
}

function laNgayIsoHopLe(ngay) {
  if (typeof ngay !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(ngay)) {
    return false;
  }
  const parsed = new Date(`${ngay}T00:00:00.000Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === ngay;
}

function chuanHoaMangIdDuong(giaTri) {
  if (!Array.isArray(giaTri) || giaTri.some((id) => !laSoNguyenDuong(id))) {
    return null;
  }
  return [...new Set(giaTri.map(Number))];
}

async function hocSinhTonTai(client, danhSachId) {
  if (danhSachId.length === 0) return true;
  const kq = await client.query(
    'SELECT id FROM hoc_sinh WHERE id = ANY($1::int[])',
    [danhSachId],
  );
  const tonTai = new Set(kq.rows.map((row) => Number(row.id)));
  return danhSachId.every((id) => tonTai.has(id));
}

function loiKhongTimThay(ten) {
  const loi = new Error(`Không tìm thấy ${ten}`);
  loi.trangThai = 404;
  return loi;
}

async function nguoiNhanPhanCong(client, taiXeId, baoMauId) {
  const kq = await client.query(`
    SELECT
      CASE WHEN nd_tx.dang_hoat_dong THEN tx.nguoi_dung_id END AS tai_xe_nguoi_dung_id,
      CASE WHEN nd_bm.dang_hoat_dong THEN bm.nguoi_dung_id END AS bao_mau_nguoi_dung_id
    FROM tai_xe tx
    LEFT JOIN nguoi_dung nd_tx ON nd_tx.id = tx.nguoi_dung_id
    LEFT JOIN bao_mau bm ON bm.id = $2
    LEFT JOIN nguoi_dung nd_bm ON nd_bm.id = bm.nguoi_dung_id
    WHERE tx.id = $1
  `, [taiXeId, baoMauId ?? null]);
  const hang = kq.rows[0];
  if (!hang) return [];
  return [
    ...new Set(
      [hang.tai_xe_nguoi_dung_id, hang.bao_mau_nguoi_dung_id]
        .map(Number)
        .filter((id) => Number.isSafeInteger(id) && id > 0),
    ),
  ];
}

async function taoThongBaoPhanCong(
  client,
  { tuyenId, phienBan, loai, tenTuyen, nguoiNhanIds },
) {
  const tieuDe = loai === 'ASSIGNMENT_CREATED'
    ? 'Bạn được phân công tuyến mới'
    : 'Phân công tuyến đã thay đổi';
  const noiDung = loai === 'ASSIGNMENT_CREATED'
    ? `Bạn được phân công vào tuyến ${tenTuyen}.`
    : `Phân công của bạn trên tuyến ${tenTuyen} đã thay đổi.`;

  for (const nguoiNhanId of [...new Set(nguoiNhanIds)]) {
    const kq = await client.query(`
      INSERT INTO thong_bao_nhan_vien
        (nguoi_nhan_id, tuyen_id, loai_su_kien, tieu_de, noi_dung, khoa_chong_trung)
      VALUES ($1, $2, $3, $4, $5, $6)
      ON CONFLICT (khoa_chong_trung) DO NOTHING
      RETURNING id
    `, [
      nguoiNhanId,
      tuyenId,
      loai,
      tieuDe,
      noiDung,
      `${tuyenId}:${phienBan}:${nguoiNhanId}:${loai}`,
    ]);
    const daChen = kq.rows?.[0];
    if (daChen?.id) {
      baoThayDoiHopThu(client, [nguoiNhanId]);
      const caiDat = await client.query(`
        SELECT bat FROM thong_bao_cai_dat
        WHERE nguoi_dung_id = $1 AND loai_su_kien = $2
      `, [nguoiNhanId, loai]);
      if (caiDat.rows?.[0]?.bat === false) continue;
      await taoOutboxTuThongBaoCu(client, {
        loaiNguon: 'NHAN_VIEN',
        nguonId: daChen.id,
        nguoiNhanId,
        vaiTro: 'TAI_XE',
        loaiSuKien: loai,
        tieuDe,
        noiDung,
        duLieu: { manHinh: 'nhanVien', tuyenId },
        thongBaoHopThu: false,
      });
    }
  }
}

async function taiXeDangHoatDong(client, taiXeId) {
  const kq = await client.query(`
    SELECT 1
    FROM tai_xe tx
    JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
    WHERE tx.id = $1 AND nd.dang_hoat_dong = TRUE
  `, [taiXeId]);
  return kq.rows.length > 0;
}

async function baoMauDangHoatDong(client, baoMauId) {
  if (baoMauId == null) return true;
  const kq = await client.query(`
    SELECT 1
    FROM bao_mau bm
    JOIN nguoi_dung nd ON nd.id = bm.nguoi_dung_id
    WHERE bm.id = $1 AND nd.dang_hoat_dong = TRUE
  `, [baoMauId]);
  return kq.rows.length > 0;
}

function loiPhanCongKhongHoatDong() {
  const loi = new Error('Tài xế hoặc bảo mẫu được phân công không còn hoạt động');
  loi.trangThai = 409;
  return loi;
}

function loiTaiXeChuaDuDieuKien(lyDo) {
  const loi = new Error(
    `Không thể phân công tài xế: ${lyDo.join(' ')}`,
  );
  loi.trangThai = 409;
  return loi;
}

async function docTuyenVaNhanSu(db, tuyenId) {
  const kq = await db.query(`
    SELECT t.id, t.ten_tuyen, t.xe_id, x.bien_so, x.suc_chua,
      t.tai_xe_id, nd_tx.ho_ten AS ten_tai_xe,
      nd_tx.dang_hoat_dong AS tai_xe_hoat_dong,
      t.bao_mau_id, nd_bm.ho_ten AS ten_bao_mau,
      nd_bm.dang_hoat_dong AS bao_mau_hoat_dong
    FROM tuyen t
    JOIN xe x ON x.id = t.xe_id
    JOIN tai_xe tx ON tx.id = t.tai_xe_id
    JOIN nguoi_dung nd_tx ON nd_tx.id = tx.nguoi_dung_id
    LEFT JOIN bao_mau bm ON bm.id = t.bao_mau_id
    LEFT JOIN nguoi_dung nd_bm ON nd_bm.id = bm.nguoi_dung_id
    WHERE t.id = $1
  `, [tuyenId]);
  const tuyen = kq.rows[0];
  if (!tuyen) return null;
  const nhanSuHoatDong =
    tuyen.tai_xe_hoat_dong === true &&
    (tuyen.bao_mau_id == null || tuyen.bao_mau_hoat_dong === true);
  return { ...tuyen, nhan_su_hoat_dong: nhanSuHoatDong };
}

function docNgayChuyen(ngay) {
  if (ngay === undefined || ngay === null || ngay === '') return { ngay: null };
  if (!laNgayIsoHopLe(ngay)) {
    return { loi: 'Ngày phải theo định dạng YYYY-MM-DD hợp lệ.' };
  }
  return { ngay };
}

function docChieuChuyen(chieu) {
  if (chieu === undefined || chieu === null || chieu === '') {
    return { chieu: 'DON_SANG' };
  }
  if (!DS_CHIEU.includes(chieu)) {
    return { loi: 'Chiều phải là DON_SANG hoặc TRA_CHIEU.' };
  }
  return { chieu };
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
router.get('/demo-mode', async (req, res) => {
  const duocPhep = laMoiTruongDemoDuocPhep();
  if (!duocPhep) {
    return res.json({ duocPhep: false, cheDoDemo: false });
  }
  try {
    const result = await truyVan(`
      SELECT che_do_demo
      FROM buscare_demo_config
      WHERE id = 1
    `);
    if (!result.rows[0]) {
      return res.status(503).json({
        loi: 'Database demo chưa được khởi tạo cấu hình.',
      });
    }
    return res.json({ duocPhep: true, cheDoDemo: result.rows[0].che_do_demo === true });
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể đọc cài đặt demo.');
  }
});

router.put('/demo-mode', async (req, res) => {
  if (!laMoiTruongDemoDuocPhep()) {
    return res.status(403).json({
      loi: 'Công tắc demo chỉ được dùng trên backend và database demo riêng.',
    });
  }
  const cheDoDemo = req.body?.cheDoDemo;
  if (typeof cheDoDemo !== 'boolean') {
    return res.status(400).json({ loi: 'cheDoDemo phải là true hoặc false.' });
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const current = await client.query(`
        SELECT che_do_demo
        FROM buscare_demo_config
        WHERE id = 1
        FOR UPDATE
      `);
      if (!current.rows[0]) {
        const error = new Error('Database demo chưa được khởi tạo cấu hình.');
        error.trangThai = 503;
        throw error;
      }
      const previous = current.rows[0].che_do_demo === true;
      if (previous === cheDoDemo) {
        return { duocPhep: true, cheDoDemo, daThayDoi: false };
      }
      await client.query(`
        UPDATE buscare_demo_config
        SET che_do_demo = $1, cap_nhat_boi_id = $2, cap_nhat_luc = NOW()
        WHERE id = 1
      `, [cheDoDemo, req.nguoiDung.id]);
      await client.query(`
        INSERT INTO buscare_demo_config_audit (
          che_do_demo_cu, che_do_demo_moi, nguoi_thuc_hien_id
        ) VALUES ($1, $2, $3)
      `, [previous, cheDoDemo, req.nguoiDung.id]);
      return { duocPhep: true, cheDoDemo, daThayDoi: true };
    });
    return res.json(result);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể cập nhật chế độ demo.');
  }
});

router.get('/tai-xe', async (req, res) => {
  const kq = await truyVan(`
    SELECT tx.id, tx.nguoi_dung_id, nd.ho_ten, nd.email, nd.sdt, nd.dang_hoat_dong,
      tx.so_gplx, tx.han_gplx, tx.hang_gplx, tx.ngay_cap_gplx,
      tx.ma_cccd, tx.ngay_cap_cccd, tx.han_cccd, tx.ngay_sinh,
      tx.que_quan, tx.dia_chi_thuong_tru,
      tx.nguoi_lien_he_khan_cap, tx.sdt_lien_he_khan_cap,
      tx.trang_thai_ho_so, tx.ho_so_ly_do, tx.ho_so_phien_ban,
      tx.ho_so_can_duyet_hai_cap,
      tx.trang_thai_gplx, tx.gplx_xac_minh_luc, tx.gplx_ly_do_tu_choi,
      tx.han_ho_so,
      COALESCE((
        SELECT json_agg(json_build_object(
          'trang_thai', ls.trang_thai,
          'hang_gplx', ls.hang_gplx,
          'han_gplx', ls.han_gplx,
          'ghi_chu', ls.ghi_chu,
          'tao_luc', ls.tao_luc,
          'nguoi_thuc_hien', ndls.ho_ten
        ) ORDER BY ls.tao_luc DESC, ls.id DESC)
        FROM tai_xe_gplx_lich_su ls
        LEFT JOIN nguoi_dung ndls ON ndls.id = ls.nguoi_thuc_hien_id
        WHERE ls.tai_xe_id = tx.id
      ), '[]'::json) AS gplx_lich_su
    FROM tai_xe tx
    JOIN nguoi_dung nd ON tx.nguoi_dung_id = nd.id
    ORDER BY tx.id DESC
  `);
  res.json(kq.rows);
});

router.get('/tai-xe/dieu-kien-phan-cong', async (req, res) => {
  const { xeId } = req.query;
  if (!laIdDuong(xeId)) {
    return res.status(400).json({ loi: 'Mã xe không hợp lệ.' });
  }
  try {
    const taiXe = await trongGiaoDich(async (client) => {
      const danhSach = await client.query(`
        SELECT tx.id, nd.ho_ten, nd.dang_hoat_dong
        FROM tai_xe tx
        JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
        ORDER BY tx.id DESC
      `);
      const ketQua = [];
      for (const driver of danhSach.rows) {
        const eligibility = await kiemTraTaiXeChoXe(
          client,
          driver.id,
          Number(xeId),
          { choPhepGiaiDoanRasoat: true },
        );
        ketQua.push({
          id: driver.id,
          ho_ten: driver.ho_ten,
          dang_hoat_dong: driver.dang_hoat_dong,
          du_dieu_kien: eligibility.duDieuKien,
          ly_do: eligibility.lyDo,
          duyet_demo: eligibility.duocDuyetDemo === true,
          che_do_demo_cho_phep: laMoiTruongDemoDuocPhep(),
        });
      }
      return ketQua;
    });
    res.json(taiXe);
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/tai-xe/:id/duyet-demo', (req, res) => {
  return res.status(410).json({
    loi: 'Đã thay duyệt từng tài xế bằng công tắc demo toàn cục.',
  });
});

router.post('/tai-xe/:id/thu-hoi-duyet-demo', (req, res) => {
  return res.status(410).json({
    loi: 'Đã thay duyệt từng tài xế bằng công tắc demo toàn cục.',
  });
});

router.post('/tai-xe', async (req, res) => {
  try {
    const {
      email, matKhau, hoTen, sdt, soGplx, hanGplx, hangGplx, ngayCapGplx,
      maCccd, ngayCapCccd, hanCccd, ngaySinh, queQuan, diaChiThuongTru,
      nguoiLienHeKhanCap, sdtLienHeKhanCap,
    } = req.body || {};
    const emailChuanHoa = chuanHoaEmail(email);
    const sdtChuanHoa = chuanHoaSdt(sdt);
    const cacNgay = [hanGplx, ngayCapGplx, ngayCapCccd, hanCccd, ngaySinh];
    const cacChuoi = [
      [hoTen, 120],
      [soGplx, 50],
      [queQuan, 500],
      [diaChiThuongTru, 500],
      [nguoiLienHeKhanCap, 120],
      [sdtLienHeKhanCap, 20],
    ];
    if (
      (hangGplx != null && !HANG_GPLX_HOP_LE.has(hangGplx)) ||
      cacNgay.some((ngay) => ngay != null && ngay !== '' && !laNgayIsoHopLe(ngay)) ||
      cacChuoi.some(([value, max]) =>
        value != null && (typeof value !== 'string' || value.length > max)) ||
      (hoTen != null && typeof hoTen !== 'string') ||
      (maCccd != null && maCccd !== '' &&
        (typeof maCccd !== 'string' || !/^\d{9,12}$/.test(maCccd))) ||
      (sdtLienHeKhanCap != null &&
        sdtLienHeKhanCap !== '' &&
        !/^[+0-9 ()-]{7,20}$/.test(sdtLienHeKhanCap))
    ) {
      return res.status(400).json({ loi: 'Thông tin giấy phép lái xe không hợp lệ.' });
    }
    if (
      typeof matKhau !== 'string' ||
      matKhau.length < 8 ||
      Buffer.byteLength(matKhau, 'utf8') > 72
    ) {
      return res.status(400).json({ loi: 'Mật khẩu phải từ 8 đến 72 byte' });
    }
    const hash = await bcrypt.hash(matKhau, 10);
    const kq = await trongGiaoDich(async (client) => {
      const nd = await client.query(
        `INSERT INTO nguoi_dung
           (email, mat_khau_hash, ho_ten, sdt, vai_tro, dang_hoat_dong)
         VALUES ($1, $2, $3, $4, 'TAI_XE', FALSE)
         RETURNING id, email, ho_ten, sdt`,
        [emailChuanHoa, hash, hoTen?.trim() || 'Chưa xác minh danh tính', sdtChuanHoa]
      );
      const tx = await client.query(
        `INSERT INTO tai_xe
           (nguoi_dung_id, so_gplx, han_gplx, hang_gplx, ngay_cap_gplx,
            ma_cccd, ngay_sinh, que_quan, dia_chi_thuong_tru,
            ngay_cap_cccd, han_cccd,
            nguoi_lien_he_khan_cap, sdt_lien_he_khan_cap,
            trang_thai_ho_so, ho_so_tao_boi_id, ho_so_cap_nhat_boi_id,
            ho_so_can_duyet_hai_cap)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13,
                 'DRAFT', $14, $14, TRUE)
         RETURNING *`,
        [
          nd.rows[0].id,
          soGplx?.trim() || null,
          hanGplx || null,
          hangGplx || null,
          ngayCapGplx || null,
          maCccd || null,
          ngaySinh || null,
          queQuan?.trim() || null,
          diaChiThuongTru?.trim() || null,
          ngayCapCccd || null,
          hanCccd || null,
          nguoiLienHeKhanCap?.trim() || null,
          sdtLienHeKhanCap?.trim() || null,
          req.nguoiDung.id,
        ]
      );
      const sourceFields = [
        ['ho_ten', hoTen],
        ['ma_cccd', maCccd],
        ['han_cccd', hanCccd],
        ['ngay_sinh', ngaySinh],
        ['que_quan', queQuan],
        ['dia_chi_thuong_tru', diaChiThuongTru],
        ['so_gplx', soGplx],
        ['hang_gplx', hangGplx],
        ['ngay_cap_gplx', ngayCapGplx],
        ['han_gplx', hanGplx],
        ['nguoi_lien_he_khan_cap', nguoiLienHeKhanCap],
        ['sdt_lien_he_khan_cap', sdtLienHeKhanCap],
      ].filter(([, value]) => value != null && String(value).trim() !== '');
      for (const [field] of sourceFields) {
        await client.query(`
          INSERT INTO tai_xe_ho_so_truong_nguon
            (tai_xe_id, ten_truong, nguon, source_type,
             is_manual_override, phien_ban_tai_lieu_id,
             ly_do_nhap_tay, fallback_reason, confidence_score,
             cap_nhat_boi_id)
          VALUES ($1, $2, 'MANUAL', 'MANUAL', TRUE, NULL,
                  'Nhập khi tạo bản nháp; cần đối chiếu hồ sơ gốc.',
                  'Nhập khi tạo bản nháp; cần đối chiếu hồ sơ gốc.', NULL,
                  $3)
        `, [tx.rows[0].id, field, req.nguoiDung.id]);
      }
      await client.query(
        `INSERT INTO tai_xe_gplx_lich_su
           (tai_xe_id, trang_thai, hang_gplx, han_gplx, nguoi_thuc_hien_id, ghi_chu)
         VALUES ($1, 'CHO_XAC_MINH', $2, $3, $4, 'Tạo hồ sơ mới; cần đối chiếu giấy phép.')`,
        [tx.rows[0].id, hangGplx || null, hanGplx || null, req.nguoiDung.id],
      );
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'TAO_NHAP', jsonb_build_object(
          'nguonTruong', $2::jsonb
        ), $3)
      `, [
        tx.rows[0].id,
        JSON.stringify(sourceFields.map(([field]) => field)),
        req.nguoiDung.id,
      ]);
      return { ...tx.rows[0], ...nd.rows[0], id: tx.rows[0].id, nguoi_dung_id: nd.rows[0].id };
    });
    res.status(201).json(kq);
  } catch (e) {
    if (e.code === '23505') return guiLoiTrungDuLieu(res, e);
    guiLoiTuException(res, e);
  }
});

router.put('/tai-xe/:id', async (req, res) => {
  try {
    const {
      hoTen, sdt, soGplx, hanGplx, hangGplx, ngayCapGplx,
      maCccd, ngayCapCccd, hanCccd, ngaySinh, queQuan, diaChiThuongTru,
      nguoiLienHeKhanCap, sdtLienHeKhanCap,
    } = req.body;
    if (
      (hangGplx != null && !HANG_GPLX_HOP_LE.has(hangGplx)) ||
      (hoTen != null && (typeof hoTen !== 'string' || hoTen.trim().length === 0)) ||
      (ngayCapGplx != null && ngayCapGplx !== '' && !laNgayIsoHopLe(ngayCapGplx)) ||
      (hanGplx != null && hanGplx !== '' && !laNgayIsoHopLe(hanGplx)) ||
      (ngaySinh != null && ngaySinh !== '' && !laNgayIsoHopLe(ngaySinh)) ||
      (ngayCapCccd != null && ngayCapCccd !== '' && !laNgayIsoHopLe(ngayCapCccd)) ||
      (hanCccd != null && hanCccd !== '' && !laNgayIsoHopLe(hanCccd)) ||
      (maCccd != null && maCccd !== '' &&
        (typeof maCccd !== 'string' || !/^\d{9,12}$/.test(maCccd))) ||
      [
        [hoTen, 120],
        [soGplx, 50],
        [queQuan, 500],
        [diaChiThuongTru, 500],
        [nguoiLienHeKhanCap, 120],
        [sdtLienHeKhanCap, 20],
      ].some(([value, max]) =>
        value != null && (typeof value !== 'string' || value.length > max)) ||
      (sdtLienHeKhanCap != null &&
        sdtLienHeKhanCap !== '' &&
        !/^[+0-9 ()-]{7,20}$/.test(sdtLienHeKhanCap))
    ) {
      return res.status(400).json({ loi: 'Thông tin giấy phép lái xe không hợp lệ.' });
    }
    const kq = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        `SELECT tx.*, nd.ho_ten, nd.sdt
         FROM tai_xe tx
         JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
         WHERE tx.id = $1
         FOR UPDATE OF tx, nd`,
        [req.params.id],
      );
      if (!hienTai.rows[0]) throw loiKhongTimThay('tài xế');
      const current = hienTai.rows[0];
      const next = {
        hoTen: hoTen === undefined ? current.ho_ten : hoTen,
        sdt: sdt === undefined ? current.sdt : sdt,
        soGplx: soGplx === undefined ? current.so_gplx : soGplx?.trim() || null,
        hanGplx: hanGplx === undefined ? current.han_gplx : hanGplx || null,
        hangGplx: hangGplx === undefined ? current.hang_gplx : hangGplx || null,
        ngayCapGplx: ngayCapGplx === undefined ? current.ngay_cap_gplx : ngayCapGplx || null,
        maCccd: maCccd === undefined ? current.ma_cccd : maCccd || null,
        ngayCapCccd: ngayCapCccd === undefined
          ? current.ngay_cap_cccd
          : ngayCapCccd || null,
        hanCccd: hanCccd === undefined ? current.han_cccd : hanCccd || null,
        ngaySinh: ngaySinh === undefined ? current.ngay_sinh : ngaySinh || null,
        queQuan: queQuan === undefined ? current.que_quan : queQuan?.trim() || null,
        diaChiThuongTru: diaChiThuongTru === undefined
          ? current.dia_chi_thuong_tru
          : diaChiThuongTru?.trim() || null,
        nguoiLienHeKhanCap: nguoiLienHeKhanCap === undefined
          ? current.nguoi_lien_he_khan_cap
          : nguoiLienHeKhanCap?.trim() || null,
        sdtLienHeKhanCap: sdtLienHeKhanCap === undefined
          ? current.sdt_lien_he_khan_cap
          : sdtLienHeKhanCap?.trim() || null,
      };
      const thayDoiGplx =
        current.so_gplx !== next.soGplx ||
        String(current.han_gplx ?? '') !== String(next.hanGplx ?? '') ||
        String(current.hang_gplx ?? '') !== String(next.hangGplx ?? '') ||
        String(current.ngay_cap_gplx ?? '') !== String(next.ngayCapGplx ?? '');
      const thayDoiTruong = thayDoiGplx ||
        current.ma_cccd !== next.maCccd ||
        String(current.ngay_cap_cccd ?? '') !== String(next.ngayCapCccd ?? '') ||
        String(current.han_cccd ?? '') !== String(next.hanCccd ?? '') ||
        String(current.ngay_sinh ?? '') !== String(next.ngaySinh ?? '') ||
        current.que_quan !== next.queQuan ||
        current.dia_chi_thuong_tru !== next.diaChiThuongTru ||
        current.nguoi_lien_he_khan_cap !== next.nguoiLienHeKhanCap ||
        current.sdt_lien_he_khan_cap !== next.sdtLienHeKhanCap ||
        (hoTen !== undefined && hoTen !== current.ho_ten) ||
        (sdt !== undefined && sdt !== current.sdt);
      const tx = await client.query(
        `UPDATE tai_xe
         SET so_gplx = $1, han_gplx = $2, hang_gplx = $3, ngay_cap_gplx = $4,
             ma_cccd = $5, ngay_cap_cccd = $6, han_cccd = $7,
             ngay_sinh = $8, que_quan = $9, dia_chi_thuong_tru = $10,
             nguoi_lien_he_khan_cap = $11, sdt_lien_he_khan_cap = $12,
             trang_thai_gplx = CASE WHEN $13 THEN 'CHO_XAC_MINH' ELSE trang_thai_gplx END,
             gplx_xac_minh_luc = CASE WHEN $13 THEN NULL ELSE gplx_xac_minh_luc END,
             gplx_xac_minh_boi_id = CASE WHEN $13 THEN NULL ELSE gplx_xac_minh_boi_id END,
             gplx_ly_do_tu_choi = CASE WHEN $13 THEN NULL ELSE gplx_ly_do_tu_choi END,
             trang_thai_ho_so = CASE
               WHEN $14 AND trang_thai_ho_so IN ('ACTIVE', 'DAT') THEN 'SUSPENDED'
               WHEN $14 THEN 'DRAFT'
               ELSE trang_thai_ho_so
             END,
             ho_so_ly_do = CASE WHEN $14 THEN 'Thông tin hồ sơ thay đổi; cần duyệt lại.' ELSE ho_so_ly_do END,
             ho_so_phien_ban = ho_so_phien_ban + CASE WHEN $14 THEN 1 ELSE 0 END,
             ho_so_cap_nhat_boi_id = CASE WHEN $14 THEN $15 ELSE ho_so_cap_nhat_boi_id END,
             ho_so_cap_nhat_luc = CASE WHEN $14 THEN NOW() ELSE ho_so_cap_nhat_luc END,
             ho_so_can_duyet_hai_cap = CASE WHEN $14 THEN TRUE ELSE ho_so_can_duyet_hai_cap END,
             ho_so_gui_duyet_luc = CASE WHEN $14 THEN NULL ELSE ho_so_gui_duyet_luc END
         WHERE id = $16 RETURNING *`,
        [
          next.soGplx,
          next.hanGplx,
          next.hangGplx,
          next.ngayCapGplx,
          next.maCccd,
          next.ngayCapCccd,
          next.hanCccd,
          next.ngaySinh,
          next.queQuan,
          next.diaChiThuongTru,
          next.nguoiLienHeKhanCap,
          next.sdtLienHeKhanCap,
          thayDoiGplx,
          thayDoiTruong,
          req.nguoiDung.id,
          req.params.id,
        ]
      );
      await client.query(
        'UPDATE nguoi_dung SET ho_ten = $1, sdt = $2 WHERE id = $3',
        [next.hoTen, next.sdt, tx.rows[0].nguoi_dung_id]
      );
      if (thayDoiTruong) {
        await client.query(`
          UPDATE nguoi_dung
          SET dang_hoat_dong = FALSE,
              auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
          WHERE id = $1
        `, [tx.rows[0].nguoi_dung_id]);
        const fields = [
          ['ho_ten', current.ho_ten, next.hoTen],
          ['ma_cccd', current.ma_cccd, next.maCccd],
          ['han_cccd', current.han_cccd, next.hanCccd],
          ['ngay_sinh', current.ngay_sinh, next.ngaySinh],
          ['que_quan', current.que_quan, next.queQuan],
          ['dia_chi_thuong_tru', current.dia_chi_thuong_tru, next.diaChiThuongTru],
          ['so_gplx', current.so_gplx, next.soGplx],
          ['hang_gplx', current.hang_gplx, next.hangGplx],
          ['ngay_cap_gplx', current.ngay_cap_gplx, next.ngayCapGplx],
          ['han_gplx', current.han_gplx, next.hanGplx],
          ['nguoi_lien_he_khan_cap', current.nguoi_lien_he_khan_cap, next.nguoiLienHeKhanCap],
          ['sdt_lien_he_khan_cap', current.sdt_lien_he_khan_cap, next.sdtLienHeKhanCap],
        ];
        for (const [field, oldValue, newValue] of fields) {
          if (String(oldValue ?? '') === String(newValue ?? '')) continue;
          await client.query(`
            INSERT INTO tai_xe_ho_so_truong_nguon
              (tai_xe_id, ten_truong, nguon, source_type,
               is_manual_override, phien_ban_tai_lieu_id,
               ly_do_nhap_tay, fallback_reason, confidence_score,
               cap_nhat_boi_id)
            VALUES ($1, $2, 'MANUAL', 'MANUAL', TRUE, NULL,
                    'Admin cập nhật; cần đối chiếu hồ sơ gốc.',
                    'Admin cập nhật; cần đối chiếu hồ sơ gốc.', NULL,
                    $3)
            ON CONFLICT (tai_xe_id, ten_truong) DO UPDATE
            SET nguon = 'MANUAL',
                source_type = 'MANUAL',
                is_manual_override = TRUE,
                do_tin_cay = NULL,
                phien_ban_tai_lieu_id = NULL,
                ly_do_nhap_tay = EXCLUDED.ly_do_nhap_tay,
                fallback_reason = EXCLUDED.fallback_reason,
                confidence_score = EXCLUDED.confidence_score,
                cap_nhat_boi_id = EXCLUDED.cap_nhat_boi_id,
                cap_nhat_luc = NOW()
          `, [req.params.id, field, req.nguoiDung.id]);
        }
        await client.query(`
          INSERT INTO tai_xe_ho_so_audit
            (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
          VALUES (
            $1,
            'SUA_TRUONG',
            jsonb_build_object('soTruongThayDoi', to_jsonb($2::text[])),
            $3
          )
        `, [
          req.params.id,
          [
            'ho_ten', 'ma_cccd', 'ngay_sinh', 'que_quan',
            'dia_chi_thuong_tru', 'so_gplx', 'hang_gplx',
            'ngay_cap_gplx', 'han_gplx',
            'nguoi_lien_he_khan_cap', 'sdt_lien_he_khan_cap',
          ],
          req.nguoiDung.id,
        ]);
        await client.query(
          `INSERT INTO tai_xe_gplx_lich_su
             (tai_xe_id, trang_thai, hang_gplx, han_gplx, nguoi_thuc_hien_id, ghi_chu)
           VALUES ($1, 'CHO_XAC_MINH', $2, $3, $4, 'Cập nhật thông tin giấy phép; yêu cầu xác minh lại.')`,
          [req.params.id, next.hangGplx, next.hanGplx, req.nguoiDung.id],
        );
      }
      return tx.rows[0];
    });
    res.json(kq);
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/tai-xe/:id/xac-minh-gplx', async (req, res) => {
  const { trangThai, ghiChu } = req.body || {};
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã tài xế không hợp lệ.' });
  }
  if (!['DAT', 'TU_CHOI', 'BI_THU_HOI'].includes(trangThai)) {
    return res.status(400).json({ loi: 'Trạng thái xác minh không hợp lệ.' });
  }
  if (
    typeof ghiChu !== 'string' ||
    (trangThai !== 'DAT' && ghiChu.trim().length < 10) ||
    ghiChu.length > 500
  ) {
    return res.status(400).json({
      loi: trangThai === 'DAT'
        ? 'Ghi chú xác minh không hợp lệ.'
        : 'Lý do từ chối/thu hồi phải có từ 10 đến 500 ký tự.',
    });
  }
  try {
    const ketQua = await trongGiaoDich(async (client) => {
      const taiXe = await client.query(
        'SELECT * FROM tai_xe WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const hoSo = taiXe.rows[0];
      if (!hoSo) throw loiKhongTimThay('tài xế');
      if (
        trangThai === 'DAT' &&
        (
          !hoSo.so_gplx ||
          !HANG_GPLX_HOP_LE.has(hoSo.hang_gplx) ||
          !hoSo.han_gplx ||
          new Date(hoSo.han_gplx).toISOString().slice(0, 10) < new Date().toISOString().slice(0, 10) ||
          (hoSo.ngay_cap_gplx &&
            new Date(hoSo.ngay_cap_gplx).toISOString().slice(0, 10) > new Date().toISOString().slice(0, 10))
        )
      ) {
        return {
          loi: 'Chỉ có thể xác minh đạt khi số GPLX, hạng và ngày hết hạn hợp lệ; ngày cấp không được ở tương lai.',
        };
      }
      const capNhat = await client.query(
        `UPDATE tai_xe
         SET trang_thai_gplx = $1::varchar, gplx_xac_minh_luc = NOW(),
             gplx_xac_minh_boi_id = $2,
             gplx_ly_do_tu_choi = CASE
               WHEN $1::text = 'DAT' THEN NULL::text
               ELSE $3::text
             END
         WHERE id = $4
         RETURNING id, trang_thai_gplx, gplx_xac_minh_luc, gplx_ly_do_tu_choi`,
        [trangThai, req.nguoiDung.id, ghiChu.trim() || null, req.params.id],
      );
      await client.query(
        `INSERT INTO tai_xe_gplx_lich_su
           (tai_xe_id, trang_thai, hang_gplx, han_gplx, nguoi_thuc_hien_id, ghi_chu)
         VALUES ($1, $2, $3, $4, $5, $6)`,
         [
            req.params.id, trangThai, hoSo.hang_gplx,
            hoSo.han_gplx ? hoSo.han_gplx : null,
            req.nguoiDung.id, ghiChu.trim() || null,
         ],
      );
      return capNhat.rows[0];
    });
    if (ketQua.loi) return res.status(409).json({ loi: ketQua.loi });
    return res.json(ketQua);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});
router.delete('/tai-xe/:id', async (req, res) => {
  try {
    const tx = await trongGiaoDich(async (client) => {
      const taiXe = await client.query(
        'SELECT nguoi_dung_id FROM tai_xe WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!taiXe.rows[0]) return null;
      // Giữ lại hồ sơ tài xế và toàn bộ chuyến đi/điểm danh lịch sử;
      // chỉ vô hiệu hóa tài khoản để không thể đăng nhập tiếp.
      await client.query(
        `UPDATE nguoi_dung
         SET dang_hoat_dong = FALSE,
             auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
         WHERE id = $1`,
        [taiXe.rows[0].nguoi_dung_id],
      );
      return taiXe.rows[0];
    });
    if (!tx) return res.status(404).json({ loi: 'Không tìm thấy tài xế' });
    res.json({ thongBao: 'Đã vô hiệu hóa tài xế' });
  } catch (e) { guiLoiTuException(res, e); }
});

router.get('/bao-mau', async (req, res) => {
  const kq = await truyVan(`
    SELECT bm.id, bm.nguoi_dung_id, nd.ho_ten, nd.email, nd.sdt, nd.dang_hoat_dong
    FROM bao_mau bm
    JOIN nguoi_dung nd ON bm.nguoi_dung_id = nd.id
    ORDER BY bm.id DESC
  `);
  res.json(kq.rows);
});

// Tạo tài khoản bảo mẫu: mật khẩu do Admin nhập, luôn lưu hash.
router.post('/bao-mau', async (req, res) => {
  try {
    const { email, matKhau, hoTen, sdt } = req.body || {};
    const emailChuanHoa = chuanHoaEmail(email);
    const sdtChuanHoa = chuanHoaSdt(sdt);
    if (!laMatKhauHopLe(matKhau)) {
      return res.status(400).json({ loi: 'Mật khẩu phải từ 8 đến 72 byte' });
    }
    const hash = await bcrypt.hash(matKhau, 10);
    const kq = await trongGiaoDich(async (client) => {
      const nd = await client.query(
        `INSERT INTO nguoi_dung (email, mat_khau_hash, ho_ten, sdt, vai_tro)
         VALUES ($1, $2, $3, $4, 'BAO_MAU')
         RETURNING id, email, ho_ten, sdt, dang_hoat_dong`,
        [emailChuanHoa, hash, hoTen, sdtChuanHoa],
      );
      const bm = await client.query(
        'INSERT INTO bao_mau (nguoi_dung_id) VALUES ($1) RETURNING id, nguoi_dung_id',
        [nd.rows[0].id],
      );
      return {
        ...bm.rows[0],
        ...nd.rows[0],
        id: bm.rows[0].id,
        nguoi_dung_id: nd.rows[0].id,
      };
    });
    res.status(201).json(kq);
  } catch (e) {
    if (e.code === '23505') return guiLoiTrungDuLieu(res, e);
    guiLoiTuException(res, e);
  }
});

router.put('/bao-mau/:id', async (req, res) => {
  try {
    const { hoTen, sdt } = req.body || {};
    const kq = await trongGiaoDich(async (client) => {
      const bm = await client.query(
        'SELECT id, nguoi_dung_id FROM bao_mau WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!bm.rows[0]) throw loiKhongTimThay('bảo mẫu');
      const nd = await client.query(
        `UPDATE nguoi_dung
         SET ho_ten = $1, sdt = $2
         WHERE id = $3
         RETURNING id, email, ho_ten, sdt, dang_hoat_dong`,
        [hoTen, sdt, bm.rows[0].nguoi_dung_id],
      );
      return {
        ...bm.rows[0],
        ...nd.rows[0],
        id: bm.rows[0].id,
        nguoi_dung_id: bm.rows[0].nguoi_dung_id,
      };
    });
    res.json(kq);
  } catch (e) { guiLoiTuException(res, e); }
});

router.delete('/bao-mau/:id', async (req, res) => {
  try {
    const bm = await trongGiaoDich(async (client) => {
      const hang = await client.query(
        'SELECT nguoi_dung_id FROM bao_mau WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!hang.rows[0]) return null;
      // Giữ hồ sơ và lịch sử phân công; chỉ vô hiệu hóa đăng nhập.
      await client.query(
        `UPDATE nguoi_dung
         SET dang_hoat_dong = FALSE,
             auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
         WHERE id = $1`,
        [hang.rows[0].nguoi_dung_id],
      );
      return hang.rows[0];
    });
    if (!bm) return res.status(404).json({ loi: 'Không tìm thấy bảo mẫu' });
    res.json({ thongBao: 'Đã vô hiệu hóa bảo mẫu' });
  } catch (e) { guiLoiTuException(res, e); }
});

// ================= 1b. QUẢN LÝ TÀI KHOẢN PHỤ HUYNH =================
// Route: GET/POST /api/quan-ly/phu-huynh, PUT/DELETE /api/quan-ly/phu-huynh/:id
router.get('/phu-huynh', async (req, res) => {
  const q = typeof req.query.q === 'string' ? req.query.q.trim() : '';
  const kq = await truyVan(`
    SELECT nd.id, nd.id AS nguoi_dung_id, nd.email, nd.ho_ten, nd.sdt, nd.dang_hoat_dong,
      COALESCE(
        array_agg(phhs.hoc_sinh_id ORDER BY phhs.hoc_sinh_id)
          FILTER (WHERE phhs.hoc_sinh_id IS NOT NULL),
        '{}'
      ) AS hoc_sinh_ids
    FROM nguoi_dung nd
    LEFT JOIN phu_huynh_hoc_sinh phhs ON phhs.phu_huynh_id = nd.id
    WHERE nd.vai_tro = 'PHU_HUYNH'
      AND (
        $1::text = ''
        OR nd.email ILIKE '%' || $1::text || '%'
        OR nd.ho_ten ILIKE '%' || $1::text || '%'
        OR COALESCE(nd.sdt, '') ILIKE '%' || $1::text || '%'
      )
    GROUP BY nd.id
    ORDER BY nd.id DESC
  `, [q]);
  res.json(kq.rows);
});

router.post('/phu-huynh', async (req, res) => {
  try {
    const { email, matKhau, hoTen, sdt } = req.body || {};
    const emailChuanHoa = chuanHoaEmail(email);
    const sdtChuanHoa = chuanHoaSdt(sdt);
    const hocSinhIds = chuanHoaMangIdDuong(req.body?.hocSinhIds);
    if (!laMatKhauHopLe(matKhau)) {
      return res.status(400).json({ loi: 'Mật khẩu phải từ 8 đến 72 byte' });
    }
    if (hocSinhIds === null) {
      return res.status(400).json({ loi: 'hocSinhIds phải là mảng ID học sinh hợp lệ' });
    }

    const kq = await trongGiaoDich(async (client) => {
      if (!(await hocSinhTonTai(client, hocSinhIds))) {
        const loi = new Error('Có học sinh không tồn tại');
        loi.trangThai = 400;
        throw loi;
      }
      const nd = await client.query(
        `INSERT INTO nguoi_dung (email, mat_khau_hash, ho_ten, sdt, vai_tro)
         VALUES ($1, $2, $3, $4, 'PHU_HUYNH')
         RETURNING id, email, ho_ten, sdt, dang_hoat_dong`,
        [emailChuanHoa, await bcrypt.hash(matKhau, 10), hoTen, sdtChuanHoa],
      );
      for (const hocSinhId of hocSinhIds) {
        await client.query(
          `INSERT INTO phu_huynh_hoc_sinh (phu_huynh_id, hoc_sinh_id, quan_he)
           VALUES ($1, $2, 'PHU_HUYNH')`,
          [nd.rows[0].id, hocSinhId],
        );
      }
      return { ...nd.rows[0], hoc_sinh_ids: hocSinhIds };
    });
    res.status(201).json(kq);
  } catch (e) {
    if (laViPhamLienKetHocSinh(e)) {
      return res.status(409).json({
        loi: 'Học sinh đã được liên kết với tài khoản phụ huynh khác',
      });
    }
    if (e.code === '23505') return guiLoiTrungDuLieu(res, e);
    guiLoiTuException(res, e);
  }
});

router.put('/phu-huynh/:id', async (req, res) => {
  try {
    const { hoTen, sdt } = req.body || {};
    const coCapNhatLienKet = Object.prototype.hasOwnProperty.call(
      req.body || {},
      'hocSinhIds',
    );
    const hocSinhIds = coCapNhatLienKet
      ? chuanHoaMangIdDuong(req.body?.hocSinhIds)
      : undefined;
    if (coCapNhatLienKet && hocSinhIds === null) {
      return res.status(400).json({ loi: 'hocSinhIds phải là mảng ID học sinh hợp lệ' });
    }

    const kq = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        `SELECT id FROM nguoi_dung
         WHERE id = $1 AND vai_tro = 'PHU_HUYNH'
         FOR UPDATE`,
        [req.params.id],
      );
      if (!hienTai.rows[0]) throw loiKhongTimThay('phụ huynh');

      if (hocSinhIds !== undefined) {
        if (!(await hocSinhTonTai(client, hocSinhIds))) {
          const loi = new Error('Có học sinh không tồn tại');
          loi.trangThai = 400;
          throw loi;
        }
      }

      const nd = await client.query(
        `UPDATE nguoi_dung
         SET ho_ten = $1, sdt = $2
         WHERE id = $3
         RETURNING id, email, ho_ten, sdt, dang_hoat_dong`,
        [hoTen, sdt, req.params.id],
      );

      if (hocSinhIds !== undefined) {
        await client.query(
          'DELETE FROM phu_huynh_hoc_sinh WHERE phu_huynh_id = $1',
          [req.params.id],
        );
        for (const hocSinhId of hocSinhIds) {
          await client.query(
            `INSERT INTO phu_huynh_hoc_sinh (phu_huynh_id, hoc_sinh_id, quan_he)
             VALUES ($1, $2, 'PHU_HUYNH')`,
            [req.params.id, hocSinhId],
          );
        }
      }

      const lienKet = await client.query(
        `SELECT hoc_sinh_id FROM phu_huynh_hoc_sinh
         WHERE phu_huynh_id = $1
         ORDER BY hoc_sinh_id`,
        [req.params.id],
      );
      return {
        ...nd.rows[0],
        hoc_sinh_ids: lienKet.rows.map((row) => Number(row.hoc_sinh_id)),
      };
    });
    res.json(kq);
  } catch (e) {
    if (laViPhamLienKetHocSinh(e)) {
      return res.status(409).json({
        loi: 'Học sinh đã được liên kết với tài khoản phụ huynh khác',
      });
    }
    guiLoiTuException(res, e);
  }
});

router.delete('/phu-huynh/:id', async (req, res) => {
  try {
    const nd = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        `SELECT id FROM nguoi_dung
         WHERE id = $1 AND vai_tro = 'PHU_HUYNH'
         FOR UPDATE`,
        [req.params.id],
      );
      if (!hienTai.rows[0]) return null;
      // Không xóa liên kết học sinh hay lịch sử; chỉ chặn đăng nhập.
      await client.query(
        `UPDATE nguoi_dung
         SET dang_hoat_dong = FALSE,
             auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
         WHERE id = $1`,
        [req.params.id],
      );
      return hienTai.rows[0];
    });
    if (!nd) return res.status(404).json({ loi: 'Không tìm thấy phụ huynh' });
    res.json({ thongBao: 'Đã vô hiệu hóa phụ huynh' });
  } catch (e) { guiLoiTuException(res, e); }
});

async function moKhoaTheoHoSo(req, res, bangHoSo, vaiTro) {
  const { id } = req.params;
  if (!laIdDuong(id)) {
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Mã hồ sơ không hợp lệ.',
    );
  }

  try {
    const kq = await trongGiaoDich(async (client) => {
      if (bangHoSo === 'tai_xe') {
        const profile = await client.query(`
          SELECT trang_thai_ho_so FROM tai_xe WHERE id = $1 FOR UPDATE
        `, [Number(id)]);
        if (!profile.rows[0]) return { rows: [] };
        if (profile.rows[0].trang_thai_ho_so !== 'ACTIVE') {
          const loi = new Error('Chỉ mở khóa được tài xế có hồ sơ đã duyệt và đang hoạt động.');
          loi.trangThai = 409;
          throw loi;
        }
      }
      return client.query(
        `UPDATE nguoi_dung
         SET dang_hoat_dong = TRUE,
             auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 0 ELSE 1 END
         WHERE id = (SELECT nguoi_dung_id FROM ${bangHoSo} WHERE id = $1)
           AND vai_tro = $2
         RETURNING id, email, ho_ten, vai_tro, dang_hoat_dong`,
        [Number(id), vaiTro],
      );
    });
    if (!kq.rows[0]) {
      return guiLoi(
        res,
        404,
        'KHONG_TIM_THAY_TAI_KHOAN',
        'Không tìm thấy tài khoản cần mở khóa.',
      );
    }
    return res.json({
      thongBao: 'Đã mở khóa tài khoản.',
      taiKhoan: kq.rows[0],
    });
  } catch (e) {
    return guiLoiTuException(
      res,
      e,
      'Không thể mở khóa tài khoản lúc này. Vui lòng thử lại.',
    );
  }
}

router.patch('/tai-xe/:id/mo-khoa', (req, res) =>
  moKhoaTheoHoSo(req, res, 'tai_xe', 'TAI_XE'),
);

router.patch('/bao-mau/:id/mo-khoa', (req, res) =>
  moKhoaTheoHoSo(req, res, 'bao_mau', 'BAO_MAU'),
);

router.patch('/tai-khoan/:nguoiDungId/mo-khoa', async (req, res) => {
  const { nguoiDungId } = req.params;
  if (!laIdDuong(nguoiDungId)) {
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Mã tài khoản không hợp lệ.',
    );
  }

  try {
    const kq = await trongGiaoDich(async (client) => {
      const profile = await client.query(`
        SELECT nd.vai_tro, tx.trang_thai_ho_so
        FROM nguoi_dung nd
        LEFT JOIN tai_xe tx ON tx.nguoi_dung_id = nd.id
        WHERE nd.id = $1
        FOR UPDATE OF nd
      `, [Number(nguoiDungId)]);
      if (
        profile.rows[0]?.vai_tro === 'TAI_XE' &&
        profile.rows[0].trang_thai_ho_so !== 'ACTIVE'
      ) {
        const loi = new Error('Chỉ mở khóa được tài xế có hồ sơ đã duyệt và đang hoạt động.');
        loi.trangThai = 409;
        throw loi;
      }
      return client.query(
        `UPDATE nguoi_dung
         SET dang_hoat_dong = TRUE,
             auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 0 ELSE 1 END
         WHERE id = $1
           AND vai_tro IN ('TAI_XE', 'BAO_MAU', 'PHU_HUYNH')
         RETURNING id, email, ho_ten, vai_tro, dang_hoat_dong`,
        [Number(nguoiDungId)],
      );
    });
    if (!kq.rows[0]) {
      return guiLoi(
        res,
        404,
        'KHONG_TIM_THAY_TAI_KHOAN',
        'Không tìm thấy tài khoản cần mở khóa.',
      );
    }
    return res.json({
      thongBao: 'Đã mở khóa tài khoản.',
      taiKhoan: kq.rows[0],
    });
  } catch (e) {
    return guiLoiTuException(
      res,
      e,
      'Không thể mở khóa tài khoản lúc này. Vui lòng thử lại.',
    );
  }
});

router.patch('/tai-khoan/:nguoiDungId/dat-lai-mat-khau', async (req, res) => {
  const { nguoiDungId } = req.params;
  if (!laIdDuong(nguoiDungId)) {
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Mã tài khoản không hợp lệ.',
    );
  }

  try {
    const matKhauTam = randomBytes(18).toString('base64url');
    const hash = await bcrypt.hash(matKhauTam, 10);
    const kq = await truyVan(
      `WITH dat_lai AS (
         UPDATE nguoi_dung
         SET mat_khau_hash = $1,
             auth_version = auth_version + 1
         WHERE id = $2
           AND vai_tro IN ('TAI_XE', 'BAO_MAU', 'PHU_HUYNH')
         RETURNING id, email, ho_ten, vai_tro, dang_hoat_dong, auth_version
       ),
       thu_hoi AS (
         UPDATE phien_dang_nhap
         SET thu_hoi_luc = NOW(), ly_do_thu_hoi = 'ADMIN_DAT_LAI_MAT_KHAU'
         WHERE nguoi_dung_id = (SELECT id FROM dat_lai)
           AND thu_hoi_luc IS NULL
         RETURNING id, nguoi_dung_id, ung_dung, ip_bam
       ),
       ghi_su_kien AS (
         INSERT INTO su_kien_bao_mat
           (nguoi_dung_id, phien_id, loai, ung_dung, ip_bam)
         SELECT nguoi_dung_id, id, 'THU_HOI_PHIEN', ung_dung, ip_bam
         FROM thu_hoi
         RETURNING id
       )
       SELECT * FROM dat_lai`,
      [hash, Number(nguoiDungId)],
    );
    if (!kq.rows[0]) {
      return guiLoi(
        res,
        404,
        'KHONG_TIM_THAY_TAI_KHOAN',
        'Không tìm thấy tài khoản cần đặt lại mật khẩu.',
      );
    }
    dongPhienNguoiDung(kq.rows[0].id);
    return res.json({
      thongBao: 'Đã đặt lại mật khẩu. Mật khẩu tạm chỉ được hiển thị lần này.',
      matKhauTam,
      taiKhoan: kq.rows[0],
    });
  } catch (e) {
    return guiLoiTuException(
      res,
      e,
      'Không thể đặt lại mật khẩu lúc này. Vui lòng thử lại.',
    );
  }
});

// ================= 2. QUẢN LÝ XE (CRUD ĐẦY ĐỦ) =================
router.get('/xe', async (req, res) => {
  const kq = await truyVan('SELECT * FROM xe ORDER BY id DESC');
  res.json(kq.rows);
});

router.post('/xe', async (req, res) => {
  try {
    const { bienSo, sucChua, hanDangKiem, hangGplxYeuCau } = req.body;
    if (
      hangGplxYeuCau != null &&
      hangGplxYeuCau !== '' &&
      !HANG_GPLX_HOP_LE.has(hangGplxYeuCau)
    ) {
      return res.status(400).json({ loi: 'Hạng GPLX yêu cầu cho xe không hợp lệ.' });
    }
    const kq = await truyVan(
      `INSERT INTO xe (bien_so, suc_chua, han_dang_kiem, hang_gplx_yeu_cau)
       VALUES ($1, $2, $3, $4) RETURNING *`,
      [bienSo, sucChua, hanDangKiem, hangGplxYeuCau || null]
    );
    res.status(201).json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.put('/xe/:id', async (req, res) => {
  try {
    const { bienSo, sucChua, hanDangKiem, hangGplxYeuCau } = req.body;
    if (
      hangGplxYeuCau != null &&
      hangGplxYeuCau !== '' &&
      !HANG_GPLX_HOP_LE.has(hangGplxYeuCau)
    ) {
      return res.status(400).json({ loi: 'Hạng GPLX yêu cầu cho xe không hợp lệ.' });
    }
    const kq = await truyVan(
      `UPDATE xe
       SET bien_so = $1, suc_chua = $2, han_dang_kiem = $3, hang_gplx_yeu_cau = $4
       WHERE id = $5 RETURNING *`,
      [bienSo, sucChua, hanDangKiem, hangGplxYeuCau || null, req.params.id]
    );
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy xe' });
    res.json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.delete('/xe/:id', async (req, res) => {
  try {
    await truyVan('DELETE FROM xe WHERE id = $1', [req.params.id]);
    res.json({ thongBao: 'Đã xóa xe' });
  } catch (e) { guiLoiTuException(res, e); }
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
  try {
    if (!laIdDuong(req.params.id)) {
      return res.status(400).json({ loi: 'Mã tuyến không hợp lệ.' });
    }
    const kq = await truyVan('SELECT * FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu ASC', [req.params.id]);
    const chieu = req.query.chieu === 'TRA_CHIEU' ? 'TRA_CHIEU' : 'DON_SANG';
    const dsDiem = await boSungToaDoDiemDung(kq.rows);
    res.json(dsDiem.map((diem) => ganGioTheoChieu(diem, chieu)));
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.get('/tuyen/:id/duong-di', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã tuyến không hợp lệ.' });
  }
  try {
    const ketQua = await truyVan(
      `SELECT id, thu_tu, ten, vi_do, kinh_do, goong_place_id
       FROM diem_dung
       WHERE tuyen_id = $1
       ORDER BY thu_tu ASC`,
      [req.params.id],
    );
    if (ketQua.rows.length === 0) {
      return res.status(409).json({ loi: 'Tuyến chưa có điểm dừng để vẽ đường đi.' });
    }
    const diemDung = await boSungToaDoDiemDung(ketQua.rows);
    const diemThieuToaDo = diemDung.find(
      (diem) =>
        !laToaDo(diem.vi_do, -90, 90) ||
        !laToaDo(diem.kinh_do, -180, 180),
    );
    if (diemThieuToaDo) {
      return res.status(409).json({
        loi: `Điểm dừng ${diemThieuToaDo.thu_tu}. ${diemThieuToaDo.ten} chưa có tọa độ hợp lệ.`,
      });
    }
    if (diemDung.length === 1) {
      return res.json({
        segments: [],
        legs: [],
        distanceMeters: 0,
        durationSeconds: 0,
      });
    }

    const [diemXuatPhat, ...cacDiemDen] = diemDung;
    const duongDi = await goongMaps.layChiDuong(
      {
        viDo: Number(diemXuatPhat.vi_do),
        kinhDo: Number(diemXuatPhat.kinh_do),
      },
      cacDiemDen.map((diem) => ({
        viDo: Number(diem.vi_do),
        kinhDo: Number(diem.kinh_do),
      })),
    );
    res.json(duongDi);
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/tuyen', async (req, res) => {
  try {
    const { tenTuyen, xeId, taiXeId, baoMauId, danhSachDiemDung } = req.body;
    let diemDungDaChuanHoa = null;
    if (Array.isArray(danhSachDiemDung)) {
      diemDungDaChuanHoa = [];
      for (const dd of danhSachDiemDung) {
        const viTri = await xacDinhViTriDiemDung(dd);
        if (viTri.loi) return res.status(400).json({ loi: viTri.loi });
        const gio = docGioDiemDung(dd);
        if (!gio.ok) return res.status(400).json({ loi: gio.loi });
        diemDungDaChuanHoa.push({ ...dd, ...viTri, ...gio });
      }
    }
    const tuyen = await trongGiaoDich(async (client) => {
      if (
        !(await taiXeDangHoatDong(client, taiXeId)) ||
        !(await baoMauDangHoatDong(client, baoMauId))
      ) {
        throw loiPhanCongKhongHoatDong();
      }
      const eligibility = await kiemTraTaiXeChoXe(client, taiXeId, xeId, {
        choPhepGiaiDoanRasoat: true,
      });
      if (!eligibility.duDieuKien) {
        throw loiTaiXeChuaDuDieuKien(eligibility.lyDo);
      }
      const r = await client.query(
        `INSERT INTO tuyen (ten_tuyen, xe_id, tai_xe_id, bao_mau_id)
         VALUES ($1, $2, $3, $4)
         RETURNING id, ten_tuyen, xe_id, tai_xe_id, bao_mau_id`,
        [tenTuyen, xeId, taiXeId, baoMauId || null]
      );
      if (Array.isArray(diemDungDaChuanHoa)) {
        for (const dd of diemDungDaChuanHoa) {
          await client.query(
            `INSERT INTO diem_dung
               (tuyen_id, thu_tu, ten, vi_do, kinh_do, gio_du_kien,
                gio_du_kien_don_sang, gio_du_kien_tra_chieu, goong_place_id, dia_chi)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
            [
              r.rows[0].id,
              dd.thuTu,
              dd.ten,
              dd.viDo,
              dd.kinhDo,
              dd.legacyProvided ? dd.legacyVal : (dd.donVal ?? dd.traVal ?? null),
              dd.donProvided ? dd.donVal : null,
              dd.traProvided ? dd.traVal : null,
              dd.placeId,
              dd.diaChi,
            ]
          );
        }
      }
      const nguoiNhan = await nguoiNhanPhanCong(client, taiXeId, baoMauId);
      await taoThongBaoPhanCong(client, {
        tuyenId: r.rows[0].id,
        phienBan: 1,
        loai: 'ASSIGNMENT_CREATED',
        tenTuyen,
        nguoiNhanIds: nguoiNhan,
      });
      return r.rows[0];
    });
    res.status(201).json(tuyen);
  } catch (e) { guiLoiTuException(res, e); }
});

router.put('/tuyen/:id', async (req, res) => {
  try {
    const { tenTuyen, xeId, taiXeId, baoMauId } = req.body;
    const kq = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        'SELECT * FROM tuyen WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!hienTai.rows[0]) throw loiKhongTimThay('tuyến');

      if (
        !(await taiXeDangHoatDong(client, taiXeId)) ||
        !(await baoMauDangHoatDong(client, baoMauId))
      ) {
        throw loiPhanCongKhongHoatDong();
      }
      const cu = hienTai.rows[0];
      const baoMauMoi = baoMauId || null;
      const thayDoiPhanCong =
        Number(cu.xe_id) !== Number(xeId) ||
        Number(cu.tai_xe_id) !== Number(taiXeId) ||
        (cu.bao_mau_id == null ? null : Number(cu.bao_mau_id)) !==
          (baoMauMoi == null ? null : Number(baoMauMoi));
      if (thayDoiPhanCong) {
        const eligibility = await kiemTraTaiXeChoXe(client, taiXeId, xeId, {
          choPhepGiaiDoanRasoat: true,
        });
        if (!eligibility.duDieuKien) {
          throw loiTaiXeChuaDuDieuKien(eligibility.lyDo);
        }
      }
      const phienBan = thayDoiPhanCong
        ? Number(cu.phien_ban_phan_cong || 1) + 1
        : Number(cu.phien_ban_phan_cong || 1);

      const capNhat = await client.query(
        `UPDATE tuyen
         SET ten_tuyen = $1, xe_id = $2, tai_xe_id = $3, bao_mau_id = $4,
             phien_ban_phan_cong = $5
         WHERE id = $6
         RETURNING id, ten_tuyen, xe_id, tai_xe_id, bao_mau_id`,
        [tenTuyen, xeId, taiXeId, baoMauMoi, phienBan, req.params.id],
      );

      if (thayDoiPhanCong) {
        const nguoiNhan = await nguoiNhanPhanCong(client, taiXeId, baoMauMoi);
        await taoThongBaoPhanCong(client, {
          tuyenId: capNhat.rows[0].id,
          phienBan,
          loai: 'ASSIGNMENT_CHANGED',
          tenTuyen,
          nguoiNhanIds: nguoiNhan,
        });
      }
      return capNhat;
    });
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy tuyến' });
    res.json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.put('/tuyen/:tuyenId/diem-dung/:diemDungId', async (req, res) => {
  const { tuyenId, diemDungId } = req.params;
  if (!laIdDuong(tuyenId) || !laIdDuong(diemDungId)) {
    return res.status(400).json({ loi: 'Ma tuyen hoac diem dung khong hop le' });
  }

  const body = req.body || {};
  const { thuTu, ten } = body;

  if (!laSoNguyenDuong(thuTu)) {
    return res.status(400).json({ loi: 'thuTu phai la so nguyen duong' });
  }
  if (typeof ten !== 'string' || ten.trim() === '') {
    return res.status(400).json({ loi: 'ten khong duoc de trong' });
  }
  const gio = docGioDiemDung(body, { batBuoc: true });
  if (!gio.ok) {
    return res.status(400).json({ loi: gio.loi });
  }

  const soTuyenId = Number(tuyenId);
  const soDiemDungId = Number(diemDungId);
  const soThuTu = Number(thuTu);
  const tenDiemDung = ten.trim();

  try {
    const viTri = await xacDinhViTriDiemDung(body);
    if (viTri.loi) return res.status(400).json({ loi: viTri.loi });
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
         SET thu_tu = $1, ten = $2, vi_do = $3, kinh_do = $4,
             gio_du_kien = CASE WHEN $5::boolean THEN $6::varchar ELSE gio_du_kien END,
             gio_du_kien_don_sang = CASE WHEN $7::boolean THEN $8::varchar ELSE gio_du_kien_don_sang END,
             gio_du_kien_tra_chieu = CASE WHEN $9::boolean THEN $10::varchar ELSE gio_du_kien_tra_chieu END,
             goong_place_id = $11, dia_chi = $12, google_place_id = NULL
         WHERE id = $13 AND tuyen_id = $14
         RETURNING *`,
        [
          soThuTu,
          tenDiemDung,
          viTri.viDo,
          viTri.kinhDo,
          gio.legacyProvided,
          gio.legacyVal ?? null,
          gio.donProvided,
          gio.donVal ?? null,
          gio.traProvided,
          gio.traVal ?? null,
          viTri.placeId,
          viTri.diaChi,
          soDiemDungId,
          soTuyenId,
        ]
      );
      return ganGioTheoChieu(capNhat.rows[0], body.chieu);
    });
    res.json(kq);
  } catch (e) {
    guiLoiTuException(res, e);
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
    const chieu = req.body?.chieu === 'TRA_CHIEU' ? 'TRA_CHIEU' : 'DON_SANG';
    const dsDiem = await boSungToaDoDiemDung(diemDungSapXep);
    res.json(dsDiem.map((diem) => ganGioTheoChieu(diem, chieu)));
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/tuyen/:tuyenId/diem-dung', async (req, res) => {
  const { tuyenId } = req.params;
  if (!laIdDuong(tuyenId)) {
    return res.status(400).json({ loi: 'Ma tuyen khong hop le' });
  }

  const body = req.body || {};
  const { thuTu, ten } = body;
  const coThuTu = thuTu !== undefined && thuTu !== null && thuTu !== '';

  if (coThuTu && !laSoNguyenDuong(thuTu)) {
    return res.status(400).json({ loi: 'thuTu phai la so nguyen duong' });
  }
  if (typeof ten !== 'string' || ten.trim() === '') {
    return res.status(400).json({ loi: 'ten khong duoc de trong' });
  }
  const gio = docGioDiemDung(body);
  if (!gio.ok) {
    return res.status(400).json({ loi: gio.loi });
  }

  const soTuyenId = Number(tuyenId);
  const tenDiemDung = ten.trim();
  let soThuTu = coThuTu ? Number(thuTu) : null;

  try {
    const viTri = await xacDinhViTriDiemDung(body);
    if (viTri.loi) return res.status(400).json({ loi: viTri.loi });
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

      if (!coThuTu) {
        const thuTuTiepTheo = await client.query(
          'SELECT COALESCE(MAX(thu_tu), 0) + 1 AS thu_tu FROM diem_dung WHERE tuyen_id = $1',
          [soTuyenId],
        );
        soThuTu = Number(thuTuTiepTheo.rows?.[0]?.thu_tu ?? 1);
      } else {
        const trungThuTu = await client.query(
          'SELECT id FROM diem_dung WHERE tuyen_id = $1 AND thu_tu = $2',
          [soTuyenId, soThuTu],
        );
        if (trungThuTu.rows[0]) {
          const loi = new Error('Thu tu diem dung da ton tai trong tuyen');
          loi.trangThai = 409;
          throw loi;
        }
      }

      const chen = await client.query(
        `INSERT INTO diem_dung
           (tuyen_id, thu_tu, ten, vi_do, kinh_do, gio_du_kien,
            gio_du_kien_don_sang, gio_du_kien_tra_chieu, goong_place_id, dia_chi)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
         RETURNING *`,
        [
          soTuyenId,
          soThuTu,
          tenDiemDung,
          viTri.viDo,
          viTri.kinhDo,
          gio.legacyProvided ? gio.legacyVal : (gio.donVal ?? gio.traVal ?? null),
          gio.donProvided ? gio.donVal ?? null : null,
          gio.traProvided ? gio.traVal ?? null : null,
          viTri.placeId,
          viTri.diaChi,
        ],
      );
      return ganGioTheoChieu(chen.rows[0], body.chieu);
    });
    res.status(201).json(kq);
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.delete('/tuyen/:tuyenId/diem-dung/:diemDungId', async (req, res) => {
  const { tuyenId, diemDungId } = req.params;
  if (!laIdDuong(tuyenId) || !laIdDuong(diemDungId)) {
    return res.status(400).json({ loi: 'Ma tuyen hoac diem dung khong hop le' });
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
        const loi = new Error('Khong tim thay tuyen');
        loi.trangThai = 404;
        throw loi;
      }

      const xoa = await client.query(
        'DELETE FROM diem_dung WHERE id = $1 AND tuyen_id = $2 RETURNING id',
        [soDiemDungId, soTuyenId],
      );
      if (!xoa.rows[0]) {
        const loi = new Error('Khong tim thay diem dung');
        loi.trangThai = 404;
        throw loi;
      }

      const conLai = await client.query(
        'SELECT id, thu_tu FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu, id',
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
    res.json({ thongBao: 'Da xoa diem dung' });
  } catch (e) {
    if (e.code === '23503') {
      return res.status(409).json({
        loi: 'Khong the xoa diem dung dang duoc dang ky hoac diem danh.',
      });
    }
    guiLoiTuException(res, e);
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
  } catch (e) { guiLoiTuException(res, e); }
});

// ================= 4. HỌC SINH, CHUYẾN ĐI & GIÁM SÁT =================
router.get('/hoc-sinh', async (req, res) => {
  const kq = await truyVan(`
    SELECT hs.*, l.ten_lop, tr.ten AS ten_truong,
      ph.id AS phu_huynh_id,
      ph.ho_ten AS phu_huynh_ho_ten,
      ph.email AS phu_huynh_email
    FROM hoc_sinh hs
    JOIN lop l ON hs.lop_id = l.id
    JOIN truong tr ON l.truong_id = tr.id
    LEFT JOIN phu_huynh_hoc_sinh phhs ON phhs.hoc_sinh_id = hs.id
    LEFT JOIN nguoi_dung ph ON ph.id = phhs.phu_huynh_id
    ORDER BY hs.id DESC
  `);
  res.json(kq.rows);
});

router.get('/lop', async (req, res) => {
  const kq = await truyVan(`
    SELECT l.id, l.ten_lop, tr.ten AS ten_truong
    FROM lop l
    JOIN truong tr ON tr.id = l.truong_id
    ORDER BY tr.ten ASC, l.ten_lop ASC, l.id ASC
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
  } catch (e) { guiLoiTuException(res, e); }
});

// Báo nghỉ chỉ miễn yêu cầu điểm danh khi quản lý chấp nhận rõ ràng.
// Route: GET /api/quan-ly/bao-nghi, PATCH /api/quan-ly/bao-nghi/:id/duyet
async function taoThongBaoBaoNghi(client, baoNghi, daChapNhan) {
  const [phuHuynh, hocSinh] = await Promise.all([
    client.query(
      'SELECT phu_huynh_id FROM phu_huynh_hoc_sinh WHERE hoc_sinh_id = $1',
      [baoNghi.hoc_sinh_id],
    ),
    client.query('SELECT ho_ten FROM hoc_sinh WHERE id = $1', [baoNghi.hoc_sinh_id]),
  ]);
  const tenHocSinh = hocSinh.rows?.[0]?.ho_ten || 'học sinh';
  const tieuDe = daChapNhan
    ? 'Báo nghỉ đã được chấp nhận'
    : 'Báo nghỉ đã bị từ chối';
  const noiDung = daChapNhan
    ? `Nhà trường đã chấp nhận báo nghỉ của ${tenHocSinh} ngày ${baoNghi.ngay}.`
    : `Nhà trường đã từ chối báo nghỉ của ${tenHocSinh} ngày ${baoNghi.ngay}.`;
  const loaiSuKien = daChapNhan ? SU_KIEN.ABSENCE_APPROVED : SU_KIEN.ABSENCE_REJECTED;
  for (const hang of phuHuynh.rows ?? []) {
    const nguoiNhanId = Number(hang.phu_huynh_id);
    if (!Number.isSafeInteger(nguoiNhanId) || nguoiNhanId < 1) continue;
    const daTat = await client.query(`
      SELECT 1 FROM thong_bao_cai_dat
      WHERE nguoi_dung_id = $1 AND loai_su_kien = $2 AND bat = FALSE
    `, [nguoiNhanId, loaiSuKien]);
    const kq = await client.query(`
      INSERT INTO thong_bao (
        nguoi_nhan_id, hoc_sinh_id, chuyen_di_id, loai_su_kien,
        tieu_de, noi_dung, khoa_chong_trung
      ) VALUES ($1, $2, NULL, $3, $4, $5, $6)
      ON CONFLICT (khoa_chong_trung) DO NOTHING
      RETURNING id
    `, [
      nguoiNhanId,
      baoNghi.hoc_sinh_id,
      loaiSuKien,
      tieuDe,
      noiDung,
      `${nguoiNhanId}:bao-nghi:${baoNghi.id}:${baoNghi.duyet_luc ?? 'x'}:${loaiSuKien}`,
    ]);
    const daChen = kq.rows?.[0];
    if (daChen?.id) {
      baoThayDoiHopThu(client, [nguoiNhanId]);
      if (daTat.rows?.length) continue;
      await taoOutboxTuThongBaoCu(client, {
        loaiNguon: 'PHU_HUYNH',
        nguonId: daChen.id,
        nguoiNhanId,
        vaiTro: 'PHU_HUYNH',
        loaiSuKien,
        tieuDe,
        noiDung,
        duLieu: {
          manHinh: 'hocSinh',
          hocSinhId: baoNghi.hoc_sinh_id,
          ngay: baoNghi.ngay,
        },
        thongBaoHopThu: false,
      });
    }
  }
}

router.get('/bao-nghi', async (req, res) => {
  const { ngay } = req.query;
  if (ngay !== undefined && !laNgayIsoHopLe(ngay)) {
    return res.status(400).json({ loi: 'ngay khong hop le' });
  }
  try {
    const kq = await truyVan(`
      SELECT bn.*, hs.ma_hs, hs.ho_ten, l.ten_lop
      FROM bao_nghi bn
      JOIN hoc_sinh hs ON hs.id = bn.hoc_sinh_id
      JOIN lop l ON l.id = hs.lop_id
      WHERE ($1::date IS NULL OR bn.ngay = $1::date)
      ORDER BY bn.ngay DESC, bn.id DESC
    `, [ngay ?? null]);
    res.json(kq.rows);
  } catch (e) { guiLoiTuException(res, e); }
});

router.patch('/bao-nghi/:id/duyet', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Ma bao nghi khong hop le' });
  }
  const daChapNhan = req.body?.daChapNhan;
  if (typeof daChapNhan !== 'boolean') {
    return res.status(400).json({ loi: 'daChapNhan phai la boolean' });
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        'SELECT bn.* FROM bao_nghi bn WHERE bn.id = $1 FOR UPDATE',
        [req.params.id],
      );
      const baoNghi = hienTai.rows[0];
      if (!baoNghi) {
        const loi = new Error('Không tìm thấy báo nghỉ');
        loi.trangThai = 404;
        throw loi;
      }
      if (baoNghi.trang_thai !== 'PENDING') {
        const loi = new Error('Báo nghỉ này đã được xử lý');
        loi.trangThai = 409;
        throw loi;
      }
      const capNhat = await client.query(
        `UPDATE bao_nghi
         SET da_chap_nhan = $1,
             trang_thai = $2,
             duyet_boi = $3,
             duyet_luc = NOW()
         WHERE id = $4
         RETURNING *`,
        [daChapNhan, daChapNhan ? 'APPROVED' : 'REJECTED', req.nguoiDung.id, req.params.id],
      );
      if (!capNhat.rows[0]) {
        const loi = new Error('Không tìm thấy báo nghỉ');
        loi.trangThai = 404;
        throw loi;
      }
      await taoThongBaoBaoNghi(client, capNhat.rows[0], daChapNhan);
      return capNhat;
    });
    res.json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.patch('/bao-nghi/:id/chap-nhan', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Ma bao nghi khong hop le' });
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const hienTai = await client.query(
        'SELECT bn.* FROM bao_nghi bn WHERE bn.id = $1 FOR UPDATE',
        [req.params.id],
      );
      const baoNghi = hienTai.rows[0];
      if (!baoNghi) {
        const loi = new Error('Không tìm thấy báo nghỉ');
        loi.trangThai = 404;
        throw loi;
      }
      if (baoNghi.trang_thai !== 'PENDING') {
        const loi = new Error('Báo nghỉ này đã được xử lý');
        loi.trangThai = 409;
        throw loi;
      }
      const capNhat = await client.query(
        `UPDATE bao_nghi
         SET da_chap_nhan = TRUE,
             trang_thai = 'APPROVED',
             duyet_boi = $1,
             duyet_luc = NOW()
         WHERE id = $2
         RETURNING *`,
        [req.nguoiDung.id, req.params.id],
      );
      if (!capNhat.rows[0]) {
        const loi = new Error('Không tìm thấy báo nghỉ');
        loi.trangThai = 404;
        throw loi;
      }
      await taoThongBaoBaoNghi(client, capNhat.rows[0], true);
      return capNhat;
    });
    res.json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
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
        dd.ten AS ten_diem_dung, dd.thu_tu AS thu_tu_diem_dung,
        dd.gio_du_kien_don_sang, dd.gio_du_kien_tra_chieu,
        COALESCE(
          CASE WHEN dk.chieu IN ('TRA', 'TRA_CHIEU')
            THEN dd.gio_du_kien_tra_chieu::text
            ELSE dd.gio_du_kien_don_sang::text END,
          NULLIF(LEFT(dd.gio_du_kien::text, 5), '')
        ) AS gio_du_kien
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
    guiLoiTuException(res, e);
  }
});

router.post('/dang-ky-tuyen', async (req, res) => {
  const { hocSinhId, tuyenId, diemDungId, chieu } = req.body || {};
  if (
    !laSoNguyenDuong(hocSinhId) ||
    !laSoNguyenDuong(tuyenId) ||
    !laSoNguyenDuong(diemDungId) ||
    !DS_CHIEU.includes(chieu)
  ) {
    return res.status(400).json({ loi: 'Thông tin đăng ký không hợp lệ.' });
  }

  try {
    const kq = await trongGiaoDich(async (client) => {
      // Điểm dừng phải thuộc đúng tuyến; nếu không, chặn trước khi ghi đăng ký.
      const diemDung = await client.query(
        'SELECT 1 FROM diem_dung WHERE id = $1 AND tuyen_id = $2',
        [diemDungId, tuyenId],
      );
      if (!diemDung.rows[0]) {
        const loi = new Error('Điểm dừng không thuộc tuyến đã chọn');
        loi.trangThai = 400;
        throw loi;
      }
      return client.query(`
        INSERT INTO dang_ky_tuyen (hoc_sinh_id, tuyen_id, diem_dung_id, chieu)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (hoc_sinh_id, chieu) DO UPDATE SET tuyen_id = $2, diem_dung_id = $3
        RETURNING *
      `, [hocSinhId, tuyenId, diemDungId, chieu]);
    });
    res.status(201).json(kq.rows[0]);
  } catch (e) {
    if (e.code === '23514') {
      return res.status(409).json({
        loi: 'Không thể thay đổi đăng ký tuyến khi tuyến đang có chuyến chạy.',
      });
    }
    guiLoiTuException(res, e);
  }
});

router.post('/chuyen-di/:id/chot', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }

  try {
    const chuyen = await trongGiaoDich(async (client) => {
      const khoa = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [Number(req.params.id)],
      );
      const hienTai = khoa.rows[0];
      if (!hienTai) {
        const loi = new Error('Không tìm thấy chuyến đi.');
        loi.trangThai = 404;
        throw loi;
      }
      if (hienTai.trang_thai !== 'CHUA_CHAY' || hienTai.chot_luc != null) {
        const loi = new Error('Chỉ có thể chốt chuyến chưa chạy và chưa được chốt.');
        loi.trangThai = 409;
        throw loi;
      }

      await client.query('SELECT id FROM tuyen WHERE id = $1 FOR UPDATE', [
        hienTai.tuyen_id,
      ]);
      const tuyen = await client.query(`
        SELECT t.id, t.ten_tuyen, t.xe_id, x.bien_so,
          t.tai_xe_id, t.bao_mau_id
        FROM tuyen t
        JOIN xe x ON x.id = t.xe_id
        WHERE t.id = $1
      `, [hienTai.tuyen_id]);
      if (!tuyen.rows[0]) {
        const loi = new Error('Không tìm thấy cấu hình tuyến của chuyến.');
        loi.trangThai = 409;
        throw loi;
      }

      const diemDung = await client.query(
        'SELECT * FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu, id',
        [hienTai.tuyen_id],
      );
      if (diemDung.rows.length === 0) {
        const loi = new Error('Không thể chốt chuyến chưa có điểm dừng.');
        loi.trangThai = 409;
        throw loi;
      }
      const diemThieuToaDo = diemDung.rows.find(
        (diem) =>
          !laToaDo(diem.vi_do, -90, 90) ||
          !laToaDo(diem.kinh_do, -180, 180),
      );
      if (diemThieuToaDo) {
        const loi = new Error(
          `Không thể chốt chuyến: điểm dừng ${diemThieuToaDo.thu_tu} chưa có tọa độ hợp lệ.`,
        );
        loi.trangThai = 409;
        throw loi;
      }

      const hocSinh = await client.query(`
        SELECT dk.hoc_sinh_id, dk.diem_dung_id, dk.chieu,
          hs.ma_hs, hs.ho_ten, hs.anh_url, l.ten_lop, tr.ten AS ten_truong,
          dd.ten AS ten_diem_dung, dd.thu_tu AS thu_tu_diem_dung,
          dd.gio_du_kien, dd.gio_du_kien_don_sang, dd.gio_du_kien_tra_chieu
        FROM dang_ky_tuyen dk
        JOIN hoc_sinh hs ON hs.id = dk.hoc_sinh_id
        JOIN lop l ON l.id = hs.lop_id
        JOIN truong tr ON tr.id = l.truong_id
        JOIN diem_dung dd ON dd.id = dk.diem_dung_id
        WHERE dk.tuyen_id = $1 AND dk.chieu = $2
        ORDER BY hs.ho_ten, hs.id
      `, [hienTai.tuyen_id, hienTai.chieu]);

      const cauHinh = {
        phien_ban: 1,
        tuyen: tuyen.rows[0],
        diemDung: diemDung.rows,
        hocSinh: hocSinh.rows,
      };
      const capNhat = await client.query(`
        UPDATE chuyen_di
        SET chot_luc = NOW(), chot_boi = $2, cau_hinh_chot = $3::jsonb
        WHERE id = $1 AND trang_thai = 'CHUA_CHAY' AND chot_luc IS NULL
        RETURNING *
      `, [Number(req.params.id), req.nguoiDung.id, JSON.stringify(cauHinh)]);
      if (!capNhat.rows[0]) {
        const loi = new Error('Chuyến đã thay đổi; hãy tải lại trước khi chốt.');
        loi.trangThai = 409;
        throw loi;
      }
      return capNhat.rows[0];
    });
    res.json(chuyen);
  } catch (e) {
    guiLoiTuException(res, e);
  }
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
    if (e.code === '23514') {
      return res.status(409).json({
        loi: 'Không thể thay đổi đăng ký tuyến khi tuyến đang có chuyến chạy.',
      });
    }
    guiLoiTuException(res, e);
  }
});

router.get('/chuyen-di/:id/yeu-cau-nhan-su', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  try {
    const requests = await truyVan(`
      SELECT q.*, nguoi_tao.ho_ten AS ten_nguoi_tao,
        nguoi_duyet.ho_ten AS ten_nguoi_duyet,
        bm_user.ho_ten AS ten_bao_mau
      FROM chuyen_di_quyet_dinh_nhan_su q
      JOIN nguoi_dung nguoi_tao ON nguoi_tao.id = q.nguoi_tao_id
      LEFT JOIN nguoi_dung nguoi_duyet ON nguoi_duyet.id = q.nguoi_duyet_id
      LEFT JOIN bao_mau bm ON bm.id = q.bao_mau_id
      LEFT JOIN nguoi_dung bm_user ON bm_user.id = bm.nguoi_dung_id
      WHERE q.chuyen_di_id = $1
      ORDER BY q.id DESC
    `, [req.params.id]);
    return res.json(requests.rows);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể tải lịch sử xử lý nhân sự chuyến.');
  }
});

router.post('/chuyen-di/:id/xu-ly-nhan-su', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  const { mode, baoMauId, lyDo } = req.body || {};
  const reason = typeof lyDo === 'string' ? lyDo.trim() : '';
  if (!['REPLACE', 'DRIVER_ONLY'].includes(mode)) {
    return res.status(400).json({ loi: 'Chọn thay bảo mẫu hoặc duyệt chế độ tài xế tự vận hành.' });
  }
  if (reason.length < 10 || reason.length > 500) {
    return res.status(400).json({ loi: 'Lý do cần từ 10 đến 500 ký tự.' });
  }
  if (mode === 'REPLACE' && !laSoNguyenDuong(baoMauId)) {
    return res.status(400).json({ loi: 'Chọn bảo mẫu thay thế hợp lệ.' });
  }

  try {
    const result = await trongGiaoDich(async (client) => {
      const locked = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [Number(req.params.id)],
      );
      const trip = locked.rows[0];
      if (!trip) return { status: 404 };
      if (trip.trang_thai !== 'CHUA_CHAY' || !trip.chot_luc) {
        return { status: 409, error: 'Chỉ xử lý nhân sự cho chuyến đã chốt và chưa bắt đầu.' };
      }
      const snapshot = typeof trip.cau_hinh_chot === 'string'
        ? JSON.parse(trip.cau_hinh_chot)
        : trip.cau_hinh_chot;
      const driverId = Number(snapshot?.tuyen?.tai_xe_id);
      if (!Number.isSafeInteger(driverId) || driverId < 1) {
        return { status: 409, error: 'Snapshot chuyến chưa có tài xế hợp lệ.' };
      }
      const driverActive = await client.query(`
        SELECT 1 FROM tai_xe tx
        JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
        WHERE tx.id = $1 AND nd.dang_hoat_dong = TRUE
      `, [driverId]);
      if (!driverActive.rows[0]) {
        return { status: 409, error: 'Tài xế trong snapshot không còn hoạt động.' };
      }

      let replacementId = null;
      if (mode === 'REPLACE') {
        replacementId = Number(baoMauId);
        const caregiver = await client.query(`
          SELECT nd.id
          FROM bao_mau bm
          JOIN nguoi_dung nd ON nd.id = bm.nguoi_dung_id
          WHERE bm.id = $1 AND nd.dang_hoat_dong = TRUE
            AND NOT EXISTS (
              SELECT 1 FROM don_nghi dn
              WHERE dn.nguoi_dung_id = nd.id
                AND dn.trang_thai IN ('PENDING', 'APPROVED')
                AND dn.tu_ngay <= $2 AND dn.den_ngay >= $2
            )
          FOR UPDATE OF bm
        `, [replacementId, trip.ngay]);
        if (!caregiver.rows[0]) {
          return {
            status: 409,
            error: 'Bảo mẫu thay thế không hoạt động hoặc có đơn nghỉ chờ duyệt/đã duyệt.',
          };
        }
        const conflict = await client.query(`
          SELECT 1
          FROM chuyen_di other_trip
          JOIN tuyen other_route ON other_route.id = other_trip.tuyen_id
          LEFT JOIN LATERAL (
            SELECT d.trang_thai, d.bao_mau_id
            FROM chuyen_di_quyet_dinh_nhan_su d
            WHERE d.chuyen_di_id = other_trip.id
              AND d.trang_thai IN ('REPLACED', 'DRIVER_ONLY')
            ORDER BY d.duyet_luc DESC, d.id DESC
            LIMIT 1
          ) decision ON TRUE
          WHERE other_trip.id <> $1
            AND other_trip.ngay = $2
            AND other_trip.chieu = $3
            AND other_trip.trang_thai IN ('CHUA_CHAY', 'DANG_CHAY')
            AND CASE
              WHEN decision.trang_thai = 'DRIVER_ONLY' THEN NULL
              WHEN decision.trang_thai = 'REPLACED' THEN decision.bao_mau_id
              ELSE COALESCE(
                NULLIF(other_trip.cau_hinh_chot->'tuyen'->>'bao_mau_id', '')::int,
                other_route.bao_mau_id
              )
            END = $4
          LIMIT 1
        `, [trip.id, trip.ngay, trip.chieu, replacementId]);
        if (conflict.rows[0]) {
          return {
            status: 409,
            error: 'Bảo mẫu thay thế đã được phân công cho một chuyến cùng ngày và chiều.',
          };
        }
      }

      const pending = await client.query(`
        SELECT id FROM chuyen_di_quyet_dinh_nhan_su
        WHERE chuyen_di_id = $1 AND trang_thai = 'PENDING'
        FOR UPDATE
      `, [trip.id]);
      const decidedStatus = mode === 'REPLACE' ? 'REPLACED' : 'DRIVER_ONLY';
      let decision;
      if (pending.rows[0]) {
        const updated = await client.query(`
          UPDATE chuyen_di_quyet_dinh_nhan_su
          SET trang_thai = $2, bao_mau_id = $3,
            ly_do_quyet_dinh = $4, nguoi_duyet_id = $5, duyet_luc = NOW()
          WHERE id = $1
          RETURNING *
        `, [
          pending.rows[0].id,
          decidedStatus,
          replacementId,
          reason,
          req.nguoiDung.id,
        ]);
        decision = updated.rows[0];
      } else {
        const inserted = await client.query(`
          INSERT INTO chuyen_di_quyet_dinh_nhan_su (
            chuyen_di_id, trang_thai, bao_mau_id, ly_do, ly_do_quyet_dinh,
            nguoi_tao_id, nguoi_duyet_id, duyet_luc
          ) VALUES ($1, $2, $3, $4, $4, $5, $5, NOW())
          RETURNING *
        `, [
          trip.id,
          decidedStatus,
          replacementId,
          reason,
          req.nguoiDung.id,
        ]);
        decision = inserted.rows[0];
      }
      const recipients = await client.query(`
        SELECT tx.nguoi_dung_id AS nguoi_dung_id
        FROM tai_xe tx
        WHERE tx.id = $1
        UNION
        SELECT bm.nguoi_dung_id
        FROM bao_mau bm
        WHERE bm.id = $2
      `, [driverId, replacementId]);
      await taoThongBaoHeThong(client, {
        nguoiNhanIds: recipients.rows.map((row) => Number(row.nguoi_dung_id)),
        loaiSuKien: SU_KIEN.ASSIGNMENT_CHANGED,
        tieuDe: mode === 'REPLACE'
          ? 'Đã thay bảo mẫu cho chuyến'
          : 'Đã duyệt tài xế tự vận hành',
        noiDung: `Quản lý đã cập nhật nhân sự cho chuyến ${trip.id}. ${reason}`,
        duLieu: {
          manHinh: 'chuyenDi',
          chuyenDiId: Number(trip.id),
          quyetDinhId: Number(decision.id),
        },
        khoaChongTrung: `chuyen-di-nhan-su:${decision.id}:duyet`,
      });
      return { decision };
    });
    if (result.status) {
      return res.status(result.status).json({ loi: result.error || 'Không thể tìm thấy chuyến.' });
    }
    return res.json(result.decision);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể xử lý nhân sự cho chuyến.');
  }
});

router.get('/tuyen/:id/chuyen-di/kiem-tra', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã tuyến không hợp lệ.' });
  }
  const ngayDoc = docNgayChuyen(req.query.ngay);
  if (ngayDoc.loi) return res.status(400).json({ loi: ngayDoc.loi });
  const chieuDoc = docChieuChuyen(req.query.chieu);
  if (chieuDoc.loi) return res.status(400).json({ loi: chieuDoc.loi });
  const tuyenId = Number(req.params.id);
  const ngay = ngayDoc.ngay;
  const chieu = chieuDoc.chieu;

  try {
    const dbWrap = { query: (sql, params) => truyVan(sql, params) };
    const tuyen = await docTuyenVaNhanSu(dbWrap, tuyenId);
    if (!tuyen) {
      return res.status(404).json({ loi: 'Không tìm thấy tuyến.' });
    }

    const [ngayKq, chuyenKq, diemKq, hocSinhKq, coNghiPhep] = await Promise.all([
      truyVan(
        "SELECT COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)::text AS ngay",
        [ngay],
      ),
      truyVan(`
        SELECT *
        FROM chuyen_di
        WHERE tuyen_id = $1
          AND ngay = COALESCE($2::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)
          AND chieu = $3
        LIMIT 1
      `, [tuyenId, ngay, chieu]),
      truyVan(`
        SELECT COUNT(*)::int AS so_diem_dung,
          COUNT(*) FILTER (
            WHERE vi_do BETWEEN -90 AND 90
              AND kinh_do BETWEEN -180 AND 180
          )::int AS so_diem_dung_co_toa_do
        FROM diem_dung
        WHERE tuyen_id = $1
      `, [tuyenId]),
      truyVan(
        'SELECT COUNT(*)::int AS so_hoc_sinh FROM dang_ky_tuyen WHERE tuyen_id = $1 AND chieu = $2',
        [tuyenId, chieu],
      ),
      tuyenCoNhanSuNghiPhep(dbWrap, tuyenId, ngay),
    ]);

    const chuyenHienCo = chuyenKq.rows[0] ?? null;
    const soDiemDung = diemKq.rows[0]?.so_diem_dung ?? 0;
    const soDiemDungCoToaDo = diemKq.rows[0]?.so_diem_dung_co_toa_do ?? 0;
    const soHocSinh = hocSinhKq.rows[0]?.so_hoc_sinh ?? 0;
    const thongTin = {
      tenTuyen: tuyen.ten_tuyen,
      bienSo: tuyen.bien_so,
      sucChua: tuyen.suc_chua,
      tenTaiXe: tuyen.ten_tai_xe,
      taiXeHoatDong: tuyen.tai_xe_hoat_dong === true,
      tenBaoMau: tuyen.ten_bao_mau ?? null,
      baoMauHoatDong:
        tuyen.bao_mau_id == null ? null : tuyen.bao_mau_hoat_dong === true,
      nhanSuHoatDong: tuyen.nhan_su_hoat_dong,
      soDiemDung,
      soDiemDungCoToaDo,
      soHocSinh,
      coNhanSuNghiPhep: coNghiPhep === true,
    };
    const lyDo = [];
    const canhBao = [];
    if (!tuyen.nhan_su_hoat_dong) {
      lyDo.push({
        ma: 'NHAN_SU_KHONG_HOAT_DONG',
        thongDiep: 'Tài xế hoặc bảo mẫu được phân công không còn hoạt động.',
      });
    }
    if (coNghiPhep) {
      lyDo.push({
        ma: 'NHAN_SU_NGHI_PHEP',
        thongDiep:
          'Nhân sự được phân công có nghỉ phép đã duyệt trong ngày này.',
      });
    }
    if (chuyenHienCo) {
      lyDo.push({
        ma: 'CHUYEN_DA_TON_TAI',
        thongDiep: 'Chuyến cho tuyến, ngày và chiều này đã tồn tại.',
      });
    }
    if (soDiemDung === 0) {
      canhBao.push({
        ma: 'THIEU_DIEM_DUNG',
        thongDiep: 'Tuyến chưa có điểm dừng; chưa thể chốt chuyến.',
      });
    } else if (soDiemDungCoToaDo < soDiemDung) {
      canhBao.push({
        ma: 'THIEU_TOA_DO',
        thongDiep:
          'Một số điểm dừng chưa có tọa độ hợp lệ; chưa thể chốt chuyến.',
      });
    }
    if (soHocSinh === 0) {
      canhBao.push({
        ma: 'CHUA_PHAN_CONG_HOC_SINH',
        thongDiep: 'Chưa có học sinh được phân công cho chiều này.',
      });
    }

    return res.json({
      tuyenId,
      ngay: ngayKq.rows[0]?.ngay ?? ngay,
      chieu,
      coTheTao: lyDo.length === 0,
      duDieuKienChot: soDiemDung > 0 && soDiemDungCoToaDo === soDiemDung,
      chuyenHienCo,
      lyDo,
      canhBao,
      thongTin,
    });
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/chuyen-di', async (req, res) => {
  const { tuyenId, ngay, chieu } = req.body || {};
  if (!laSoNguyenDuong(tuyenId)) {
    return res.status(400).json({ loi: 'Mã tuyến không hợp lệ.' });
  }
  const ngayDoc = docNgayChuyen(ngay);
  if (ngayDoc.loi) return res.status(400).json({ loi: ngayDoc.loi });
  const chieuDoc = docChieuChuyen(chieu);
  if (chieuDoc.loi) return res.status(400).json({ loi: chieuDoc.loi });
  const ngayChuan = ngayDoc.ngay;
  const chieuChuan = chieuDoc.chieu;
  const maTuyen = Number(tuyenId);

  try {
    const kq = await trongGiaoDich(async (client) => {
      // Khóa tuyến để tuần tự hóa với trigger thay đổi đăng ký tuyến.
      const khoa = await client.query(
        'SELECT id FROM tuyen WHERE id = $1 FOR UPDATE',
        [maTuyen],
      );
      if (!khoa.rows[0]) {
        const loi = new Error('Không tìm thấy tuyến.');
        loi.trangThai = 404;
        throw loi;
      }
      const tuyen = await client.query(`
        SELECT 1
        FROM tuyen t
        JOIN tai_xe tx ON tx.id = t.tai_xe_id
        JOIN nguoi_dung nd_tx ON nd_tx.id = tx.nguoi_dung_id
        LEFT JOIN bao_mau bm ON bm.id = t.bao_mau_id
        LEFT JOIN nguoi_dung nd_bm ON nd_bm.id = bm.nguoi_dung_id
        WHERE t.id = $1
          AND nd_tx.dang_hoat_dong = TRUE
          AND (t.bao_mau_id IS NULL OR nd_bm.dang_hoat_dong = TRUE)
      `, [maTuyen]);
      if (!tuyen.rows[0]) throw loiPhanCongKhongHoatDong();
      if (await tuyenCoNhanSuNghiPhep(client, maTuyen, ngayChuan)) {
        const loi = new Error(
          'Không thể tạo chuyến: nhân sự được phân công có nghỉ phép đã duyệt trong ngày này.',
        );
        loi.trangThai = 409;
        throw loi;
      }
      return client.query(`
        INSERT INTO chuyen_di (tuyen_id, ngay, chieu, trang_thai)
        VALUES ($1, COALESCE($2::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date), $3, 'CHUA_CHAY')
        RETURNING *
      `, [maTuyen, ngayChuan, chieuChuan]);
    });
    res.status(201).json(kq.rows[0]);
  } catch (e) {
    if (e.code === '23505') {
      const hienCo = await truyVan(`
        SELECT *
        FROM chuyen_di
        WHERE tuyen_id = $1
          AND ngay = COALESCE($2::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)
          AND chieu = $3
        LIMIT 1
      `, [maTuyen, ngayChuan, chieuChuan]).catch(() => ({ rows: [] }));
      return res.status(409).json({
        maLoi: 'CHUYEN_DA_TON_TAI',
        loi: 'Chuyến cho tuyến, ngày và chiều này đã tồn tại.',
        chuyen: hienCo.rows?.[0] ?? null,
      });
    }
    guiLoiTuException(res, e);
  }
});

router.get('/giam-sat', async (req, res) => {
  const ngay = req.query.ngay;
  if (ngay !== undefined && !laNgayIsoHopLe(ngay)) {
    return res.status(400).json({ loi: 'Ngày phải theo định dạng YYYY-MM-DD hợp lệ.' });
  }
  try {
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
    WHERE cd.ngay = COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)
    ORDER BY cd.id DESC
    `, [ngay || null]);
    res.json(chuyen.rows);
  } catch (error) {
    guiLoiTuException(res, error, 'Không thể tải danh sách chuyến giám sát.');
  }
});

router.get('/giam-sat/chuyen/:id/gps', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  try {
    const chuyen = await truyVan(
      'SELECT id FROM chuyen_di WHERE id = $1',
      [req.params.id],
    );
    if (!chuyen.rows[0]) {
      return res.status(404).json({ loi: 'Không tìm thấy chuyến đi.' });
    }
    const kq = await truyVan(`
      WITH points AS (
        SELECT id, vi_do, kinh_do, do_chinh_xac,
          COALESCE(thoi_diem_do, thoi_diem) AS thoi_diem,
          progress_m, cross_track_m,
          row_number() OVER (
            ORDER BY COALESCE(thoi_diem_do, thoi_diem), id
          ) AS seq,
          count(*) OVER () AS total_points
        FROM vi_tri_xe
        WHERE chuyen_di_id = $1
          AND chat_luong IS DISTINCT FROM 'GPS_KHONG_DU_TIN_CAY'
          AND is_mocked IS DISTINCT FROM TRUE
      )
      SELECT id, vi_do, kinh_do, do_chinh_xac, thoi_diem,
        progress_m, cross_track_m, seq, total_points
      FROM points
      WHERE seq = 1 OR seq = total_points OR
        MOD(
          seq - 1,
          GREATEST(1, CEIL(total_points::numeric / $2)::bigint)
        ) = 0
      ORDER BY seq
    `, [req.params.id, 5000]);
    const totalPoints = Number(kq.rows[0]?.total_points ?? 0);
    return res.json({
      chuyenDiId: Number(req.params.id),
      totalPoints,
      sampled: totalPoints > kq.rows.length,
      points: kq.rows.map((point) => ({
        id: Number(point.id),
        latitude: Number(point.vi_do),
        longitude: Number(point.kinh_do),
        accuracyMeters: point.do_chinh_xac == null
          ? null
          : Number(point.do_chinh_xac),
        recordedAt: point.thoi_diem,
        progressMeters: point.progress_m == null
          ? null
          : Number(point.progress_m),
        crossTrackMeters: point.cross_track_m == null
          ? null
          : Number(point.cross_track_m),
      })),
    });
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể tải lịch sử GPS chuyến đi.');
  }
});

// ================= 4.1. SỰ VỤ LỆCH TUYẾN & DUYỆT TUYẾN THAY THẾ =================
router.get('/giam-sat/su-vu', async (req, res) => {
  const { trangThai } = req.query;
  if (trangThai && typeof trangThai !== 'string') {
    return res.status(400).json({ loi: 'Bộ lọc trạng thái không hợp lệ.' });
  }
  try {
    const kq = await truyVan(`
      SELECT sv.*, cd.ngay, cd.chieu, cd.trang_thai AS chuyen_trang_thai,
        t.id AS tuyen_id, t.ten_tuyen, x.bien_so, nd.ho_ten AS ten_tai_xe,
        (
          SELECT row_to_json(yc.*)
          FROM yeu_cau_tuyen_thay_the yc
          WHERE yc.su_vu_id = sv.id
          ORDER BY yc.id DESC
          LIMIT 1
        ) AS yeu_cau
      FROM su_vu_lech_tuyen sv
      JOIN chuyen_di cd ON cd.id = sv.chuyen_di_id
      JOIN tuyen t ON t.id = cd.tuyen_id
      JOIN xe x ON x.id = t.xe_id
      LEFT JOIN tai_xe tx ON tx.id = t.tai_xe_id
      LEFT JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
      WHERE ($1::text IS NULL OR sv.trang_thai = $1)
      ORDER BY
        CASE WHEN sv.trang_thai NOT IN ('DA_HET_LECH', 'DA_DONG') THEN 0 ELSE 1 END,
        sv.id DESC
      LIMIT 200
    `, [trangThai ?? null]);
    return res.json(kq.rows);
  } catch (e) {
    return guiLoiTuException(res, e, 'Không thể tải danh sách sự vụ lệch tuyến.');
  }
});

router.get('/giam-sat/yeu-cau-tuyen', async (req, res) => {
  const trangThai = req.query.trangThai ?? 'CHO_DUYET';
  if (!['CHO_DUYET', 'DA_DUYET', 'TU_CHOI', 'DA_HUY', 'HET_HAN', 'TAT_CA'].includes(trangThai)) {
    return res.status(400).json({ loi: 'Bộ lọc trạng thái yêu cầu không hợp lệ.' });
  }
  try {
    const kq = await truyVan(`
      SELECT yc.*, cd.ngay, cd.chieu, cd.trang_thai AS chuyen_trang_thai,
        t.id AS tuyen_id, t.ten_tuyen, x.bien_so, nd.ho_ten AS ten_tai_xe,
        pb.phien_ban AS phien_ban_de_xuat, pb.tong_khoang_cach_m,
        pb.tong_thoi_gian_s, pb.segments AS tuyen_de_xuat_segments
      FROM yeu_cau_tuyen_thay_the yc
      JOIN chuyen_di cd ON cd.id = yc.chuyen_di_id
      JOIN tuyen t ON t.id = cd.tuyen_id
      JOIN xe x ON x.id = t.xe_id
      LEFT JOIN tai_xe tx ON tx.id = t.tai_xe_id
      LEFT JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
      LEFT JOIN phien_ban_tuyen pb ON pb.id = yc.phien_ban_de_xuat_id
      WHERE ($1::text = 'TAT_CA' OR yc.trang_thai = $1)
      ORDER BY
        CASE WHEN yc.trang_thai = 'CHO_DUYET' THEN 0 ELSE 1 END,
        yc.id DESC
      LIMIT 200
    `, [trangThai]);
    return res.json(kq.rows);
  } catch (e) {
    return guiLoiTuException(res, e, 'Không thể tải danh sách yêu cầu tuyến thay thế.');
  }
});

async function layChiTietYeuCauTuyen(yeuCauId) {
  const yeuCauKq = await truyVan(`
    SELECT yc.*, cd.ngay, cd.chieu, cd.trang_thai AS chuyen_trang_thai,
      t.id AS tuyen_id, t.ten_tuyen, x.bien_so, nd.ho_ten AS ten_tai_xe
    FROM yeu_cau_tuyen_thay_the yc
    JOIN chuyen_di cd ON cd.id = yc.chuyen_di_id
    JOIN tuyen t ON t.id = cd.tuyen_id
    JOIN xe x ON x.id = t.xe_id
    LEFT JOIN tai_xe tx ON tx.id = t.tai_xe_id
    LEFT JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
    WHERE yc.id = $1
  `, [yeuCauId]);
  const yeuCau = yeuCauKq.rows?.[0];
  if (!yeuCau) return null;
  const deXuatKq = await truyVan(
    'SELECT * FROM phien_ban_tuyen WHERE id = $1',
    [yeuCau.phien_ban_de_xuat_id],
  );
  const hienTaiKq = await truyVan(
    'SELECT * FROM phien_ban_tuyen WHERE id = $1',
    [yeuCau.phien_ban_hien_tai_id],
  );
  const quyetDinhKq = await truyVan(`
    SELECT qd.*, nd.ho_ten AS ten_admin
    FROM quyet_dinh_tuyen qd
    JOIN nguoi_dung nd ON nd.id = qd.admin_id
    WHERE qd.yeu_cau_id = $1
    ORDER BY qd.id ASC
  `, [yeuCauId]);
  const suVuKq = yeuCau.su_vu_id
    ? await truyVan('SELECT * FROM su_vu_lech_tuyen WHERE id = $1', [yeuCau.su_vu_id])
    : { rows: [] };
  return {
    yeuCau,
    suVu: suVuKq.rows?.[0] ?? null,
    phienBanHienTai: hienTaiKq.rows?.[0] ?? null,
    phienBanDeXuat: deXuatKq.rows?.[0] ?? null,
    quyetDinh: quyetDinhKq.rows || [],
  };
}

router.get('/kiem-tra-xe/ngoai-le', async (_req, res) => {
  try {
    const inspections = await truyVan(`
      SELECT cd.id AS chuyen_di_id, cd.ngay, cd.chieu,
        cd.trang_thai AS trang_thai_chuyen, t.ten_tuyen, x.bien_so,
        kx.cac_muc, kx.ghi_chu, kx.kiem_tra_luc,
        nd.ho_ten AS ten_tai_xe
      FROM kiem_tra_xe_chuyen kx
      JOIN chuyen_di cd ON cd.id = kx.chuyen_di_id
      JOIN tuyen t ON t.id = cd.tuyen_id
      JOIN xe x ON x.id = t.xe_id
      JOIN nguoi_dung nd ON nd.id = kx.nguoi_kiem_tra_id
      WHERE cd.trang_thai = 'CHUA_CHAY'
        AND kx.ngoai_le_boi IS NULL
        AND EXISTS (
          SELECT 1
          FROM jsonb_each(kx.cac_muc) AS muc(ten, dat)
          WHERE muc.dat = 'false'::jsonb
        )
      ORDER BY kx.kiem_tra_luc DESC
      LIMIT 300
    `);
    return res.json(inspections.rows);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể tải checklist xe cần duyệt.');
  }
});

router.get('/bao-cao-van-hanh', async (req, res) => {
  const trangThai = req.query.trangThai ?? 'TAT_CA';
  if (!['TAT_CA', 'MOI', 'DANG_XU_LY', 'DA_GIAI_QUYET'].includes(trangThai)) {
    return res.status(400).json({ loi: 'Trạng thái báo cáo không hợp lệ.' });
  }
  try {
    const reports = await truyVan(`
      SELECT bv.*, cd.ngay, cd.chieu, cd.trang_thai AS trang_thai_chuyen,
        t.ten_tuyen, x.bien_so, nd.ho_ten AS ten_nguoi_bao_cao,
        nd_xl.ho_ten AS ten_nguoi_xu_ly
      FROM bao_cao_van_hanh bv
      JOIN chuyen_di cd ON cd.id = bv.chuyen_di_id
      JOIN tuyen t ON t.id = cd.tuyen_id
      JOIN xe x ON x.id = t.xe_id
      JOIN nguoi_dung nd ON nd.id = bv.nguoi_bao_cao_id
      LEFT JOIN nguoi_dung nd_xl ON nd_xl.id = bv.xu_ly_boi
      WHERE $1::text = 'TAT_CA' OR bv.trang_thai = $1
      ORDER BY
        CASE bv.muc_do WHEN 'KHAN_CAP' THEN 0 WHEN 'CAO' THEN 1 ELSE 2 END,
        bv.id DESC
      LIMIT 300
    `, [trangThai]);
    return res.json(reports.rows);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể tải báo cáo vận hành.');
  }
});

router.patch('/bao-cao-van-hanh/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã báo cáo không hợp lệ.' });
  }
  const trangThai = req.body?.trangThai;
  const ketQua = typeof req.body?.ketQua === 'string'
    ? req.body.ketQua.trim()
    : '';
  if (
    !['DANG_XU_LY', 'DA_GIAI_QUYET'].includes(trangThai) ||
    (trangThai === 'DA_GIAI_QUYET' && (ketQua.length < 5 || ketQua.length > 1000)) ||
    (trangThai === 'DANG_XU_LY' && ketQua.length > 1000)
  ) {
    return res.status(400).json({ loi: 'Trạng thái hoặc ghi chú xử lý không hợp lệ.' });
  }
  try {
    const updated = await truyVan(`
      UPDATE bao_cao_van_hanh
      SET trang_thai = $2, ket_qua_xu_ly = NULLIF($3, ''),
          xu_ly_boi = $4, cap_nhat_luc = NOW()
      WHERE id = $1 AND trang_thai <> 'DA_GIAI_QUYET'
      RETURNING *
    `, [req.params.id, trangThai, ketQua, req.nguoiDung.id]);
    if (!updated.rows[0]) {
      return res.status(404).json({ loi: 'Không tìm thấy báo cáo chưa xử lý.' });
    }
    phatSuKienAdmin('bao_cao_van_hanh_cap_nhat', {
      baoCao: updated.rows[0],
    });
    return res.json(updated.rows[0]);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể cập nhật báo cáo vận hành.');
  }
});

router.get('/giam-sat/yeu-cau-tuyen/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã yêu cầu không hợp lệ.' });
  }
  try {
    const data = await layChiTietYeuCauTuyen(req.params.id);
    if (!data) return res.status(404).json({ loi: 'Không tìm thấy yêu cầu tuyến thay thế.' });
    return res.json(data);
  } catch (e) {
    return guiLoiTuException(res, e, 'Không thể tải chi tiết yêu cầu tuyến thay thế.');
  }
});

router.get('/giam-sat/su-vu/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã sự vụ không hợp lệ.' });
  }
  try {
    const suVuKq = await truyVan(`
      SELECT sv.*, cd.ngay, cd.chieu, cd.trang_thai AS chuyen_trang_thai,
        t.id AS tuyen_id, t.ten_tuyen, x.bien_so, nd.ho_ten AS ten_tai_xe
      FROM su_vu_lech_tuyen sv
      JOIN chuyen_di cd ON cd.id = sv.chuyen_di_id
      JOIN tuyen t ON t.id = cd.tuyen_id
      JOIN xe x ON x.id = t.xe_id
      LEFT JOIN tai_xe tx ON tx.id = t.tai_xe_id
      LEFT JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
      WHERE sv.id = $1
    `, [req.params.id]);
    const suVu = suVuKq.rows?.[0];
    if (!suVu) return res.status(404).json({ loi: 'Không tìm thấy sự vụ lệch tuyến.' });
    const yeuCauKq = await truyVan(`
      SELECT id FROM yeu_cau_tuyen_thay_the
      WHERE su_vu_id = $1
      ORDER BY id DESC
      LIMIT 1
    `, [req.params.id]);
    const chiTietYeuCau = yeuCauKq.rows?.[0]
      ? await layChiTietYeuCauTuyen(yeuCauKq.rows[0].id)
      : null;
    return res.json({
      suVu,
      yeuCau: chiTietYeuCau?.yeuCau ?? null,
      phienBanHienTai: chiTietYeuCau?.phienBanHienTai ?? null,
      phienBanDeXuat: chiTietYeuCau?.phienBanDeXuat ?? null,
      quyetDinh: chiTietYeuCau?.quyetDinh ?? [],
    });
  } catch (e) {
    return guiLoiTuException(res, e, 'Không thể tải chi tiết sự vụ lệch tuyến.');
  }
});

router.post('/giam-sat/yeu-cau-tuyen/:id/da-xem', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã yêu cầu không hợp lệ.' });
  }
  try {
    const ketQua = await trongGiaoDich((client) => xuLyQuyetDinh({
      yeuCauId: req.params.id,
      adminId: req.nguoiDung.id,
      adminVaiTro: req.nguoiDung.vaiTro,
      hanhDong: 'DA_XEM',
      ip: req.ip,
      db: client,
    }));
    phatSuKienAdmin('yeu_cau_da_xem', { yeuCau: ketQua.yeuCau, quyetDinh: ketQua.quyetDinh });
    return res.json(ketQua);
  } catch (e) {
    return guiLoiTuException(res, e, 'Không thể đánh dấu đã xem yêu cầu.');
  }
});

router.post('/giam-sat/yeu-cau-tuyen/:id/quyet-dinh', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã yêu cầu không hợp lệ.' });
  }
  const {
    hanhDong,
    phamVi,
    hieuLucDen,
    lyDo,
    idempotencyKey,
  } = req.body || {};
  if (!['DUYET', 'TU_CHOI', 'YEU_CAU_GIAI_TRINH'].includes(hanhDong)) {
    return res.status(400).json({ loi: 'Hành động quyết định không hợp lệ.' });
  }
  if (lyDo != null && (typeof lyDo !== 'string' || lyDo.length > 1000)) {
    return res.status(400).json({ loi: 'Lý do tối đa 1000 ký tự.' });
  }
  if (idempotencyKey != null && (typeof idempotencyKey !== 'string' || idempotencyKey.length > 160)) {
    return res.status(400).json({ loi: 'Idempotency key không hợp lệ.' });
  }
  try {
    const ketQua = await trongGiaoDich((client) => xuLyQuyetDinh({
      yeuCauId: req.params.id,
      adminId: req.nguoiDung.id,
      adminVaiTro: req.nguoiDung.vaiTro,
      hanhDong,
      phamVi: phamVi ?? null,
      hieuLucDen: hieuLucDen ?? null,
      lyDo: lyDo?.trim() || null,
      idempotencyKey: idempotencyKey ?? null,
      ip: req.ip,
      db: client,
    }));
    if (!ketQua.idempotent) {
      phatSuKienAdmin('yeu_cau_da_quyet_dinh', {
        yeuCau: ketQua.yeuCau,
        quyetDinh: ketQua.quyetDinh,
        phienBan: ketQua.phienBan ?? null,
      });
    }
    return res.json(ketQua);
  } catch (e) {
    return guiLoiTuException(res, e, 'Không thể ghi nhận quyết định tuyến thay thế.');
  }
});

// ================= 5. BÁO CÁO THỐNG KÊ =================
router.get('/thong-ke', async (req, res) => {
  const ngay = req.query.ngay || null;
  const kq = await truyVan(`
    SELECT
      (SELECT COUNT(*)::int FROM xe) AS tong_xe,
      (SELECT COUNT(*)::int FROM tuyen) AS tong_tuyen,
      (SELECT COUNT(*)::int FROM hoc_sinh) AS tong_hoc_sinh,
      (SELECT COUNT(*)::int FROM chuyen_di WHERE ngay = COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)) AS tong_chuyen_ngay,
      (SELECT COUNT(*)::int FROM chuyen_di WHERE ngay = COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date) AND trang_thai = 'HOAN_THANH') AS chuyen_hoan_thanh,
      (SELECT COUNT(*)::int FROM bao_nghi WHERE ngay = COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)) AS so_bao_nghi,
      (SELECT COUNT(DISTINCT dd.hoc_sinh_id)::int FROM diem_danh dd
        JOIN chuyen_di cd ON dd.chuyen_di_id = cd.id
        WHERE cd.ngay = COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date) AND dd.su_kien = 'LEN_XE') AS so_da_len_xe
  `, [ngay]);
  res.json(kq.rows[0]);
});

// ================= 6. NGHỈ PHÉP NHÂN VIÊN (ADMIN) =================
// Route: GET /api/quan-ly/nghi-phep, PATCH /api/quan-ly/nghi-phep/:id/duyet
router.get('/nghi-phep', async (req, res) => {
  const { trangThai, nguoiDungId } = req.query;
  if (
    trangThai !== undefined &&
    !['PENDING', 'APPROVED', 'REJECTED'].includes(trangThai)
  ) {
    return res.status(400).json({ loi: 'trangThai khong hop le' });
  }
  if (nguoiDungId !== undefined && !laIdDuong(nguoiDungId)) {
    return res.status(400).json({ loi: 'nguoiDungId khong hop le' });
  }

  try {
    const kq = await truyVan(`
      SELECT dn.*, nd.ho_ten, nd.email, nd.vai_tro
      FROM don_nghi dn
      JOIN nguoi_dung nd ON nd.id = dn.nguoi_dung_id
      WHERE ($1::text IS NULL OR dn.trang_thai = $1)
        AND ($2::int IS NULL OR dn.nguoi_dung_id = $2)
      ORDER BY dn.id DESC
    `, [
      trangThai ?? null,
      nguoiDungId === undefined ? null : Number(nguoiDungId),
    ]);
    res.json(kq.rows);
  } catch (e) { guiLoiTuException(res, e); }
});

// Admin xem hộp thư phân công đã gửi cho nhân viên.
router.get('/thong-bao-nhan-vien', async (req, res) => {
  try {
    const kq = await truyVan(`
      SELECT tbn.*, nd.ho_ten AS ten_nguoi_nhan, nd.email,
        t.ten_tuyen, t.phien_ban_phan_cong
      FROM thong_bao_nhan_vien tbn
      JOIN nguoi_dung nd ON nd.id = tbn.nguoi_nhan_id
      LEFT JOIN tuyen t ON t.id = tbn.tuyen_id
      ORDER BY tbn.id DESC
    `);
    res.json(kq.rows);
  } catch (e) { guiLoiTuException(res, e); }
});

router.patch('/nghi-phep/:id/duyet', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Ma don nghi khong hop le' });
  }
  const trangThai = req.body?.trangThai;
  if (!['APPROVED', 'REJECTED'].includes(trangThai)) {
    return res.status(400).json({ loi: 'trangThai phai la APPROVED hoac REJECTED' });
  }

  try {
    const kq = await trongGiaoDich(async (client) => {
      const don = await client.query(`
        SELECT dn.*, nd.vai_tro
        FROM don_nghi dn
        JOIN nguoi_dung nd ON nd.id = dn.nguoi_dung_id
        WHERE dn.id = $1
        FOR UPDATE OF dn
      `, [req.params.id]);
      if (!don.rows[0]) {
        const loi = new Error('Không tìm thấy đơn nghỉ phép');
        loi.trangThai = 404;
        throw loi;
      }
      const donNghi = don.rows[0];
      if (donNghi.trang_thai !== 'PENDING') {
        const loi = new Error('Chỉ có thể duyệt đơn đang chờ');
        loi.trangThai = 409;
        throw loi;
      }

      if (trangThai === 'APPROVED') {
        const xungDot = await client.query(`
          SELECT 1
          FROM chuyen_di cd
          JOIN tuyen t ON t.id = cd.tuyen_id
          LEFT JOIN tai_xe tx ON tx.id = t.tai_xe_id
          LEFT JOIN bao_mau bm ON bm.id = t.bao_mau_id
          WHERE cd.ngay BETWEEN $1 AND $2
            AND cd.trang_thai <> 'HOAN_THANH'
            AND (
              ($4 = 'TAI_XE' AND tx.nguoi_dung_id = $3)
              OR ($4 = 'BAO_MAU' AND bm.nguoi_dung_id = $3)
            )
        `, [
          donNghi.tu_ngay,
          donNghi.den_ngay,
          donNghi.nguoi_dung_id,
          donNghi.vai_tro,
        ]);
        if (xungDot.rows[0]) {
          const loi = new Error(
            'Không thể duyệt: nhân viên còn chuyến chưa hoàn thành trong khoảng nghỉ. Hãy phân công lại tuyến trước.',
          );
          loi.trangThai = 409;
          throw loi;
        }
      }

      const capNhat = await client.query(
        `UPDATE don_nghi
         SET trang_thai = $1, nguoi_duyet_id = $2, duyet_luc = NOW()
         WHERE id = $3
         RETURNING *`,
        [trangThai, req.nguoiDung.id, req.params.id],
      );
      const donSauDuyet = capNhat.rows[0];
      await taoThongBaoHeThong(client, {
        nguoiNhanIds: [donNghi.nguoi_dung_id],
        loaiSuKien: trangThai === 'APPROVED' ? SU_KIEN.LEAVE_APPROVED : SU_KIEN.LEAVE_REJECTED,
        tieuDe: trangThai === 'APPROVED'
          ? 'Đơn nghỉ phép đã được duyệt'
          : 'Đơn nghỉ phép bị từ chối',
        noiDung: trangThai === 'APPROVED'
          ? `Đơn nghỉ phép từ ${donNghi.tu_ngay} đến ${donNghi.den_ngay} của bạn đã được duyệt.`
          : `Đơn nghỉ phép từ ${donNghi.tu_ngay} đến ${donNghi.den_ngay} của bạn bị từ chối.`,
        duLieu: {
          manHinh: 'nghiPhep',
          donNghiId: donSauDuyet?.id ?? donNghi.id,
        },
        khoaChongTrung: `don-nghi:${donNghi.id}:${trangThai}:${donSauDuyet?.duyet_luc ?? 'x'}`,
      });
      return capNhat;
    });
    res.json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

module.exports = router;
