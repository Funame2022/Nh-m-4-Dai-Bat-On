const express = require('express');
const { randomBytes } = require('node:crypto');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { phatCapNhatGps, phatSuKienAdmin } = require('../giamSatSocket');
const { taoThongBaoChoChuyen } = require('../thongBao');
const { SU_KIEN } = require('../thongBaoCatalog');
const { taoThongBaoChoVaiTro } = require('../thongBaoHeThong');
const { guiLoiTuException } = require('../apiErrors');
const { bamTokenQr, laTokenQrHopLe } = require('../studentQr');
const { boSungToaDoDiemDung } = require('../diemDungToaDo');
const goongMaps = require('../goongMaps');
const {
  layDanDuong,
  taoYeuCauThayThe,
} = require('../routeGuidance');
const {
  xuLyGpsAnToan,
  taoSuVu,
  taoCanhBao,
  laySuVuTheoLoaiDangHoatDong,
} = require('../routeMonitor');
const { taoUngVienCanhBaoDiemDungGan } = require('../nearStopAlert');
const { kiemTraTaiXeChoXe } = require('../staffEligibility');

const router = express.Router();
router.use(xacThuc, choPhep('TAI_XE', 'BAO_MAU', 'QUAN_LY'));

const CAC_MUC_KIEM_TRA_XE = Object.freeze([
  'lop_xe',
  'den_xe',
  'phanh',
  'day_an_toan',
  'cua_xe',
  'thiet_bi_khan_cap',
]);

const LOAI_BAO_CAO_VAN_HANH = new Set([
  'TRE_GIO',
  'CHUONG_NGAI',
  'HU_HONG_XE',
  'KHAN_CAP',
  'KHAC',
]);

const MUC_DO_BAO_CAO_VAN_HANH = new Set([
  'THAP',
  'TRUNG_BINH',
  'CAO',
  'KHAN_CAP',
]);

// Hàm kiểm tra người dùng có quyền thao tác trên chuyến đi này không
async function kiemTraQuyenChuyen(chuyenId, nguoiDung) {
  if (nguoiDung.vaiTro === 'QUAN_LY') return true;
  const trip = await truyVan(
    'SELECT * FROM chuyen_di WHERE id = $1',
    [chuyenId],
  );
  if (!trip.rows[0]) return false;
  const assigned = await layVaiTroDuocPhanCong({ query: truyVan }, trip.rows[0]);
  return assigned.rows.some(
    (item) => Number(item.nguoi_dung_id) === Number(nguoiDung.id),
  );
}

function ngayIsoHopLe(ngay) {
  if (typeof ngay !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(ngay)) {
    return false;
  }
  const parsed = new Date(`${ngay}T00:00:00.000Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === ngay;
}

function laNhanVienDieuHanh(vaiTro) {
  return vaiTro === 'TAI_XE' || vaiTro === 'BAO_MAU';
}

function laIdDuong(giaTri) {
  return typeof giaTri === 'string' && /^[1-9]\d*$/.test(giaTri) &&
    Number.isSafeInteger(Number(giaTri));
}

function laToaDoHopLe(giaTri, nhoNhat, lonNhat) {
  if (giaTri === null || giaTri === undefined || giaTri === '') return false;
  const so = Number(giaTri);
  return Number.isFinite(so) && so >= nhoNhat && so <= lonNhat;
}

function docCauHinhChot(chuyen) {
  const cauHinh = chuyen?.cau_hinh_chot;
  if (typeof cauHinh === 'string') {
    try {
      return JSON.parse(cauHinh);
    } catch (_) {
      return null;
    }
  }
  return cauHinh && typeof cauHinh === 'object' ? cauHinh : null;
}

async function layHocSinhChuaHoanTat(client, chuyenId) {
  const ketQua = await client.query(`
    SELECT hs.ho_ten,
      EXISTS(
        SELECT 1 FROM diem_danh dd1
        WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id
          AND dd1.su_kien = 'LEN_XE'
      ) AS da_len,
      EXISTS(
        SELECT 1 FROM diem_danh dd2
        WHERE dd2.chuyen_di_id = cd.id AND dd2.hoc_sinh_id = hs.id
          AND dd2.su_kien = 'XUONG_XE'
      ) AS da_xuong,
      EXISTS(
        SELECT 1 FROM bao_nghi bn
        WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay
          AND bn.da_chap_nhan = TRUE
      ) AS nghi_da_chap_nhan
    FROM chuyen_di cd
    JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
    JOIN hoc_sinh hs ON dk.hoc_sinh_id = hs.id
    WHERE cd.id = $1
      AND NOT (
        EXISTS(
          SELECT 1 FROM diem_danh dd1
          WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id
            AND dd1.su_kien = 'LEN_XE'
        )
        AND EXISTS(
          SELECT 1 FROM diem_danh dd2
          WHERE dd2.chuyen_di_id = cd.id AND dd2.hoc_sinh_id = hs.id
            AND dd2.su_kien = 'XUONG_XE'
        )
      )
      AND NOT (
        NOT EXISTS(
          SELECT 1 FROM diem_danh dd1
          WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id
            AND dd1.su_kien = 'LEN_XE'
        )
        AND EXISTS(
          SELECT 1 FROM bao_nghi bn
          WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay
            AND bn.da_chap_nhan = TRUE
        )
      )
  `, [chuyenId]);
  return ketQua.rows.map((hocSinh) =>
    `${hocSinh.ho_ten} (${hocSinh.da_len ? 'chưa xuống xe' : 'chưa điểm danh lên xe'})`,
  );
}

async function layVaiTroDuocPhanCong(client, chuyen) {
  const tuyenChot = docCauHinhChot(chuyen)?.tuyen;
  const coSnapshot = Boolean(tuyenChot);
  const [decision, routeStaff] = await Promise.all([
    client.query(`
      SELECT trang_thai, bao_mau_id
      FROM chuyen_di_quyet_dinh_nhan_su
      WHERE chuyen_di_id = $1
        AND trang_thai IN ('REPLACED', 'DRIVER_ONLY')
      ORDER BY duyet_luc DESC, id DESC
      LIMIT 1
    `, [chuyen.id]),
    coSnapshot
      ? Promise.resolve({ rows: [] })
      : client.query(`
          SELECT tai_xe_id, bao_mau_id
          FROM tuyen
          WHERE id = $1
        `, [chuyen.tuyen_id]),
  ]);
  const savedDriverId = Number(tuyenChot?.tai_xe_id);
  const taiXeId = coSnapshot
    ? savedDriverId
    : Number(routeStaff.rows[0]?.tai_xe_id);
  const savedCaregiverId = Number(tuyenChot?.bao_mau_id);
  let baoMauId = coSnapshot
    ? (Number.isSafeInteger(savedCaregiverId) && savedCaregiverId > 0
      ? savedCaregiverId
      : null)
    : Number(routeStaff.rows[0]?.bao_mau_id);
  if (decision.rows[0]) {
    baoMauId = decision.rows[0].trang_thai === 'REPLACED'
      ? Number(decision.rows[0].bao_mau_id)
      : null;
  }
  return client.query(`
    SELECT 'TAI_XE' AS vai_tro, nguoi_dung_id
    FROM tai_xe
    WHERE id = $1
    UNION ALL
    SELECT 'BAO_MAU' AS vai_tro, nguoi_dung_id
    FROM bao_mau
    WHERE id = $2
  `, [
    Number.isSafeInteger(taiXeId) && taiXeId > 0 ? taiXeId : null,
    Number.isSafeInteger(baoMauId) && baoMauId > 0 ? baoMauId : null,
  ]);
}

// Route: POST /api/van-hanh/nghi-phep, GET /api/van-hanh/nghi-phep/cua-toi
router.post('/nghi-phep', async (req, res) => {
  if (!laNhanVienDieuHanh(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc bảo mẫu được gửi đơn nghỉ phép' });
  }
  const { tuNgay, denNgay, lyDo } = req.body || {};
  if (!ngayIsoHopLe(tuNgay) || !ngayIsoHopLe(denNgay)) {
    return res.status(400).json({ loi: 'Ngày phải theo định dạng YYYY-MM-DD hợp lệ' });
  }
  if (tuNgay > denNgay) {
    return res.status(400).json({ loi: 'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc' });
  }

  try {
    const kq = await trongGiaoDich(async (client) => {
      const taoDon = await client.query(`
        INSERT INTO don_nghi (nguoi_dung_id, tu_ngay, den_ngay, ly_do)
        VALUES ($1, $2, $3, $4)
        RETURNING *
      `, [req.nguoiDung.id, tuNgay, denNgay, lyDo ?? null]);
      const don = taoDon.rows[0];
      const nhanSu = await client.query('SELECT ho_ten FROM nguoi_dung WHERE id = $1', [
        req.nguoiDung.id,
      ]);
      const ten = nhanSu.rows?.[0]?.ho_ten || 'Nhân viên';
      await taoThongBaoChoVaiTro(client, 'QUAN_LY', {
        loaiSuKien: SU_KIEN.LEAVE_REQUEST_CREATED,
        tieuDe: 'Có đơn nghỉ phép mới',
        noiDung: `${ten} gửi đơn nghỉ phép từ ${tuNgay} đến ${denNgay}.`,
        duLieu: { manHinh: 'nghiPhep', donNghiId: don.id },
        khoaChongTrung: `don-nghi:${don.id}:created`,
      });
      return taoDon;
    });
    res.status(201).json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.get('/nghi-phep/cua-toi', async (req, res) => {
  if (!laNhanVienDieuHanh(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc bảo mẫu xem được đơn của mình' });
  }
  try {
    const kq = await truyVan(
      'SELECT * FROM don_nghi WHERE nguoi_dung_id = $1 ORDER BY id DESC',
      [req.nguoiDung.id],
    );
    res.json(kq.rows);
  } catch (e) { guiLoiTuException(res, e); }
});

// Route: GET /api/van-hanh/thong-bao-nhan-vien,
//        PATCH /api/van-hanh/thong-bao-nhan-vien/:id/doc
router.get('/thong-bao-nhan-vien', async (req, res) => {
  if (!laNhanVienDieuHanh(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc bảo mẫu xem được thông báo của mình' });
  }
  try {
    const kq = await truyVan(
      `SELECT * FROM thong_bao_nhan_vien
       WHERE nguoi_nhan_id = $1
       ORDER BY id DESC`,
      [req.nguoiDung.id],
    );
    res.json(kq.rows);
  } catch (e) { guiLoiTuException(res, e); }
});

router.patch('/thong-bao-nhan-vien/:id/doc', async (req, res) => {
  if (!laNhanVienDieuHanh(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc bảo mẫu đánh dấu thông báo của mình' });
  }
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Ma thong bao khong hop le' });
  }
  try {
    const kq = await truyVan(`
      UPDATE thong_bao_nhan_vien
      SET da_doc_luc = COALESCE(da_doc_luc, NOW())
      WHERE id = $1 AND nguoi_nhan_id = $2
      RETURNING *
    `, [req.params.id, req.nguoiDung.id]);
    if (!kq.rows[0]) {
      return res.status(404).json({ loi: 'Không tìm thấy thông báo' });
    }
    res.json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.get('/chuyen-hom-nay', async (req, res) => {
  const ngay = req.query.ngay;
  if (ngay !== undefined && !ngayIsoHopLe(ngay)) {
    return res.status(400).json({ loi: 'Ngày phải theo định dạng YYYY-MM-DD hợp lệ.' });
  }

  try {
    const kq = await truyVan(`
      SELECT cd.*, t.ten_tuyen, x.bien_so
      FROM chuyen_di cd
      JOIN tuyen t ON cd.tuyen_id = t.id
      JOIN xe x ON t.xe_id = x.id
      WHERE cd.ngay = COALESCE($1::date, (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date)
      ORDER BY cd.chieu ASC
    `, [ngay || null]);
    if (req.nguoiDung.vaiTro === 'QUAN_LY') return res.json(kq.rows);
    const assignedTrips = await Promise.all(kq.rows.map(async (trip) => {
      const staff = await layVaiTroDuocPhanCong({ query: truyVan }, trip);
      return staff.rows.some(
        (member) => Number(member.nguoi_dung_id) === Number(req.nguoiDung.id),
      ) ? trip : null;
    }));
    return res.json(assignedTrips.filter(Boolean));
  } catch (error) {
    console.error('Không thể tải ca xe hôm nay:', error.code || error.name);
    return res.status(503).json({
      loi: 'Không thể tải danh sách chuyến đi. Vui lòng thử lại.',
    });
  }
});

router.get('/chuyen/:id', async (req, res) => {
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này!' });
    }
    const cd = await truyVan(`
      SELECT cd.*, t.ten_tuyen, x.bien_so
      FROM chuyen_di cd JOIN tuyen t ON cd.tuyen_id = t.id JOIN xe x ON t.xe_id = x.id
      WHERE cd.id = $1
    `, [req.params.id]);
    if (!cd.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });

    const cauHinhChot = docCauHinhChot(cd.rows[0]);
    const diemDung = cauHinhChot?.diemDung
      ? { rows: cauHinhChot.diemDung }
      : await truyVan(
          'SELECT * FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu ASC',
          [cd.rows[0].tuyen_id],
        );
    let hocSinh;
    if (Array.isArray(cauHinhChot?.hocSinh)) {
      const ids = cauHinhChot.hocSinh
        .map((item) => Number(item.hoc_sinh_id))
        .filter((id) => Number.isSafeInteger(id) && id > 0);
      const [diemDanh, baoNghi] = ids.length === 0
        ? [{ rows: [] }, { rows: [] }]
        : await Promise.all([
            truyVan(
              'SELECT hoc_sinh_id, su_kien FROM diem_danh WHERE chuyen_di_id = $1 AND hoc_sinh_id = ANY($2::int[])',
              [req.params.id, ids],
            ),
            truyVan(`
              SELECT hoc_sinh_id, ly_do FROM bao_nghi
              WHERE hoc_sinh_id = ANY($1::int[]) AND ngay = $2
                AND trang_thai <> 'REJECTED'
            `, [ids, cd.rows[0].ngay]),
          ]);
      const daDiemDanh = new Map();
      for (const row of diemDanh.rows) {
        const key = Number(row.hoc_sinh_id);
        const events = daDiemDanh.get(key) || new Set();
        events.add(row.su_kien);
        daDiemDanh.set(key, events);
      }
      const lyDoNghi = new Map(
        baoNghi.rows.map((row) => [Number(row.hoc_sinh_id), row.ly_do]),
      );
      hocSinh = {
        rows: cauHinhChot.hocSinh.map((item) => {
          const id = Number(item.hoc_sinh_id);
          const events = daDiemDanh.get(id) || new Set();
          return {
            ...item,
            id,
            ly_do_nghi: lyDoNghi.get(id) ?? null,
            da_len_xe: events.has('LEN_XE'),
            da_xuong_xe: events.has('XUONG_XE'),
          };
        }),
      };
    } else {
      hocSinh = await truyVan(`
        SELECT hs.id, hs.ma_hs, hs.ho_ten, hs.anh_url, l.ten_lop, dk.diem_dung_id,
          (SELECT ly_do FROM bao_nghi WHERE hoc_sinh_id = hs.id AND ngay = cd.ngay AND trang_thai <> 'REJECTED' ORDER BY id DESC LIMIT 1) AS ly_do_nghi,
          EXISTS(SELECT 1 FROM diem_danh WHERE chuyen_di_id = cd.id AND hoc_sinh_id = hs.id AND su_kien = 'LEN_XE') AS da_len_xe,
          EXISTS(SELECT 1 FROM diem_danh WHERE chuyen_di_id = cd.id AND hoc_sinh_id = hs.id AND su_kien = 'XUONG_XE') AS da_xuong_xe
        FROM dang_ky_tuyen dk
        JOIN hoc_sinh hs ON dk.hoc_sinh_id = hs.id
        JOIN lop l ON hs.lop_id = l.id
        JOIN chuyen_di cd ON cd.id = $1
        WHERE dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
        ORDER BY hs.ho_ten ASC
      `, [req.params.id]);
    }
    const laTra = cd.rows[0].chieu === 'TRA' || cd.rows[0].chieu === 'TRA_CHIEU';
    const diemDungHienTai = (await boSungToaDoDiemDung(diemDung.rows)).map(
      (diem) => ({
        ...diem,
        gio_du_kien:
          (laTra ? diem.gio_du_kien_tra_chieu : diem.gio_du_kien_don_sang) ??
          diem.gio_du_kien ??
          null,
      }),
    );

    const [vaiTroCanXacNhan, daXacNhan, kiemTraXe, banGiao, nhanSu] = await Promise.all([
      layVaiTroDuocPhanCong({ query: truyVan }, cd.rows[0]),
      truyVan(`
        SELECT vai_tro, nguoi_dung_id, xac_nhan_luc, ly_do_ngoai_le
        FROM xac_nhan_quet_xe
        WHERE chuyen_di_id = $1
        ORDER BY vai_tro
      `, [req.params.id]),
      truyVan(`
        SELECT cac_muc, ghi_chu, kiem_tra_luc, ngoai_le_boi, ly_do_ngoai_le
        FROM kiem_tra_xe_chuyen
        WHERE chuyen_di_id = $1
      `, [req.params.id]),
      truyVan(`
        SELECT hoc_sinh_id, phu_huynh_id, nguoi_giao_id, ban_giao_luc
        FROM ban_giao_hoc_sinh
        WHERE chuyen_di_id = $1
      `, [req.params.id]),
      truyVan(`
        SELECT id, trang_thai, bao_mau_id, ly_do, ly_do_quyet_dinh,
          nguoi_tao_id, nguoi_duyet_id, tao_luc, duyet_luc
        FROM chuyen_di_quyet_dinh_nhan_su
        WHERE chuyen_di_id = $1
        ORDER BY id DESC
        LIMIT 1
      `, [req.params.id]),
    ]);
    const staffingDecision = nhanSu.rows[0];
    const snapshotRoute = cauHinhChot?.tuyen;
    const chuyenDi = snapshotRoute
      ? {
          ...cd.rows[0],
          ten_tuyen: snapshotRoute.ten_tuyen,
          bien_so: snapshotRoute.bien_so,
          xe_id: snapshotRoute.xe_id,
          tai_xe_id: snapshotRoute.tai_xe_id,
          bao_mau_id: staffingDecision?.trang_thai === 'DRIVER_ONLY'
            ? null
            : staffingDecision?.trang_thai === 'REPLACED'
              ? staffingDecision.bao_mau_id
              : snapshotRoute.bao_mau_id,
        }
      : cd.rows[0];
    return res.json({
      chuyenDi,
      diemDung: diemDungHienTai,
      hocSinh: hocSinh.rows,
      xacNhanQuetXe: {
        vaiTroBatBuoc: vaiTroCanXacNhan.rows,
        daXacNhan: daXacNhan.rows,
      },
      kiemTraXe: kiemTraXe.rows[0] ?? null,
      banGiao: banGiao.rows,
      quyetDinhNhanSu: staffingDecision ?? null,
    });
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/chuyen/:id/xac-nhan-quet-xe', async (req, res) => {
  const vaiTro = req.nguoiDung.vaiTro;
  if (!['TAI_XE', 'BAO_MAU'].includes(vaiTro)) {
    return res.status(403).json({
      loi: 'Chỉ tài xế hoặc bảo mẫu được xác nhận đã kiểm tra xe.',
    });
  }
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này.' });
  }

  try {
    const ketQua = await trongGiaoDich(async (client) => {
      const chuyenKhoa = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const chuyen = chuyenKhoa.rows[0];
      if (!chuyen) return { trangThai: 404 };
      if (chuyen.trang_thai !== 'DANG_CHAY') {
        return {
          trangThai: 409,
          loi: 'Chỉ xác nhận kiểm tra xe khi chuyến đang chạy.',
        };
      }

      const vaiTroBatBuoc = await layVaiTroDuocPhanCong(client, chuyen);
      const phanCongCuaVaiTro = vaiTroBatBuoc.rows.find(
        (item) => item.vai_tro === vaiTro,
      );
      if (Number(phanCongCuaVaiTro?.nguoi_dung_id) !== Number(req.nguoiDung.id)) {
        return {
          trangThai: 403,
          loi: 'Chỉ nhân sự được phân công đúng vai trò mới xác nhận kiểm tra xe.',
        };
      }

      const chuaHoanTat = await layHocSinhChuaHoanTat(client, req.params.id);
      if (chuaHoanTat.length > 0) {
        return {
          trangThai: 409,
          loi: 'Cần hoàn tất hoặc đối soát điểm danh trước khi xác nhận đã kiểm tra xe.',
          danhSachChuaHoanTat: chuaHoanTat,
        };
      }

      const xacNhan = await client.query(`
        INSERT INTO xac_nhan_quet_xe (chuyen_di_id, vai_tro, nguoi_dung_id)
        VALUES ($1, $2, $3)
        ON CONFLICT (chuyen_di_id, vai_tro) DO UPDATE
        SET nguoi_dung_id = EXCLUDED.nguoi_dung_id,
            xac_nhan_luc = NOW(),
            ly_do_ngoai_le = NULL
        RETURNING *
      `, [req.params.id, vaiTro, req.nguoiDung.id]);
      return { xacNhan: xacNhan.rows[0] };
    });
    if (ketQua.trangThai) {
      const body = { loi: ketQua.loi };
      if (ketQua.danhSachChuaHoanTat) {
        body.danhSachChuaHoanTat = ketQua.danhSachChuaHoanTat;
      }
      return res.status(ketQua.trangThai).json(body);
    }
    return res.status(200).json(ketQua.xacNhan);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể lưu xác nhận kiểm tra xe.');
  }
});

router.get('/chuyen/:id/duong-di', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  if (!['TAI_XE', 'QUAN_LY'].includes(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc quản lý xem được đường đi.' });
  }
  if (
    !laToaDoHopLe(req.query.viDo, -90, 90) ||
    !laToaDoHopLe(req.query.kinhDo, -180, 180)
  ) {
    return res.status(400).json({ loi: 'Vị trí hiện tại không hợp lệ.' });
  }
  const viDo = Number(req.query.viDo);
  const kinhDo = Number(req.query.kinhDo);

  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này!' });
    }
    const chuyen = await truyVan(
      'SELECT tuyen_id, chieu, cau_hinh_chot FROM chuyen_di WHERE id = $1',
      [req.params.id],
    );
    if (!chuyen.rows[0]) {
      return res.status(404).json({ loi: 'Không tìm thấy chuyến đi.' });
    }

    const cauHinhChot = docCauHinhChot(chuyen.rows[0]);
    const diemDung = Array.isArray(cauHinhChot?.diemDung)
      ? { rows: cauHinhChot.diemDung }
      : await truyVan(`
          SELECT id, thu_tu, ten, vi_do, kinh_do, gio_du_kien,
            gio_du_kien_don_sang, gio_du_kien_tra_chieu
          FROM diem_dung
          WHERE tuyen_id = $1
          ORDER BY thu_tu ASC
        `, [chuyen.rows[0].tuyen_id]);
    if (diemDung.rows.length === 0) {
      return res.status(409).json({ loi: 'Tuyến chưa có điểm dừng để dẫn đường.' });
    }
    const cacDiemDung = await boSungToaDoDiemDung(diemDung.rows);
    const diemThieuToaDo = cacDiemDung.find(
      (diem) =>
        !laToaDoHopLe(diem.vi_do, -90, 90) ||
        !laToaDoHopLe(diem.kinh_do, -180, 180),
    );
    if (diemThieuToaDo) {
      return res.status(409).json({
        loi: `Điểm dừng ${diemThieuToaDo.thu_tu}. ${diemThieuToaDo.ten} chưa có tọa độ hợp lệ.`,
      });
    }

    const duongDi = await goongMaps.layChiDuong(
      { viDo, kinhDo },
      cacDiemDung.map((diem) => ({
        viDo: Number(diem.vi_do),
        kinhDo: Number(diem.kinh_do),
      })),
    );
    res.json({
      ...duongDi,
      diemDung: cacDiemDung.map((diem) => {
        const laTra = chuyen.rows[0].chieu === 'TRA' || chuyen.rows[0].chieu === 'TRA_CHIEU';
        return {
          id: diem.id,
          thu_tu: diem.thu_tu,
          ten: diem.ten,
          vi_do: diem.vi_do,
          kinh_do: diem.kinh_do,
          gio_du_kien:
            (laTra ? diem.gio_du_kien_tra_chieu : diem.gio_du_kien_don_sang) ??
            diem.gio_du_kien ??
            null,
          gio_du_kien_don_sang: diem.gio_du_kien_don_sang ?? diem.gio_du_kien ?? null,
          gio_du_kien_tra_chieu: diem.gio_du_kien_tra_chieu ?? diem.gio_du_kien ?? null,
        };
      }),
    });
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.get('/chuyen/:id/dan-duong', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  if (!['TAI_XE', 'QUAN_LY'].includes(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc quản lý xem được dẫn đường.' });
  }
  if (
    !laToaDoHopLe(req.query.viDo, -90, 90) ||
    !laToaDoHopLe(req.query.kinhDo, -180, 180)
  ) {
    return res.status(400).json({ loi: 'Vị trí hiện tại không hợp lệ.' });
  }
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này!' });
    }
    const data = await layDanDuong({
      chuyenId: Number(req.params.id),
      origin: { viDo: Number(req.query.viDo), kinhDo: Number(req.query.kinhDo) },
      taoBoi: req.nguoiDung.id,
    });
    return res.json(data);
  } catch (e) {
    guiLoiTuException(res, e, 'Không thể tải dữ liệu dẫn đường.');
  }
});

router.post('/chuyen/:id/yeu-cau-lech-tuyen', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  if (!['TAI_XE', 'QUAN_LY'].includes(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc quản lý được gửi yêu cầu lệch tuyến.' });
  }
  const {
    lyDo,
    ghiChu,
    viDo,
    kinhDo,
    doChinhXac,
    phamViDuyet,
    hieuLucDen,
  } = req.body || {};
  const lyDoChuan = typeof lyDo === 'string' ? lyDo.trim() : '';
  if (!lyDoChuan || lyDoChuan.length > 80) {
    return res.status(400).json({ loi: 'Vui lòng chọn lý do lệch tuyến (tối đa 80 ký tự).' });
  }
  if (ghiChu != null && (typeof ghiChu !== 'string' || ghiChu.length > 1000)) {
    return res.status(400).json({ loi: 'Ghi chú tối đa 1000 ký tự.' });
  }
  if (
    !Number.isFinite(viDo) || !Number.isFinite(kinhDo) ||
    viDo < -90 || viDo > 90 || kinhDo < -180 || kinhDo > 180
  ) {
    return res.status(400).json({ loi: 'Tọa độ GPS hiện tại không hợp lệ.' });
  }
  let accuracy = null;
  if (doChinhXac != null) {
    if (!Number.isFinite(doChinhXac) || doChinhXac < 0 || doChinhXac > 100000) {
      return res.status(400).json({ loi: 'Độ chính xác GPS không hợp lệ.' });
    }
    accuracy = doChinhXac;
  }
  const phamVi = phamViDuyet ?? 'DEN_DIEM_DUNG_KE_TIEP';
  if (!['DEN_DIEM_DUNG_KE_TIEP', 'DEN_HET_CHUYEN', 'DEN_THOI_DIEM'].includes(phamVi)) {
    return res.status(400).json({ loi: 'Phạm vi đề xuất không hợp lệ.' });
  }
  let den = null;
  if (hieuLucDen != null) {
    const parsed = new Date(hieuLucDen);
    if (Number.isNaN(parsed.getTime())) {
      return res.status(400).json({ loi: 'Thời điểm hết hiệu lực không hợp lệ.' });
    }
    den = parsed.toISOString();
  }
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này!' });
    }
    const chuyen = await truyVan(
      "SELECT id FROM chuyen_di WHERE id = $1 AND trang_thai = 'DANG_CHAY'",
      [req.params.id],
    );
    if (!chuyen.rows?.[0]) {
      return res.status(409).json({ loi: 'Chỉ có thể gửi yêu cầu khi chuyến đang chạy.' });
    }
    const ketQua = await taoYeuCauThayThe({
      chuyenId: Number(req.params.id),
      nguoiDungId: req.nguoiDung.id,
      lyDo: lyDoChuan,
      ghiChu: ghiChu?.trim() || null,
      origin: { viDo, kinhDo },
      doChinhXac: accuracy,
      phamViDuyet: phamVi,
      hieuLucDen: den,
    });
    phatSuKienAdmin('yeu_cau_thay_the', {
      yeuCau: ketQua.yeuCau,
      deXuat: ketQua.deXuat,
      hienTai: ketQua.hienTai,
    });
    if (ketQua.suVu) {
      phatSuKienAdmin('su_vu_cap_nhat', { suVu: ketQua.suVu });
    }
    return res.status(201).json({
      yeuCau: ketQua.yeuCau,
      deXuat: {
        id: ketQua.deXuat.id,
        phien_ban: ketQua.deXuat.phien_ban,
        segments: ketQua.deXuat.segments,
        legs: ketQua.deXuat.legs,
        diem_dung: ketQua.deXuat.diem_dung,
        tong_khoang_cach_m: ketQua.deXuat.tong_khoang_cach_m,
        tong_thoi_gian_s: ketQua.deXuat.tong_thoi_gian_s,
      },
    });
  } catch (e) {
    guiLoiTuException(res, e, 'Không thể gửi yêu cầu lộ trình thay thế.');
  }
});

router.post('/chuyen/:id/heartbeat', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này!' });
    }
    const chuyen = await truyVan(
      "SELECT id, tuyen_id FROM chuyen_di WHERE id = $1 AND trang_thai = 'DANG_CHAY'",
      [req.params.id],
    );
    if (!chuyen.rows?.[0]) {
      return res.status(409).json({ loi: 'Chỉ có thể gửi heartbeat khi chuyến đang chạy.' });
    }
    const body = req.body || {};
    const {
      clientSeq = null,
      appState = null,
      locationPermission = null,
      locationService = null,
      isMocked = null,
      pin = null,
    } = body;
    if (pin !== null && (!Number.isFinite(pin) || pin < 0 || pin > 100)) {
      return res.status(400).json({ loi: 'Mức pin không hợp lệ.' });
    }
    await truyVan(`
      INSERT INTO heartbeat_thiet_bi
        (chuyen_di_id, lan_cuoi_thay, client_seq, app_state, location_permission,
         location_service, is_mocked, pin, du_lieu)
      VALUES ($1, NOW(), $2, $3, $4, $5, $6, $7, $8::jsonb)
      ON CONFLICT (chuyen_di_id) DO UPDATE SET
        lan_cuoi_thay = NOW(),
        client_seq = COALESCE(EXCLUDED.client_seq, heartbeat_thiet_bi.client_seq),
        app_state = COALESCE(EXCLUDED.app_state, heartbeat_thiet_bi.app_state),
        location_permission = COALESCE(EXCLUDED.location_permission, heartbeat_thiet_bi.location_permission),
        location_service = COALESCE(EXCLUDED.location_service, heartbeat_thiet_bi.location_service),
        is_mocked = COALESCE(EXCLUDED.is_mocked, heartbeat_thiet_bi.is_mocked),
        pin = COALESCE(EXCLUDED.pin, heartbeat_thiet_bi.pin),
        du_lieu = EXCLUDED.du_lieu
    `, [
      req.params.id,
      clientSeq,
      appState,
      locationPermission,
      locationService,
      isMocked,
      pin,
      JSON.stringify(body),
    ]);
    const permissionBiTuChoi = typeof locationPermission === 'string' &&
      /^(denied|deniedforever|reduced)$/i.test(locationPermission.trim());
    if (permissionBiTuChoi || locationService === false || isMocked === true) {
      const loai = isMocked === true
        ? 'GPS_NGHI_NGO'
        : permissionBiTuChoi
          ? 'QUYEN_VI_TRI'
          : 'MAT_TIN_HIEU';
      const daCo = await laySuVuTheoLoaiDangHoatDong(req.params.id, loai);
      if (!daCo) {
        const suVu = await taoSuVu({
          chuyenId: Number(req.params.id),
          loai,
          mucDo: 'KHAN_CAP',
          trangThai: 'CANH_BAO_KHAN_CAP',
          duLieu: {
            lyDo: isMocked === true ? 'MOCK_LOCATION' : 'THIET_BI_BAO_LOI',
            locationPermission,
            locationService,
          },
        });
        if (suVu) {
          await taoCanhBao({
            suVuId: suVu.id,
            mucDo: 'KHAN_CAP',
            kenh: 'UI',
            khoa: `su-vu:${suVu.id}:KHAN_CAP:UI`,
          });
          phatSuKienAdmin('su_vu_cap_nhat', { suVu });
        }
      }
    }
    return res.json({ ok: true, nhanLuc: new Date().toISOString() });
  } catch (e) {
    guiLoiTuException(res, e, 'Không thể ghi nhận heartbeat.');
  }
});

router.post('/chuyen/:id/kiem-tra-xe', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  if (req.nguoiDung.vaiTro !== 'TAI_XE') {
    return res.status(403).json({ loi: 'Chỉ tài xế được thực hiện checklist xe.' });
  }
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến này.' });
  }

  const cacMuc = req.body?.cacMuc;
  const keys = cacMuc && typeof cacMuc === 'object' && !Array.isArray(cacMuc)
    ? Object.keys(cacMuc).sort()
    : [];
  if (
    keys.length !== CAC_MUC_KIEM_TRA_XE.length ||
    keys.some((key, index) => key !== [...CAC_MUC_KIEM_TRA_XE].sort()[index]) ||
    Object.values(cacMuc).some((value) => typeof value !== 'boolean')
  ) {
    return res.status(400).json({ loi: 'Checklist phải có đủ sáu mục với kết quả đạt/không đạt.' });
  }
  const ghiChu = typeof req.body?.ghiChu === 'string'
    ? req.body.ghiChu.trim()
    : '';
  if (ghiChu.length > 1000) {
    return res.status(400).json({ loi: 'Ghi chú checklist tối đa 1000 ký tự.' });
  }

  try {
    const ketQua = await trongGiaoDich(async (client) => {
      const khoa = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const chuyen = khoa.rows[0];
      if (!chuyen) return { trangThai: 404 };
      if (chuyen.trang_thai !== 'CHUA_CHAY') {
        return { trangThai: 409, loi: 'Checklist xe chỉ được ghi trước khi bắt đầu chuyến.' };
      }
      const phanCong = await layVaiTroDuocPhanCong(client, chuyen);
      if (Number(phanCong.rows.find((item) => item.vai_tro === 'TAI_XE')?.nguoi_dung_id) !==
          Number(req.nguoiDung.id)) {
        return { trangThai: 403, loi: 'Chỉ tài xế được phân công mới ghi checklist xe.' };
      }
      const ketQuaLuu = await client.query(`
        INSERT INTO kiem_tra_xe_chuyen (
          chuyen_di_id, nguoi_kiem_tra_id, cac_muc, ghi_chu,
          ngoai_le_boi, ly_do_ngoai_le, kiem_tra_luc
        ) VALUES ($1, $2, $3::jsonb, $4, NULL, NULL, NOW())
        ON CONFLICT (chuyen_di_id) DO UPDATE
        SET nguoi_kiem_tra_id = EXCLUDED.nguoi_kiem_tra_id,
            cac_muc = EXCLUDED.cac_muc,
            ghi_chu = EXCLUDED.ghi_chu,
            kiem_tra_luc = NOW(),
            ngoai_le_boi = NULL,
            ly_do_ngoai_le = NULL
        RETURNING *
      `, [
        req.params.id,
        req.nguoiDung.id,
        JSON.stringify(cacMuc),
        ghiChu || null,
      ]);
      return { kiemTraXe: ketQuaLuu.rows[0] };
    });
    if (ketQua.trangThai) {
      return res.status(ketQua.trangThai).json({
        loi: ketQua.loi || 'Không tìm thấy chuyến.',
      });
    }
    return res.status(200).json(ketQua.kiemTraXe);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể lưu checklist xe.');
  }
});

router.post('/chuyen/:id/ngoai-le-kiem-tra-xe', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  if (req.nguoiDung.vaiTro !== 'QUAN_LY') {
    return res.status(403).json({ loi: 'Chỉ quản lý được duyệt ngoại lệ checklist xe.' });
  }
  const lyDo = typeof req.body?.lyDo === 'string' ? req.body.lyDo.trim() : '';
  if (lyDo.length < 10 || lyDo.length > 500) {
    return res.status(400).json({ loi: 'Lý do ngoại lệ phải từ 10 đến 500 ký tự.' });
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const trip = await client.query(
        'SELECT trang_thai FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!trip.rows[0]) return { trangThai: 404, loi: 'Không tìm thấy chuyến.' };
      if (trip.rows[0].trang_thai !== 'CHUA_CHAY') {
        return {
          trangThai: 409,
          loi: 'Chỉ có thể duyệt ngoại lệ checklist trước khi chuyến bắt đầu.',
        };
      }
      const inspection = await client.query(`
        SELECT cac_muc FROM kiem_tra_xe_chuyen
        WHERE chuyen_di_id = $1 FOR UPDATE
      `, [req.params.id]);
      if (!inspection.rows[0]) {
        return { trangThai: 409, loi: 'Chưa có checklist xe để duyệt ngoại lệ.' };
      }
      const cacMuc = inspection.rows[0].cac_muc;
      if (Object.values(cacMuc).every((dat) => dat === true)) {
        return { trangThai: 409, loi: 'Checklist không có lỗi cần duyệt ngoại lệ.' };
      }
      const saved = await client.query(`
        UPDATE kiem_tra_xe_chuyen
        SET ngoai_le_boi = $2, ly_do_ngoai_le = $3
        WHERE chuyen_di_id = $1
        RETURNING *
      `, [req.params.id, req.nguoiDung.id, lyDo]);
      return { kiemTraXe: saved.rows[0] };
    });
    if (kq.trangThai) {
      return res.status(kq.trangThai).json({ loi: kq.loi });
    }
    return res.json(kq.kiemTraXe);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể duyệt ngoại lệ checklist xe.');
  }
});

router.post('/chuyen/:id/bao-cao', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  if (!laNhanVienDieuHanh(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ tài xế hoặc bảo mẫu được báo sự cố.' });
  }
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến này.' });
  }
  const { loai, mucDo, noiDung } = req.body || {};
  const noiDungChuan = typeof noiDung === 'string' ? noiDung.trim() : '';
  if (
    !LOAI_BAO_CAO_VAN_HANH.has(loai) ||
    !MUC_DO_BAO_CAO_VAN_HANH.has(mucDo) ||
    noiDungChuan.length < 5 ||
    noiDungChuan.length > 1000
  ) {
    return res.status(400).json({ loi: 'Loại, mức độ hoặc nội dung báo cáo không hợp lệ.' });
  }

  try {
    const baoCao = await trongGiaoDich(async (client) => {
      const chuyen = await client.query(
        'SELECT id, tuyen_id, trang_thai FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!chuyen.rows[0]) return { trangThai: 404 };
      if (chuyen.rows[0].trang_thai === 'HOAN_THANH') {
        return { trangThai: 409, loi: 'Không thể báo sự cố cho chuyến đã kết thúc.' };
      }
      const inserted = await client.query(`
        INSERT INTO bao_cao_van_hanh (
          chuyen_di_id, nguoi_bao_cao_id, vai_tro, loai, muc_do, noi_dung
        ) VALUES ($1, $2, $3, $4, $5, $6)
        RETURNING *
      `, [
        req.params.id,
        req.nguoiDung.id,
        req.nguoiDung.vaiTro,
        loai,
        mucDo,
        noiDungChuan,
      ]);
      const tenLoai = {
        TRE_GIO: 'trễ giờ',
        CHUONG_NGAI: 'chướng ngại trên đường',
        HU_HONG_XE: 'hư hỏng xe',
        KHAN_CAP: 'tình huống khẩn cấp',
        KHAC: 'sự cố khác',
      }[loai];
      await taoThongBaoChoVaiTro(client, 'QUAN_LY', {
        loaiSuKien: SU_KIEN.INCIDENT_REPORT_CREATED,
        tieuDe: `Báo cáo vận hành: ${tenLoai}`,
        noiDung: `Chuyến ${req.params.id} (${mucDo.toLowerCase()}): ${noiDungChuan.slice(0, 240)}`,
        duLieu: {
          manHinh: 'baoCaoVanHanh',
          baoCaoId: inserted.rows[0].id,
          chuyenDiId: Number(req.params.id),
        },
        khoaChongTrung: `bao-cao-van-hanh:${inserted.rows[0].id}`,
      });
      return { baoCao: inserted.rows[0] };
    });
    if (baoCao.trangThai) {
      return res.status(baoCao.trangThai).json({ loi: baoCao.loi || 'Không tìm thấy chuyến.' });
    }
    phatSuKienAdmin('bao_cao_van_hanh_moi', { baoCao: baoCao.baoCao });
    return res.status(201).json(baoCao.baoCao);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể gửi báo cáo vận hành.');
  }
});

router.post('/chuyen/:id/ban-giao', async (req, res) => {
  if (!['BAO_MAU', 'TAI_XE'].includes(req.nguoiDung.vaiTro)) {
    return res.status(403).json({ loi: 'Chỉ nhân sự được phân công mới được xác nhận người đón.' });
  }
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến này.' });
  }
  const hocSinhId = req.body?.hocSinhId;
  const token = req.body?.maXacNhan;
  if (
    !Number.isSafeInteger(hocSinhId) ||
    hocSinhId < 1 ||
    typeof token !== 'string' ||
    !/^[A-Za-z0-9_-]{32}$/.test(token)
  ) {
    return res.status(400).json({ loi: 'Mã xác minh hoặc học sinh không hợp lệ.' });
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const locked = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const trip = locked.rows[0];
      if (!trip) return { trangThai: 404 };
      if (!['TRA_CHIEU', 'TRA'].includes(trip.chieu) || trip.trang_thai !== 'DANG_CHAY') {
        return { trangThai: 409, loi: 'Chỉ xác nhận bàn giao trong chuyến trả học sinh đang chạy.' };
      }
      const roles = await layVaiTroDuocPhanCong(client, trip);
      if (req.nguoiDung.vaiTro === 'TAI_XE') {
        const soloDecision = await client.query(`
          SELECT trang_thai
          FROM chuyen_di_quyet_dinh_nhan_su
          WHERE chuyen_di_id = $1 AND trang_thai IN ('REPLACED', 'DRIVER_ONLY')
          ORDER BY duyet_luc DESC, id DESC
          LIMIT 1
        `, [trip.id]);
        const driver = roles.rows.find((item) => item.vai_tro === 'TAI_XE');
        if (
          soloDecision.rows[0]?.trang_thai !== 'DRIVER_ONLY' ||
          Number(driver?.nguoi_dung_id) !== Number(req.nguoiDung.id)
        ) {
          return {
            trangThai: 403,
            loi: 'Tài xế chỉ được xác nhận bàn giao trong chế độ tự vận hành đã được quản lý duyệt.',
          };
        }
      } else {
        const caregiver = roles.rows.find((item) => item.vai_tro === 'BAO_MAU');
        if (Number(caregiver?.nguoi_dung_id) !== Number(req.nguoiDung.id)) {
          return { trangThai: 403, loi: 'Chỉ bảo mẫu được phân công cho chuyến này mới xác nhận.' };
        }
      }
      const assignment = await client.query(`
        SELECT 1 FROM dang_ky_tuyen
        WHERE hoc_sinh_id = $1 AND tuyen_id = $2 AND chieu IN ('TRA', 'TRA_CHIEU')
      `, [hocSinhId, trip.tuyen_id]);
      if (!assignment.rows[0]) {
        return { trangThai: 400, loi: 'Học sinh không thuộc chuyến trả này.' };
      }
      const dropped = await client.query(`
        SELECT 1 FROM diem_danh
        WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2 AND su_kien = 'XUONG_XE'
      `, [req.params.id, hocSinhId]);
      if (!dropped.rows[0]) {
        return { trangThai: 409, loi: 'Cần xác nhận học sinh đã xuống xe trước khi bàn giao.' };
      }
      const code = await client.query(`
        SELECT id, phu_huynh_id
        FROM ma_ban_giao
        WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2
          AND token_hash = $3 AND het_han_luc > NOW()
          AND su_dung_luc IS NULL AND thu_hoi_luc IS NULL
        FOR UPDATE
      `, [req.params.id, hocSinhId, bamTokenQr(token)]);
      if (!code.rows[0]) {
        return { trangThai: 400, loi: 'Mã bàn giao đã hết hạn, bị thu hồi hoặc không đúng.' };
      }
      const alreadyHandedOver = await client.query(`
        SELECT 1 FROM ban_giao_hoc_sinh
        WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2
      `, [req.params.id, hocSinhId]);
      if (alreadyHandedOver.rows[0]) {
        return { trangThai: 409, loi: 'Học sinh đã được xác nhận bàn giao.' };
      }
      await client.query(
        'UPDATE ma_ban_giao SET su_dung_luc = NOW() WHERE id = $1',
        [code.rows[0].id],
      );
      const handoff = await client.query(`
        INSERT INTO ban_giao_hoc_sinh (
          chuyen_di_id, hoc_sinh_id, phu_huynh_id, nguoi_giao_id, ma_ban_giao_id
        ) VALUES ($1, $2, $3, $4, $5)
        RETURNING *
      `, [
        req.params.id,
        hocSinhId,
        code.rows[0].phu_huynh_id,
        req.nguoiDung.id,
        code.rows[0].id,
      ]);
      return { banGiao: handoff.rows[0] };
    });
    if (result.trangThai) {
      return res.status(result.trangThai).json({ loi: result.loi || 'Không tìm thấy chuyến.' });
    }
    return res.status(201).json(result.banGiao);
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể xác nhận bàn giao học sinh.');
  }
});

router.post('/chuyen/:id/bao-vang-bao-mau', async (req, res) => {
  if (req.nguoiDung.vaiTro !== 'TAI_XE') {
    return res.status(403).json({ loi: 'Chỉ tài xế được báo bảo mẫu vắng mặt.' });
  }
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã chuyến không hợp lệ.' });
  }
  const reason = typeof req.body?.lyDo === 'string' ? req.body.lyDo.trim() : '';
  if (reason.length < 10 || reason.length > 500) {
    return res.status(400).json({ loi: 'Lý do cần từ 10 đến 500 ký tự.' });
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const locked = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const trip = locked.rows[0];
      if (!trip) return { status: 404 };
      if (trip.trang_thai !== 'CHUA_CHAY' || !trip.chot_luc) {
        return { status: 409, error: 'Chỉ có thể báo vắng trước khi chuyến bắt đầu.' };
      }
      const assigned = await layVaiTroDuocPhanCong(client, trip);
      const driver = assigned.rows.find((row) => row.vai_tro === 'TAI_XE');
      if (Number(driver?.nguoi_dung_id) !== Number(req.nguoiDung.id)) {
        return { status: 403, error: 'Chỉ tài xế được phân công mới có thể gửi báo cáo.' };
      }
      const report = await client.query(`
        INSERT INTO chuyen_di_quyet_dinh_nhan_su (
          chuyen_di_id, trang_thai, ly_do, nguoi_tao_id
        ) VALUES ($1, 'PENDING', $2, $3)
        RETURNING id, chuyen_di_id, trang_thai, ly_do, tao_luc
      `, [trip.id, reason, req.nguoiDung.id]);
      await taoThongBaoChoVaiTro(client, 'QUAN_LY', {
        loaiSuKien: SU_KIEN.INCIDENT_REPORT_CREATED,
        tieuDe: 'Tài xế báo bảo mẫu vắng mặt',
        noiDung: `Chuyến ${trip.id}: ${reason.slice(0, 240)}`,
        duLieu: {
          manHinh: 'chuyenDi',
          chuyenDiId: Number(trip.id),
          yeuCauNhanSuId: Number(report.rows[0].id),
        },
        khoaChongTrung: `chuyen-di-nhan-su:${report.rows[0].id}`,
      });
      return { report: report.rows[0] };
    });
    if (result.status) {
      return res.status(result.status).json({ loi: result.error || 'Không thể gửi báo cáo.' });
    }
    return res.status(201).json(result.report);
  } catch (error) {
    if (error.code === '23505') {
      return res.status(409).json({ loi: 'Đã có yêu cầu thiếu nhân sự đang chờ quản lý xử lý.' });
    }
    return guiLoiTuException(res, error, 'Không thể gửi báo cáo bảo mẫu vắng mặt.');
  }
});

router.post('/chuyen/:id/bat-dau', async (req, res) => {
  if (req.nguoiDung.vaiTro !== 'TAI_XE') {
    return res.status(403).json({ loi: 'Chỉ tài xế được phân công mới có thể bắt đầu chuyến.' });
  }
  try {
    const ketQua = await trongGiaoDich(async (client) => {
      // Khóa dòng chuyến để hai thao tác chuyển trạng thái không chồng lên nhau.
      const khoa = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const chuyenHienTai = khoa.rows[0];
      if (!chuyenHienTai) return { trangThai: 404 };
      if (chuyenHienTai.trang_thai !== 'CHUA_CHAY') return { trangThai: 409 };
      if (!chuyenHienTai.chot_luc || !docCauHinhChot(chuyenHienTai)) {
        return {
          trangThai: 409,
          loi: 'Quản lý chốt chuyến và cấu hình tuyến trước khi tài xế bắt đầu.',
        };
      }
      const assigned = await layVaiTroDuocPhanCong(client, chuyenHienTai);
      const driver = assigned.rows.find((item) => item.vai_tro === 'TAI_XE');
      if (Number(driver?.nguoi_dung_id) !== Number(req.nguoiDung.id)) {
        return { trangThai: 403, loi: 'Bạn không phải tài xế được phân công cho chuyến này.' };
      }
      const cauHinhChot = docCauHinhChot(chuyenHienTai);
      const tuyenChot = cauHinhChot?.tuyen;
      const eligibility = await kiemTraTaiXeChoXe(
        client,
        tuyenChot?.tai_xe_id,
        tuyenChot?.xe_id,
        { chuyenDiId: chuyenHienTai.id },
      );
      if (!eligibility.duDieuKien) {
        return {
          trangThai: 409,
          loi: `Không thể bắt đầu chuyến: ${eligibility.lyDo.join(' ')}`,
        };
      }
      const pendingRequest = await client.query(`
        SELECT id FROM chuyen_di_quyet_dinh_nhan_su
        WHERE chuyen_di_id = $1 AND trang_thai = 'PENDING'
        LIMIT 1
      `, [chuyenHienTai.id]);
      if (pendingRequest.rows[0]) {
        return {
          trangThai: 409,
          loi: 'Đơn vắng mặt đang chờ quản lý quyết định; chưa thể bắt đầu chuyến.',
        };
      }
      const decision = await client.query(`
        SELECT trang_thai
        FROM chuyen_di_quyet_dinh_nhan_su
        WHERE chuyen_di_id = $1
          AND trang_thai IN ('REPLACED', 'DRIVER_ONLY')
        ORDER BY duyet_luc DESC, id DESC
        LIMIT 1
      `, [chuyenHienTai.id]);
      const hasCaregiver = assigned.rows.some((item) => item.vai_tro === 'BAO_MAU');
      if (!hasCaregiver && decision.rows[0]?.trang_thai !== 'DRIVER_ONLY') {
        return {
          trangThai: 409,
          loi: 'Chuyến không có bảo mẫu cần được quản lý duyệt chế độ tài xế tự vận hành.',
        };
      }

      const inspection = await client.query(`
        SELECT cac_muc, ngoai_le_boi, ly_do_ngoai_le
        FROM kiem_tra_xe_chuyen
        WHERE chuyen_di_id = $1
        FOR UPDATE
      `, [req.params.id]);
      const report = inspection.rows[0];
      if (!report) {
        return {
          trangThai: 409,
          loi: 'Tài xế cần hoàn tất checklist an toàn xe trước khi bắt đầu.',
        };
      }
      const inspectionPassed = CAC_MUC_KIEM_TRA_XE.every(
        (item) => report.cac_muc?.[item] === true,
      );
      if (!inspectionPassed && !report.ngoai_le_boi) {
        return {
          trangThai: 409,
          loi: 'Checklist phát hiện hạng mục không đạt; cần khắc phục hoặc được quản lý duyệt ngoại lệ.',
        };
      }

      const assignedIds = assigned.rows
        .map((item) => Number(item.nguoi_dung_id))
        .filter((id) => Number.isSafeInteger(id) && id > 0);
      const activeStaff = await client.query(`
        SELECT id
        FROM nguoi_dung
        WHERE id = ANY($1::int[]) AND dang_hoat_dong = TRUE
      `, [assignedIds]);
      if (activeStaff.rows.length !== assignedIds.length) {
        return {
          trangThai: 409,
          loi: 'Nhân sự được phân công chưa đầy đủ hoặc không còn hoạt động.',
        };
      }
      const leave = await client.query(`
        SELECT 1
        FROM don_nghi
        WHERE nguoi_dung_id = ANY($1::int[])
          AND trang_thai IN ('PENDING', 'APPROVED')
          AND tu_ngay <= $2 AND den_ngay >= $2
        LIMIT 1
      `, [assignedIds, chuyenHienTai.ngay]);
      if (leave.rows[0]) {
        return {
          trangThai: 409,
          loi: 'Không thể bắt đầu: đơn nghỉ của nhân sự được phân công đang chờ duyệt hoặc đã được duyệt.',
        };
      }

      const kq = await client.query(
        "UPDATE chuyen_di SET trang_thai = 'DANG_CHAY', bat_dau_luc = NOW() WHERE id = $1 AND trang_thai = 'CHUA_CHAY' RETURNING *",
        [req.params.id],
      );
      if (!kq.rows[0]) return { trangThai: 409 };

      await taoThongBaoChoChuyen(client, {
        chuyenId: Number(req.params.id),
        loai: 'TRIP_STARTED',
      });
      return { chuyen: kq.rows[0] };
    });
    if (ketQua.trangThai === 404) {
      return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });
    }
    if (ketQua.trangThai === 403) {
      return res.status(403).json({ loi: ketQua.loi });
    }
    if (ketQua.trangThai === 409) {
      return res.status(409).json({
        loi: ketQua.loi || 'Chỉ có thể bắt đầu chuyến đang ở trạng thái chưa chạy',
      });
    }
    res.json(ketQua.chuyen);
  } catch (e) {
    res.status(500).json({ loi: 'Không thể bắt đầu chuyến đi' });
  }
});

router.post('/chuyen/:id/ket-thuc', async (req, res) => {
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Không có quyền kết thúc chuyến này' });
  }
  try {
    const ketQua = await trongGiaoDich(async (client) => {
      // Khóa chuyến trước khi kiểm tra điểm danh để không có điểm danh nào chen vào giữa.
      const khoa = await client.query(
        'SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const chuyenHienTai = khoa.rows[0];
      if (!chuyenHienTai) return { trangThai: 404 };
      if (chuyenHienTai.trang_thai !== 'DANG_CHAY') return { trangThai: 409, loi: 'Chỉ có thể kết thúc chuyến đang chạy' };

      // Học sinh đã lên xe thì bắt buộc phải xuống xe; báo nghỉ chỉ miễn khi
      // quản lý đã chấp nhận rõ ràng và học sinh chưa lên xe.
      const danhSachChuaHoanTat = await layHocSinhChuaHoanTat(
        client,
        req.params.id,
      );

      if (danhSachChuaHoanTat.length > 0) {
        return {
          trangThai: 409,
          canhBao: 'Không thể kết thúc chuyến vì còn học sinh chưa hoàn tất điểm danh!',
          danhSachChuaHoanTat,
        };
      }

      const vaiTroBatBuoc = await layVaiTroDuocPhanCong(client, chuyenHienTai);
      if (!vaiTroBatBuoc.rows.some((item) => item.vai_tro === 'TAI_XE')) {
        return {
          trangThai: 409,
          loi: 'Chuyến chưa có tài xế được phân công nên không thể kết thúc.',
        };
      }
      const soloDecision = await client.query(`
        SELECT trang_thai
        FROM chuyen_di_quyet_dinh_nhan_su
        WHERE chuyen_di_id = $1 AND trang_thai IN ('REPLACED', 'DRIVER_ONLY')
        ORDER BY duyet_luc DESC, id DESC
        LIMIT 1
      `, [req.params.id]);
      if (
        ['TRA_CHIEU', 'TRA'].includes(chuyenHienTai.chieu) &&
        soloDecision.rows[0]?.trang_thai === 'DRIVER_ONLY'
      ) {
        const missingHandoffs = await client.query(`
          SELECT hs.ho_ten
          FROM diem_danh dd
          JOIN hoc_sinh hs ON hs.id = dd.hoc_sinh_id
          WHERE dd.chuyen_di_id = $1 AND dd.su_kien = 'XUONG_XE'
            AND NOT EXISTS (
              SELECT 1 FROM ban_giao_hoc_sinh bg
              WHERE bg.chuyen_di_id = dd.chuyen_di_id
                AND bg.hoc_sinh_id = dd.hoc_sinh_id
            )
            AND NOT EXISTS (
              SELECT 1 FROM bao_nghi bn
              WHERE bn.hoc_sinh_id = dd.hoc_sinh_id
                AND bn.ngay = $2 AND bn.da_chap_nhan = TRUE
            )
        `, [req.params.id, chuyenHienTai.ngay]);
        if (missingHandoffs.rows.length > 0) {
          return {
            trangThai: 409,
            loi: `Chưa xác nhận bàn giao cho: ${missingHandoffs.rows.map((row) => row.ho_ten).join(', ')}.`,
          };
        }
      }
      const xacNhanQuetXe = await client.query(`
        SELECT vai_tro, nguoi_dung_id, ly_do_ngoai_le
        FROM xac_nhan_quet_xe
        WHERE chuyen_di_id = $1
      `, [req.params.id]);
      const daCoNgoaiLeQuanLy = xacNhanQuetXe.rows.some(
        (xacNhan) =>
          xacNhan.vai_tro === 'QUAN_LY' &&
          typeof xacNhan.ly_do_ngoai_le === 'string' &&
          xacNhan.ly_do_ngoai_le.trim().length >= 10,
      );
      const vaiTroDaXacNhan = new Set(
        xacNhanQuetXe.rows.map((xacNhan) => {
          const phanCong = vaiTroBatBuoc.rows.find(
            (item) => item.vai_tro === xacNhan.vai_tro,
          );
          return phanCong &&
              Number(phanCong.nguoi_dung_id) === Number(xacNhan.nguoi_dung_id)
            ? xacNhan.vai_tro
            : null;
        }).filter(Boolean),
      );
      const vaiTroConThieu = vaiTroBatBuoc.rows
        .map((item) => item.vai_tro)
        .filter((vaiTro) => !vaiTroDaXacNhan.has(vaiTro));
      if (vaiTroConThieu.length > 0 && !daCoNgoaiLeQuanLy) {
        if (req.nguoiDung.vaiTro !== 'QUAN_LY') {
          return {
            trangThai: 409,
            loi: 'Cần tài xế và bảo mẫu xác nhận đã kiểm tra/quét xe trước khi kết thúc chuyến.',
            xacNhanConThieu: vaiTroConThieu,
          };
        }
        const lyDo = typeof req.body?.lyDoNgoaiLe === 'string'
          ? req.body.lyDoNgoaiLe.trim()
          : '';
        if (lyDo.length < 10 || lyDo.length > 500) {
          return {
            trangThai: 409,
            loi: 'Chuyến còn thiếu xác nhận kiểm tra xe. Quản lý cần nhập lý do ngoại lệ từ 10 đến 500 ký tự.',
            xacNhanConThieu: vaiTroConThieu,
          };
        }
        await client.query(`
          INSERT INTO xac_nhan_quet_xe (
            chuyen_di_id, vai_tro, nguoi_dung_id, ly_do_ngoai_le
          ) VALUES ($1, 'QUAN_LY', $2, $3)
          ON CONFLICT (chuyen_di_id, vai_tro) DO UPDATE
          SET nguoi_dung_id = EXCLUDED.nguoi_dung_id,
              xac_nhan_luc = NOW(),
              ly_do_ngoai_le = EXCLUDED.ly_do_ngoai_le
        `, [req.params.id, req.nguoiDung.id, lyDo]);
      }

      const kq = await client.query(
        "UPDATE chuyen_di SET trang_thai = 'HOAN_THANH', ket_thuc_luc = NOW() WHERE id = $1 AND trang_thai = 'DANG_CHAY' RETURNING *",
        [req.params.id],
      );
      if (!kq.rows[0]) return { trangThai: 409, loi: 'Chỉ có thể kết thúc chuyến đang chạy' };

      await taoThongBaoChoChuyen(client, {
        chuyenId: Number(req.params.id),
        loai: 'TRIP_COMPLETED',
      });
      return { chuyen: kq.rows[0] };
    });
    if (ketQua.trangThai === 404) {
      return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });
    }
    if (ketQua.trangThai === 409) {
      const body = { loi: ketQua.loi || ketQua.canhBao };
      if (ketQua.canhBao) body.canhBao = ketQua.canhBao;
      if (ketQua.danhSachChuaHoanTat) body.danhSachChuaHoanTat = ketQua.danhSachChuaHoanTat;
      if (ketQua.xacNhanConThieu) body.xacNhanConThieu = ketQua.xacNhanConThieu;
      return res.status(409).json(body);
    }
    res.json(ketQua.chuyen);
  } catch (e) {
    res.status(500).json({ loi: 'Không thể hoàn tất chuyến đi' });
  }
});

router.post('/chuyen/:id/diem-danh', async (req, res) => {
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Không có quyền điểm danh chuyến này' });
    }
    const { qrToken, suKien } = req.body || {};
    let { hocSinhId, diemDungId } = req.body || {};
    if (qrToken !== undefined) {
      if (!laTokenQrHopLe(qrToken)) {
        return res.status(400).json({ loi: 'Mã QR không hợp lệ hoặc đã hết hạn' });
      }
      const qr = await truyVan(`
        SELECT hoc_sinh_id
        FROM ma_qr_hoc_sinh
        WHERE token_hash = $1 AND het_han_luc > NOW() AND thu_hoi_luc IS NULL
      `, [bamTokenQr(qrToken)]);
      if (!qr.rows[0]) {
        return res.status(400).json({ loi: 'Mã QR không hợp lệ hoặc đã hết hạn' });
      }
      hocSinhId = Number(qr.rows[0].hoc_sinh_id);
      diemDungId = null;
    }
    if (
      !Number.isSafeInteger(hocSinhId) || hocSinhId < 1 ||
      !['LEN_XE', 'XUONG_XE'].includes(suKien) ||
      (diemDungId != null && (!Number.isSafeInteger(diemDungId) || diemDungId < 1))
    ) {
      return res.status(400).json({ loi: 'Thông tin điểm danh không hợp lệ' });
    }
    const ketQua = await trongGiaoDich(async (client) => {
      // Khóa chuyến: điểm danh và kết thúc chuyến dùng cùng một điểm tuần tự hóa.
      const khoa = await client.query(
        'SELECT tuyen_id, chieu, trang_thai FROM chuyen_di WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      const chuyen = khoa.rows[0];
      if (!chuyen) return { trangThai: 404 };
      if (chuyen.trang_thai !== 'DANG_CHAY') {
        return { trangThai: 409, loi: 'Chỉ có thể điểm danh khi chuyến đang chạy' };
      }

      // Khóa dòng đăng ký của học sinh để hai lần điểm danh không chạy song song.
      const phanCong = await client.query(`
        SELECT diem_dung_id
        FROM dang_ky_tuyen
        WHERE tuyen_id = $1 AND chieu = $2 AND hoc_sinh_id = $3
        FOR UPDATE
      `, [chuyen.tuyen_id, chuyen.chieu, hocSinhId]);
      if (phanCong.rows.length === 0) {
        return { trangThai: 400, loi: 'Học sinh không thuộc chuyến này' };
      }

      diemDungId = diemDungId ?? phanCong.rows[0].diem_dung_id;
      if (qrToken && (
        diemDungId == null || !Number.isSafeInteger(Number(diemDungId))
      )) {
        return { trangThai: 400, loi: 'Học sinh chưa được phân công điểm dừng' };
      }
      if (diemDungId != null) {
        const diemDung = await client.query(
          'SELECT 1 FROM diem_dung WHERE id = $1 AND tuyen_id = $2',
          [diemDungId, chuyen.tuyen_id],
        );
        if (diemDung.rows.length === 0) {
          return { trangThai: 400, loi: 'Điểm dừng không thuộc tuyến của chuyến đi' };
        }
      }

      // Điểm danh lặp lại trả nguyên bản ghi cũ, không ghi đè thời điểm.
      const daCo = await client.query(`
        SELECT * FROM diem_danh
        WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2 AND su_kien = $3
      `, [req.params.id, hocSinhId, suKien]);
      if (daCo.rows[0]) return { diemDanh: daCo.rows[0] };

      if (suKien === 'XUONG_XE') {
        const daLenXe = await client.query(`
          SELECT 1 FROM diem_danh
          WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2 AND su_kien = 'LEN_XE'
        `, [req.params.id, hocSinhId]);
        if (daLenXe.rows.length === 0) {
          return { trangThai: 400, loi: 'Học sinh chưa lên xe nên không thể xuống xe' };
        }
      }

      const diemDanh = await client.query(`
        INSERT INTO diem_danh (chuyen_di_id, hoc_sinh_id, diem_dung_id, su_kien, nguoi_dung_id)
        VALUES ($1, $2, $3, $4, $5)
        ON CONFLICT (chuyen_di_id, hoc_sinh_id, su_kien) DO NOTHING
        RETURNING *
      `, [req.params.id, hocSinhId, diemDungId ?? null, suKien, req.nguoiDung.id]);

      if (!diemDanh.rows[0]) {
        // Một tiến trình khác vừa chèn cùng sự kiện: trả bản ghi của họ.
        const lai = await client.query(`
          SELECT * FROM diem_danh
          WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2 AND su_kien = $3
        `, [req.params.id, hocSinhId, suKien]);
        return { diemDanh: lai.rows[0] };
      }

      await taoThongBaoChoChuyen(client, {
        chuyenId: Number(req.params.id),
        hocSinhId,
        loai: suKien === 'LEN_XE' ? 'STUDENT_BOARDED' : 'STUDENT_DROPPED_OFF',
      });
      return { diemDanh: diemDanh.rows[0] };
    });
    if (ketQua.trangThai === 404) {
      return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });
    }
    if (ketQua.trangThai) {
      return res.status(ketQua.trangThai).json({ loi: ketQua.loi });
    }
    res.status(201).json(ketQua.diemDanh);
  } catch (_) {
    res.status(500).json({ loi: 'Không thể ghi nhận điểm danh' });
  }
});

router.post('/chuyen/:id/vi-tri', async (req, res) => {
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Không có quyền cập nhật vị trí chuyến này' });
    }
    const {
      viDo,
      kinhDo,
      doChinhXac,
      thoiDiemDo,
      tocDo,
      huong,
      clientSeq,
      isMocked,
      nguon,
    } = req.body || {};
    if (
      !Number.isFinite(viDo) ||
      !Number.isFinite(kinhDo) ||
      viDo < -90 || viDo > 90 ||
      kinhDo < -180 || kinhDo > 180
    ) {
      return res.status(400).json({ loi: 'Tọa độ GPS không hợp lệ' });
    }
    let accuracy = null;
    if (doChinhXac !== undefined && doChinhXac !== null) {
      if (!Number.isFinite(doChinhXac) || doChinhXac < 0 || doChinhXac > 100000) {
        return res.status(400).json({ loi: 'Độ chính xác GPS không hợp lệ' });
      }
      accuracy = doChinhXac;
    }
    let recordedAt = null;
    if (thoiDiemDo !== undefined && thoiDiemDo !== null) {
      const parsed = new Date(thoiDiemDo);
      if (Number.isNaN(parsed.getTime()) || parsed.getTime() > Date.now() + 5 * 60 * 1000) {
        return res.status(400).json({ loi: 'Thời điểm đo GPS không hợp lệ' });
      }
      recordedAt = parsed.toISOString();
    }
    for (const [label, value, min, max] of [
      ['tốc độ', tocDo, 0, 500],
      ['hướng', huong, 0, 360],
    ]) {
      if (value !== undefined && value !== null) {
        if (!Number.isFinite(value) || value < min || value > max) {
          return res.status(400).json({ loi: `Giá trị ${label} GPS không hợp lệ` });
        }
      }
    }
    if (clientSeq !== undefined && clientSeq !== null &&
        (!Number.isSafeInteger(clientSeq) || clientSeq < 0)) {
      return res.status(400).json({ loi: 'Số thứ tự GPS không hợp lệ' });
    }

    const chuyen = await truyVan(
      "SELECT id FROM chuyen_di WHERE id = $1 AND trang_thai = 'DANG_CHAY'",
      [req.params.id],
    );
    if (!chuyen.rows[0]) {
      return res.status(409).json({ loi: 'Chỉ có thể gửi GPS khi chuyến đang chạy' });
    }

    const kq = await truyVan(
      `INSERT INTO vi_tri_xe
       (chuyen_di_id, vi_do, kinh_do, do_chinh_xac, thoi_diem_do)
       VALUES ($1, $2, $3, $4, $5) RETURNING *`,
      [req.params.id, viDo, kinhDo, accuracy, recordedAt]
    );
    let viTri = kq.rows[0];
    const coThemDuLieu = [
      tocDo, huong, clientSeq, isMocked, nguon,
    ].some((value) => value !== undefined && value !== null);
    if (coThemDuLieu) {
      const capNhat = await truyVan(`
        UPDATE vi_tri_xe
        SET toc_do = COALESCE($1, toc_do),
            huong = COALESCE($2, huong),
            client_seq = COALESCE($3, client_seq),
            is_mocked = COALESCE($4, is_mocked),
            nguon = COALESCE($5, nguon),
            nhan_luc = NOW()
        WHERE id = $6
        RETURNING *
      `, [tocDo ?? null, huong ?? null, clientSeq ?? null,
        isMocked ?? null, nguon ?? null, viTri.id]);
      if (capNhat.rows?.[0]) viTri = capNhat.rows[0];
    }
    await phatCapNhatGps({
      chuyen_di_id: viTri.chuyen_di_id,
      vi_do: viTri.vi_do,
      kinh_do: viTri.kinh_do,
      thoi_diem: viTri.thoi_diem,
    });
    const theoDoi = await xuLyGpsAnToan({
      chuyenId: Number(req.params.id),
      viTriId: viTri.id,
      viDo,
      kinhDo,
      doChinhXac: accuracy,
      thoiDiemDo: recordedAt,
      isMocked: isMocked === true,
    });
    const nearStopAlert = taoUngVienCanhBaoDiemDungGan({
      trackingResult: theoDoi,
      accuracy,
      isMocked,
      recordedAt,
    });
    if (nearStopAlert) {
      try {
        await trongGiaoDich(async (client) => {
          await taoThongBaoChoChuyen(client, {
            chuyenId: Number(req.params.id),
            loai: SU_KIEN.BUS_NEAR_STOP,
            diemDungId: nearStopAlert.diemDungId,
            khoangCachM: nearStopAlert.khoangCachM,
          });
        });
      } catch (error) {
        console.error('Không thể tạo thông báo xe sắp đến điểm dừng:', {
          code: error?.code ?? null,
          name: error?.name ?? 'Error',
          chuyenId: Number(req.params.id),
          diemDungId: nearStopAlert.diemDungId,
        });
      }
    }
    for (const suKien of theoDoi?.suKien || []) {
      phatSuKienAdmin(suKien.type, {
        suVu: suKien.data,
        canhBao: suKien.canhBao ?? null,
      });
    }
    res.status(201).json(viTri);
  } catch (e) { guiLoiTuException(res, e); }
});

module.exports = router;
