const express = require('express');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { phatCapNhatGps } = require('../giamSatSocket');
const { taoThongBaoChoChuyen } = require('../thongBao');
const { SU_KIEN } = require('../thongBaoCatalog');
const { taoThongBaoChoVaiTro } = require('../thongBaoHeThong');
const { tuyenCoNhanSuNghiPhep } = require('../nghiPhep');
const { phatCanhBaoTre } = require('../canhBaoGps');
const { guiLoiTuException } = require('../apiErrors');
const { boSungToaDoDiemDung } = require('../diemDungToaDo');
const goongMaps = require('../goongMaps');

const router = express.Router();
router.use(xacThuc, choPhep('TAI_XE', 'BAO_MAU', 'QUAN_LY'));

// Hàm kiểm tra người dùng có quyền thao tác trên chuyến đi này không
async function kiemTraQuyenChuyen(chuyenId, nguoiDung) {
  if (nguoiDung.vaiTro === 'QUAN_LY') return true;
  const kq = await truyVan(`
    SELECT 1 FROM chuyen_di cd
    JOIN tuyen t ON cd.tuyen_id = t.id
    LEFT JOIN tai_xe tx ON t.tai_xe_id = tx.id
    LEFT JOIN bao_mau bm ON t.bao_mau_id = bm.id
    WHERE cd.id = $1 AND (tx.nguoi_dung_id = $2 OR bm.nguoi_dung_id = $2)
  `, [chuyenId, nguoiDung.id]);
  return kq.rows.length > 0;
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

async function baoDamChuyenHomNay(nguoiDung) {
  await truyVan(`
    INSERT INTO chuyen_di (tuyen_id, ngay, chieu, trang_thai)
    SELECT t.id, CURRENT_DATE, d.chieu, 'CHUA_CHAY'
    FROM tuyen t
    JOIN tai_xe tx ON tx.id = t.tai_xe_id
    JOIN nguoi_dung nd_tx ON nd_tx.id = tx.nguoi_dung_id
    LEFT JOIN bao_mau bm ON bm.id = t.bao_mau_id
    LEFT JOIN nguoi_dung nd_bm ON nd_bm.id = bm.nguoi_dung_id
    CROSS JOIN (VALUES ('DON_SANG'), ('TRA_CHIEU')) AS d(chieu)
    WHERE (tx.nguoi_dung_id = $1 OR bm.nguoi_dung_id = $1)
      AND nd_tx.dang_hoat_dong = TRUE
      AND (t.bao_mau_id IS NULL OR nd_bm.dang_hoat_dong = TRUE)
      AND NOT EXISTS (
        SELECT 1
        FROM don_nghi dn
        WHERE dn.trang_thai = 'APPROVED'
          AND dn.nguoi_dung_id IN (tx.nguoi_dung_id, bm.nguoi_dung_id)
          AND CURRENT_DATE BETWEEN dn.tu_ngay AND dn.den_ngay
      )
    ON CONFLICT (tuyen_id, ngay, chieu) DO NOTHING
  `, [nguoiDung.id]);
}

router.get('/chuyen-hom-nay', async (req, res) => {
  const ngay = req.query.ngay;
  if (ngay !== undefined && !ngayIsoHopLe(ngay)) {
    return res.status(400).json({ loi: 'Ngày phải theo định dạng YYYY-MM-DD hợp lệ.' });
  }

  try {
    if (ngay === undefined && laNhanVienDieuHanh(req.nguoiDung.vaiTro)) {
      await baoDamChuyenHomNay(req.nguoiDung);
    }
    const kq = await truyVan(`
      SELECT cd.*, t.ten_tuyen, x.bien_so
      FROM chuyen_di cd
      JOIN tuyen t ON cd.tuyen_id = t.id
      JOIN xe x ON t.xe_id = x.id
      LEFT JOIN tai_xe tx ON t.tai_xe_id = tx.id
      LEFT JOIN bao_mau bm ON t.bao_mau_id = bm.id
      WHERE cd.ngay = COALESCE($3::date, CURRENT_DATE)
        AND (tx.nguoi_dung_id = $1 OR bm.nguoi_dung_id = $1 OR $2 = 'QUAN_LY')
      ORDER BY cd.chieu ASC
    `, [req.nguoiDung.id, req.nguoiDung.vaiTro, ngay || null]);
    return res.json(kq.rows);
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
          (SELECT ly_do FROM bao_nghi WHERE hoc_sinh_id = hs.id AND ngay = cd.ngay AND trang_thai <> 'REJECTED') AS ly_do_nghi,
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

    const chuyenDi = cauHinhChot?.tuyen
      ? {
          ...cd.rows[0],
          ten_tuyen: cauHinhChot.tuyen.ten_tuyen,
          bien_so: cauHinhChot.tuyen.bien_so,
          xe_id: cauHinhChot.tuyen.xe_id,
          tai_xe_id: cauHinhChot.tuyen.tai_xe_id,
          bao_mau_id: cauHinhChot.tuyen.bao_mau_id,
        }
      : cd.rows[0];
    res.json({ chuyenDi, diemDung: diemDungHienTai, hocSinh: hocSinh.rows });
  } catch (e) {
    guiLoiTuException(res, e);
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

router.post('/chuyen/:id/bat-dau', async (req, res) => {
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Không có quyền bắt đầu chuyến này' });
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

      const nhanSu = await client.query(`
        SELECT 1
        FROM tuyen t
        JOIN tai_xe tx ON tx.id = t.tai_xe_id
        JOIN nguoi_dung nd_tx ON nd_tx.id = tx.nguoi_dung_id
        LEFT JOIN bao_mau bm ON bm.id = t.bao_mau_id
        LEFT JOIN nguoi_dung nd_bm ON nd_bm.id = bm.nguoi_dung_id
        WHERE t.id = $1
          AND nd_tx.dang_hoat_dong = TRUE
          AND (t.bao_mau_id IS NULL OR nd_bm.dang_hoat_dong = TRUE)
      `, [chuyenHienTai.tuyen_id]);
      if (nhanSu.rows.length === 0) {
        return {
          trangThai: 409,
          loi: 'Tuyến chưa có tài xế hoặc bảo mẫu đang hoạt động',
        };
      }
      if (await tuyenCoNhanSuNghiPhep(
        client,
        chuyenHienTai.tuyen_id,
        chuyenHienTai.ngay,
      )) {
        return {
          trangThai: 409,
          loi: 'Không thể bắt đầu: nhân sự được phân công có nghỉ phép đã duyệt trong ngày này',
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
      const chuaHoanTat = await client.query(`
        SELECT hs.ho_ten,
          EXISTS(SELECT 1 FROM diem_danh dd1 WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id AND dd1.su_kien = 'LEN_XE') AS da_len,
          EXISTS(SELECT 1 FROM diem_danh dd2 WHERE dd2.chuyen_di_id = cd.id AND dd2.hoc_sinh_id = hs.id AND dd2.su_kien = 'XUONG_XE') AS da_xuong,
          EXISTS(SELECT 1 FROM bao_nghi bn WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay AND bn.da_chap_nhan = TRUE) AS nghi_da_chap_nhan
        FROM chuyen_di cd
        JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
        JOIN hoc_sinh hs ON dk.hoc_sinh_id = hs.id
        WHERE cd.id = $1
          AND NOT (
            EXISTS(SELECT 1 FROM diem_danh dd1 WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id AND dd1.su_kien = 'LEN_XE')
            AND
            EXISTS(SELECT 1 FROM diem_danh dd2 WHERE dd2.chuyen_di_id = cd.id AND dd2.hoc_sinh_id = hs.id AND dd2.su_kien = 'XUONG_XE')
          )
          AND NOT (
            NOT EXISTS(SELECT 1 FROM diem_danh dd1 WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id AND dd1.su_kien = 'LEN_XE')
            AND
            EXISTS(SELECT 1 FROM bao_nghi bn WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay AND bn.da_chap_nhan = TRUE)
          )
      `, [req.params.id]);

      if (chuaHoanTat.rows.length > 0) {
        return {
          trangThai: 409,
          canhBao: 'Không thể kết thúc chuyến vì còn học sinh chưa hoàn tất điểm danh!',
          danhSachChuaHoanTat: chuaHoanTat.rows.map(
            (r) => `${r.ho_ten} (${r.da_len ? 'chưa xuống xe' : 'chưa điểm danh lên xe'})`
          ),
        };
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
    const { hocSinhId, diemDungId, suKien } = req.body || {};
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
        SELECT 1
        FROM dang_ky_tuyen
        WHERE tuyen_id = $1 AND chieu = $2 AND hoc_sinh_id = $3
        FOR UPDATE
      `, [chuyen.tuyen_id, chuyen.chieu, hocSinhId]);
      if (phanCong.rows.length === 0) {
        return { trangThai: 400, loi: 'Học sinh không thuộc chuyến này' };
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
    const { viDo, kinhDo, doChinhXac, thoiDiemDo } = req.body || {};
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
    const viTri = kq.rows[0];
    try {
      await phatCanhBaoTre({
        chuyenId: Number(req.params.id),
        viDo,
        kinhDo,
      });
    } catch (error) {
      console.error('Không thể kiểm tra cảnh báo trễ chuyến:', error?.message || error);
    }
    await phatCapNhatGps({
      chuyen_di_id: viTri.chuyen_di_id,
      vi_do: viTri.vi_do,
      kinh_do: viTri.kinh_do,
      thoi_diem: viTri.thoi_diem,
    });
    res.status(201).json(viTri);
  } catch (e) { guiLoiTuException(res, e); }
});

module.exports = router;
