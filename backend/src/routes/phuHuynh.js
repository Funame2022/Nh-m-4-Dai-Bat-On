const express = require('express');
const { randomBytes } = require('node:crypto');
const { taoTokenQrHocSinh, bamTokenQr } = require('../studentQr');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { guiLoiTuException } = require('../apiErrors');
const { SU_KIEN } = require('../thongBaoCatalog');
const {
  taoOutboxTuThongBaoCu,
  taoThongBaoChoVaiTro,
} = require('../thongBaoHeThong');
const { baoThayDoiHopThu } = require('../hopThuRealtime');
const goongMaps = require('../goongMaps');
const { boSungToaDoDiemDung } = require('../diemDungToaDo');
const { tinhThoiGianBieu } = require('../thoiGianBieu');

const router = express.Router();
router.use(xacThuc, choPhep('PHU_HUYNH'));

const cacheThoiGianBieu = new Map();
const THOI_GIAN_CACHE_MS = 15000;
const cacheChangThoiGianBieu = new Map();
const cacheDuongTuyen = new Map();
const THOI_GIAN_CACHE_CHANG_MS = 15000;
const THOI_GIAN_CACHE_DUONG_MS = 10 * 60 * 1000;
const GIO_VIET_NAM_SQL = "(NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date";

async function laConCuaPhuHuynh(phuHuynhId, hocSinhId) {
  const kq = await truyVan(
    'SELECT 1 FROM phu_huynh_hoc_sinh WHERE phu_huynh_id = $1 AND hoc_sinh_id = $2',
    [phuHuynhId, hocSinhId]
  );
  return kq.rows.length > 0;
}

function laIdDuong(value) {
  return typeof value === 'string' && /^[1-9]\d*$/.test(value) &&
    Number.isSafeInteger(Number(value));
}

router.get('/con-cua-toi', async (req, res) => {
  const kq = await truyVan(`
    SELECT hs.id, hs.ma_hs, hs.ho_ten, hs.anh_url, l.ten_lop, tr.ten AS ten_truong, phhs.quan_he
    FROM phu_huynh_hoc_sinh phhs
    JOIN hoc_sinh hs ON phhs.hoc_sinh_id = hs.id
    JOIN lop l ON hs.lop_id = l.id
    JOIN truong tr ON l.truong_id = tr.id
    WHERE phhs.phu_huynh_id = $1
  `, [req.nguoiDung.id]);
  res.json(kq.rows);
});

router.get('/con/:hocSinhId/ma-qr', async (req, res) => {
  res.set('Cache-Control', 'no-store, private');
  const { hocSinhId } = req.params;
  if (!laIdDuong(hocSinhId)) {
    return res.status(400).json({ loi: 'Mã học sinh không hợp lệ' });
  }

  try {
    const token = taoTokenQrHocSinh();
    const tokenHash = bamTokenQr(token);
    const qr = await trongGiaoDich(async (client) => {
      const owner = await client.query(`
        SELECT 1 FROM phu_huynh_hoc_sinh
        WHERE phu_huynh_id = $1 AND hoc_sinh_id = $2
        FOR UPDATE
      `, [req.nguoiDung.id, hocSinhId]);
      if (!owner.rows[0]) return null;
      await client.query(`
        UPDATE ma_qr_hoc_sinh
        SET thu_hoi_luc = NOW()
        WHERE phu_huynh_id = $1 AND hoc_sinh_id = $2
          AND thu_hoi_luc IS NULL
      `, [req.nguoiDung.id, hocSinhId]);
      await client.query(`
        DELETE FROM ma_qr_hoc_sinh
        WHERE phu_huynh_id = $1 AND hoc_sinh_id = $2
          AND het_han_luc < NOW() - INTERVAL '1 day'
      `, [req.nguoiDung.id, hocSinhId]);
      const inserted = await client.query(`
        INSERT INTO ma_qr_hoc_sinh (
          hoc_sinh_id, phu_huynh_id, token_hash, het_han_luc
        ) VALUES ($2, $1, $3, NOW() + INTERVAL '2 minutes')
        RETURNING het_han_luc
      `, [req.nguoiDung.id, hocSinhId, tokenHash]);
      return inserted.rows[0] ?? null;
    });
    if (!qr) {
      return res.status(403).json({ loi: 'Bạn không có quyền cấp mã QR cho học sinh này' });
    }
    return res.json({
      token,
      hetHanLuc: qr.het_han_luc,
    });
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể tạo mã QR điểm danh.');
  }
});

router.delete('/con/:hocSinhId/ma-qr', async (req, res) => {
  const { hocSinhId } = req.params;
  if (!laIdDuong(hocSinhId)) {
    return res.status(400).json({ loi: 'Mã học sinh không hợp lệ' });
  }
  try {
    if (!(await laConCuaPhuHuynh(req.nguoiDung.id, hocSinhId))) {
      return res.status(403).json({ loi: 'Bạn không có quyền thu hồi mã QR của học sinh này' });
    }
    const kq = await truyVan(`
      UPDATE ma_qr_hoc_sinh
      SET thu_hoi_luc = NOW()
      WHERE phu_huynh_id = $1 AND hoc_sinh_id = $2
        AND thu_hoi_luc IS NULL AND het_han_luc > NOW()
      RETURNING id
    `, [req.nguoiDung.id, hocSinhId]);
    return res.json({ thuHoi: kq.rows.length });
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể thu hồi mã QR điểm danh.');
  }
});

router.post('/con/:hocSinhId/ma-ban-giao', async (req, res) => {
  res.set('Cache-Control', 'no-store, private');
  const { hocSinhId } = req.params;
  if (!laIdDuong(hocSinhId)) {
    return res.status(400).json({ loi: 'Mã học sinh không hợp lệ.' });
  }
  try {
    const code = randomBytes(24).toString('base64url');
    const result = await trongGiaoDich(async (client) => {
      const trip = await client.query(`
        SELECT cd.id
        FROM chuyen_di cd
        JOIN dang_ky_tuyen dk
          ON dk.tuyen_id = cd.tuyen_id AND dk.hoc_sinh_id = $2
        WHERE cd.chieu IN ('TRA', 'TRA_CHIEU')
          AND cd.trang_thai = 'DANG_CHAY'
          AND cd.ngay = (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
          AND dk.chieu IN ('TRA', 'TRA_CHIEU')
          AND EXISTS (
            SELECT 1 FROM phu_huynh_hoc_sinh phhs
            WHERE phhs.phu_huynh_id = $1 AND phhs.hoc_sinh_id = $2
          )
        ORDER BY cd.id DESC
        LIMIT 1
        FOR UPDATE OF cd
      `, [req.nguoiDung.id, hocSinhId]);
      if (!trip.rows[0]) return { trangThai: 409 };
      await client.query(`
        UPDATE ma_ban_giao SET thu_hoi_luc = NOW()
        WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2
          AND phu_huynh_id = $3 AND su_dung_luc IS NULL AND thu_hoi_luc IS NULL
      `, [trip.rows[0].id, hocSinhId, req.nguoiDung.id]);
      const inserted = await client.query(`
        INSERT INTO ma_ban_giao (
          chuyen_di_id, hoc_sinh_id, phu_huynh_id, token_hash, het_han_luc
        ) VALUES ($1, $2, $3, $4, NOW() + INTERVAL '5 minutes')
        RETURNING het_han_luc
      `, [
        trip.rows[0].id,
        hocSinhId,
        req.nguoiDung.id,
        bamTokenQr(code),
      ]);
      return {
        tripId: Number(trip.rows[0].id),
        expiresAt: inserted.rows[0].het_han_luc,
      };
    });
    if (result.trangThai === 409) {
      return res.status(409).json({
        loi: 'Chỉ tạo mã bàn giao khi có chuyến trả học sinh đang chạy hôm nay.',
      });
    }
    return res.json({
      maXacNhan: code,
      chuyenDiId: result.tripId,
      hetHanLuc: result.expiresAt,
    });
  } catch (error) {
    return guiLoiTuException(res, error, 'Không thể tạo mã xác minh bàn giao.');
  }
});

router.get('/ghi-chu', async (req, res) => {
  const hocSinhId = req.query.hocSinhId;
  if (!laIdDuong(hocSinhId)) {
    return res.status(400).json({ loi: 'Mã học sinh không hợp lệ' });
  }
  try {
    if (!(await laConCuaPhuHuynh(req.nguoiDung.id, hocSinhId))) {
      return res.status(403).json({ loi: 'Bạn không có quyền xem ghi chú này' });
    }
    const kq = await truyVan(`
      SELECT gc.id, gc.ma_yeu_cau, gc.hoc_sinh_id, gc.noi_dung,
        gc.tao_luc, nd.ho_ten AS nguoi_nhan, t.ten_tuyen
      FROM ghi_chu_phu_huynh gc
      LEFT JOIN nguoi_dung nd ON nd.id = gc.nguoi_nhan_id
      LEFT JOIN tuyen t ON t.id = gc.tuyen_id
      WHERE gc.phu_huynh_id = $1 AND gc.hoc_sinh_id = $2
        AND gc.xoa_luc IS NULL
      ORDER BY gc.id DESC
      LIMIT 100
    `, [req.nguoiDung.id, hocSinhId]);
    res.json(kq.rows);
  } catch (error) {
    guiLoiTuException(res, error);
  }
});

router.post('/ghi-chu', async (req, res) => {
  const hocSinhId = req.body?.hocSinhId;
  const noiDung = typeof req.body?.noiDung === 'string'
    ? req.body.noiDung.trim()
    : '';
  const maYeuCau = typeof req.body?.maYeuCau === 'string'
    ? req.body.maYeuCau.trim()
    : '';
  if (
    !Number.isSafeInteger(Number(hocSinhId)) || Number(hocSinhId) < 1 ||
    !noiDung || noiDung.length > 1000 ||
    !/^[A-Za-z0-9_-]{1,64}$/.test(maYeuCau)
  ) {
    return res.status(400).json({ loi: 'Thông tin ghi chú không hợp lệ' });
  }

  try {
    const result = await trongGiaoDich(async (client) => {
      const lienKet = await client.query(`
        SELECT 1 FROM phu_huynh_hoc_sinh
        WHERE phu_huynh_id = $1 AND hoc_sinh_id = $2
      `, [req.nguoiDung.id, Number(hocSinhId)]);
      if (!lienKet.rows?.length) return { status: 403 };

      const existing = await client.query(`
        SELECT id, ma_yeu_cau, hoc_sinh_id, noi_dung, tao_luc
        FROM ghi_chu_phu_huynh
        WHERE phu_huynh_id = $1 AND ma_yeu_cau = $2
      `, [req.nguoiDung.id, maYeuCau]);
      if (existing.rows?.[0]) {
        const note = existing.rows[0];
        if (
          Number(note.hoc_sinh_id) !== Number(hocSinhId) ||
          note.noi_dung !== noiDung
        ) {
          return { status: 409 };
        }
        return { status: 200, note };
      }

      const assignment = await client.query(`
        SELECT t.id AS tuyen_id, nd.id AS nguoi_nhan_id, hs.ho_ten
        FROM dang_ky_tuyen dk
        JOIN hoc_sinh hs ON hs.id = dk.hoc_sinh_id
        JOIN tuyen t ON t.id = dk.tuyen_id
        JOIN bao_mau bm ON bm.id = t.bao_mau_id
        JOIN nguoi_dung nd ON nd.id = bm.nguoi_dung_id
          AND nd.dang_hoat_dong = TRUE
        WHERE dk.hoc_sinh_id = $1
        ORDER BY t.id, dk.chieu
        LIMIT 1
      `, [Number(hocSinhId)]);
      if (!assignment.rows?.[0]) return { status: 409 };
      const {
        tuyen_id: tuyenId,
        nguoi_nhan_id: nguoiNhanId,
        ho_ten: tenHocSinh,
      } = assignment.rows[0];

      const inserted = await client.query(`
        INSERT INTO ghi_chu_phu_huynh (
          phu_huynh_id, hoc_sinh_id, nguoi_nhan_id, tuyen_id,
          ma_yeu_cau, noi_dung
        ) VALUES ($1, $2, $3, $4, $5, $6)
        ON CONFLICT (phu_huynh_id, ma_yeu_cau) DO NOTHING
        RETURNING id, ma_yeu_cau, hoc_sinh_id, noi_dung, tao_luc
      `, [
        req.nguoiDung.id,
        Number(hocSinhId),
        nguoiNhanId,
        tuyenId,
        maYeuCau,
        noiDung,
      ]);
      let note = inserted.rows?.[0];
      if (!note) {
        const duplicate = await client.query(`
          SELECT id, ma_yeu_cau, hoc_sinh_id, noi_dung, tao_luc
          FROM ghi_chu_phu_huynh
          WHERE phu_huynh_id = $1 AND ma_yeu_cau = $2
        `, [req.nguoiDung.id, maYeuCau]);
        note = duplicate.rows?.[0];
        if (
          !note || Number(note.hoc_sinh_id) !== Number(hocSinhId) ||
          note.noi_dung !== noiDung
        ) {
          return { status: 409 };
        }
        return { status: 200, note };
      }

      const tenPhuHuynh = await client.query(
        'SELECT ho_ten FROM nguoi_dung WHERE id = $1',
        [req.nguoiDung.id],
      );
      const title = 'Phụ huynh gửi ghi chú';
      const body = `${tenPhuHuynh.rows?.[0]?.ho_ten ?? 'Phụ huynh'} gửi ghi chú cho ${tenHocSinh}: ${noiDung}`;
      const staffNotification = await client.query(`
        INSERT INTO thong_bao_nhan_vien (
          nguoi_nhan_id, tuyen_id, loai_su_kien, tieu_de, noi_dung,
          khoa_chong_trung
        ) VALUES ($1, $2, 'PARENT_NOTE_CREATED', $3, $4, $5)
        ON CONFLICT (khoa_chong_trung) DO NOTHING
        RETURNING id
      `, [
        nguoiNhanId,
        tuyenId,
        title,
        body,
        `ghi-chu:${note.id}:${nguoiNhanId}`,
      ]);
      if (staffNotification.rows?.[0]) {
        baoThayDoiHopThu(client, [nguoiNhanId]);
        const pushPreference = await client.query(`
          SELECT bat FROM thong_bao_cai_dat
          WHERE nguoi_dung_id = $1 AND loai_su_kien = 'PARENT_NOTE_CREATED'
        `, [nguoiNhanId]);
        if (pushPreference.rows?.[0]?.bat !== false) {
          await taoOutboxTuThongBaoCu(client, {
            loaiNguon: 'NHAN_VIEN',
            nguonId: staffNotification.rows[0].id,
            nguoiNhanId,
            vaiTro: 'BAO_MAU',
            loaiSuKien: 'PARENT_NOTE_CREATED',
            tieuDe: title,
            noiDung: body,
            duLieu: {
              manHinh: 'ghiChu',
              ghiChuId: note.id,
              hocSinhId: Number(hocSinhId),
            },
            thongBaoHopThu: false,
          });
        }
      }
      return { status: 201, note };
    });

    if (result.status === 403) {
      return res.status(403).json({ loi: 'Bạn không có quyền gửi ghi chú cho học sinh này' });
    }
    if (result.status === 409) {
      return res.status(409).json({
        loi: 'Học sinh chưa có bảo mẫu đang được phân công hoặc mã gửi đã được dùng cho nội dung khác',
      });
    }
    res.status(result.status).json(result.note);
  } catch (error) {
    guiLoiTuException(res, error);
  }
});

router.delete('/ghi-chu/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã ghi chú không hợp lệ' });
  }
  try {
    const kq = await truyVan(`
      UPDATE ghi_chu_phu_huynh SET xoa_luc = NOW()
      WHERE id = $1 AND phu_huynh_id = $2 AND xoa_luc IS NULL
      RETURNING id
    `, [req.params.id, req.nguoiDung.id]);
    if (!kq.rows?.[0]) return res.status(404).json({ loi: 'Không tìm thấy ghi chú' });
    res.json({ ok: true });
  } catch (error) {
    guiLoiTuException(res, error);
  }
});

router.get('/con/:hocSinhId/theo-doi', async (req, res) => {
  if (!(await laConCuaPhuHuynh(req.nguoiDung.id, req.params.hocSinhId))) {
    return res.status(403).json({ loi: 'Bạn không có quyền theo dõi học sinh này!' });
  }
  const kq = await truyVan(`
    SELECT cd.id AS chuyen_di_id,
      CASE COALESCE(cd.chieu, dk.chieu)
        WHEN 'DON' THEN 'DON_SANG'
        WHEN 'TRA' THEN 'TRA_CHIEU'
        ELSE COALESCE(cd.chieu, dk.chieu)
      END AS chieu,
      COALESCE(cd.trang_thai, 'CHUA_TAO') AS trang_thai,
      cd.id IS NOT NULL AS co_chuyen_hom_nay,
      t.ten_tuyen, x.bien_so,
      nd_tx.ho_ten AS ten_tai_xe, nd_tx.sdt AS sdt_tai_xe,
      dd_diem.ten AS ten_diem_dung,
      COALESCE(
        CASE WHEN COALESCE(cd.chieu, dk.chieu) IN ('TRA', 'TRA_CHIEU')
          THEN dd_diem.gio_du_kien_tra_chieu::text
          ELSE dd_diem.gio_du_kien_don_sang::text END,
        NULLIF(LEFT(dd_diem.gio_du_kien::text, 5), '')
      ) AS gio_du_kien,
      CASE WHEN gps.da_xuong_xe THEN NULL ELSE gps.vi_do END AS vi_do,
      CASE WHEN gps.da_xuong_xe THEN NULL ELSE gps.kinh_do END AS kinh_do,
      CASE WHEN gps.da_xuong_xe THEN NULL ELSE gps.do_chinh_xac END AS do_chinh_xac,
      CASE WHEN gps.da_xuong_xe THEN NULL ELSE gps.thoi_diem_do END AS thoi_diem_do,
      CASE WHEN gps.da_xuong_xe THEN NULL ELSE gps.cap_nhat_luc END AS cap_nhat_luc,
      gps.da_xuong_xe,
      (SELECT json_agg(json_build_object('su_kien', su_kien, 'thoi_diem', thoi_diem))
        FROM diem_danh WHERE chuyen_di_id = cd.id AND hoc_sinh_id = $1) AS lich_su_diem_danh
    FROM dang_ky_tuyen dk
    JOIN tuyen t ON t.id = dk.tuyen_id
    JOIN xe x ON t.xe_id = x.id
    JOIN tai_xe tx ON t.tai_xe_id = tx.id
    JOIN nguoi_dung nd_tx ON tx.nguoi_dung_id = nd_tx.id
    JOIN diem_dung dd_diem ON dk.diem_dung_id = dd_diem.id
    LEFT JOIN chuyen_di cd ON cd.tuyen_id = dk.tuyen_id
      AND CASE cd.chieu
        WHEN 'DON' THEN 'DON_SANG'
        WHEN 'TRA' THEN 'TRA_CHIEU'
        ELSE cd.chieu
      END = CASE dk.chieu
        WHEN 'DON' THEN 'DON_SANG'
        WHEN 'TRA' THEN 'TRA_CHIEU'
        ELSE dk.chieu
      END
      AND cd.ngay = ${GIO_VIET_NAM_SQL}
    LEFT JOIN LATERAL (
      SELECT
        EXISTS (
          SELECT 1 FROM diem_danh
          WHERE chuyen_di_id = cd.id AND hoc_sinh_id = $1
            AND su_kien = 'XUONG_XE'
        ) AS da_xuong_xe,
        (SELECT vi_do FROM vi_tri_xe WHERE chuyen_di_id = cd.id ORDER BY thoi_diem DESC LIMIT 1) AS vi_do,
        (SELECT kinh_do FROM vi_tri_xe WHERE chuyen_di_id = cd.id ORDER BY thoi_diem DESC LIMIT 1) AS kinh_do,
        (SELECT do_chinh_xac FROM vi_tri_xe WHERE chuyen_di_id = cd.id ORDER BY thoi_diem DESC LIMIT 1) AS do_chinh_xac,
        (SELECT thoi_diem_do FROM vi_tri_xe WHERE chuyen_di_id = cd.id ORDER BY thoi_diem DESC LIMIT 1) AS thoi_diem_do,
        (SELECT thoi_diem FROM vi_tri_xe WHERE chuyen_di_id = cd.id ORDER BY thoi_diem DESC LIMIT 1) AS cap_nhat_luc
    ) gps ON TRUE
    WHERE dk.hoc_sinh_id = $1
  `, [req.params.hocSinhId]);
  res.json(kq.rows);
});

function laToaDoHopLe(viDo, kinhDo) {
  if (viDo === null || viDo === undefined || viDo === '') return false;
  if (kinhDo === null || kinhDo === undefined || kinhDo === '') return false;
  const viDoSo = Number(viDo);
  const kinhDoSo = Number(kinhDo);
  return (
    Number.isFinite(viDoSo) && viDoSo >= -90 && viDoSo <= 90 &&
    Number.isFinite(kinhDoSo) && kinhDoSo >= -180 && kinhDoSo <= 180
  );
}

function khoaChangThoiGianBieu(chuyenDiId, viTri, diemDung) {
  return JSON.stringify([
    chuyenDiId,
    viTri.thoi_diem ?? [viTri.vi_do, viTri.kinh_do],
    diemDung.map((diem) => [diem.id, diem.vi_do, diem.kinh_do]),
  ]);
}

async function layChangThoiGianBieu(chuyenDiId, viTri, diemDung) {
  const khoa = khoaChangThoiGianBieu(chuyenDiId, viTri, diemDung);
  const hienTai = Date.now();
  const daLuu = cacheChangThoiGianBieu.get(khoa);
  if (daLuu && daLuu.hetHan > hienTai) return daLuu.promise;

  for (const [cacheKey, entry] of cacheChangThoiGianBieu) {
    if (entry.hetHan <= hienTai) cacheChangThoiGianBieu.delete(cacheKey);
  }
  if (cacheChangThoiGianBieu.size >= 500) {
    cacheChangThoiGianBieu.delete(cacheChangThoiGianBieu.keys().next().value);
  }

  const entry = {
    hetHan: hienTai + THOI_GIAN_CACHE_CHANG_MS,
    promise: null,
  };
  entry.promise = goongMaps.layChiDuong(
    { viDo: Number(viTri.vi_do), kinhDo: Number(viTri.kinh_do) },
    diemDung.map((diem) => ({
      viDo: Number(diem.vi_do),
      kinhDo: Number(diem.kinh_do),
    })),
  ).then((duongDi) => duongDi.legs).catch(() => null);
  cacheChangThoiGianBieu.set(khoa, entry);
  return entry.promise;
}

async function layDuongTuyen(tuyenId, diemDung) {
  if (
    diemDung.length < 2 ||
    diemDung.some((diem) => !laToaDoHopLe(diem.vi_do, diem.kinh_do))
  ) {
    return [];
  }
  const khoa = JSON.stringify([
    tuyenId,
    diemDung.map((diem) => [diem.id, diem.vi_do, diem.kinh_do]),
  ]);
  const hienTai = Date.now();
  const daLuu = cacheDuongTuyen.get(khoa);
  if (daLuu && daLuu.hetHan > hienTai) return daLuu.promise;
  for (const [cacheKey, entry] of cacheDuongTuyen) {
    if (entry.hetHan <= hienTai) cacheDuongTuyen.delete(cacheKey);
  }
  if (cacheDuongTuyen.size >= 500) {
    cacheDuongTuyen.delete(cacheDuongTuyen.keys().next().value);
  }
  const entry = {
    hetHan: hienTai + THOI_GIAN_CACHE_DUONG_MS,
    promise: null,
  };
  entry.promise = goongMaps.layChiDuong(
    { viDo: Number(diemDung[0].vi_do), kinhDo: Number(diemDung[0].kinh_do) },
    diemDung.slice(1).map((diem) => ({
      viDo: Number(diem.vi_do),
      kinhDo: Number(diem.kinh_do),
    })),
  ).then((duongDi) => duongDi.segments).catch(() => []);
  cacheDuongTuyen.set(khoa, entry);
  return entry.promise;
}

router.get('/con/:hocSinhId/thoi-gian-bieu', async (req, res) => {
  const hocSinhId = Number(req.params.hocSinhId);
  if (!Number.isInteger(hocSinhId) || hocSinhId <= 0) {
    return res.status(400).json({ loi: 'Mã học sinh không hợp lệ.' });
  }
  if (!(await laConCuaPhuHuynh(req.nguoiDung.id, hocSinhId))) {
    return res.status(403).json({ loi: 'Bạn không có quyền theo dõi học sinh này!' });
  }

  const lamMoi = req.query.lamMoi === '1' || req.query.lamMoi === 'true';
  const cache = cacheThoiGianBieu.get(hocSinhId);
  if (!lamMoi && cache && cache.hetHan > Date.now()) {
    return res.json(cache.duLieu);
  }

  try {
    const dangKy = await truyVan(`
      SELECT t.id AS tuyen_id,
        cd.id AS chuyen_di_id,
        CASE COALESCE(cd.chieu, dk.chieu)
          WHEN 'DON' THEN 'DON_SANG'
          WHEN 'TRA' THEN 'TRA_CHIEU'
          ELSE COALESCE(cd.chieu, dk.chieu)
        END AS chieu,
        COALESCE(cd.trang_thai, 'CHUA_TAO') AS trang_thai,
        cd.id IS NOT NULL AS co_chuyen_hom_nay,
        EXISTS (
          SELECT 1 FROM diem_danh dd
          WHERE dd.chuyen_di_id = cd.id
            AND dd.hoc_sinh_id = $1
            AND dd.su_kien = 'XUONG_XE'
        ) AS da_xuong_xe,
        t.ten_tuyen,
        dd_diem.id AS diem_dung_cua_con_id,
        COALESCE(
          CASE WHEN COALESCE(cd.chieu, dk.chieu) IN ('TRA', 'TRA_CHIEU')
            THEN dd_diem.gio_du_kien_tra_chieu::text
            ELSE dd_diem.gio_du_kien_don_sang::text END,
          NULLIF(LEFT(dd_diem.gio_du_kien::text, 5), '')
        ) AS gio_du_kien_cua_con
      FROM dang_ky_tuyen dk
      JOIN tuyen t ON t.id = dk.tuyen_id
      JOIN diem_dung dd_diem ON dk.diem_dung_id = dd_diem.id
      LEFT JOIN chuyen_di cd ON cd.tuyen_id = dk.tuyen_id
        AND CASE cd.chieu
          WHEN 'DON' THEN 'DON_SANG'
          WHEN 'TRA' THEN 'TRA_CHIEU'
          ELSE cd.chieu
        END = CASE dk.chieu
          WHEN 'DON' THEN 'DON_SANG'
          WHEN 'TRA' THEN 'TRA_CHIEU'
          ELSE dk.chieu
        END
        AND cd.ngay = ${GIO_VIET_NAM_SQL}
      WHERE dk.hoc_sinh_id = $1
      ORDER BY chieu ASC
    `, [hocSinhId]);

    const dsChuyen = [];
    for (const dk of dangKy.rows) {
      const diemDungRes = await truyVan(`
        SELECT id, thu_tu, ten, dia_chi, vi_do, kinh_do, gio_du_kien,
          gio_du_kien_don_sang, gio_du_kien_tra_chieu
        FROM diem_dung
        WHERE tuyen_id = $1
        ORDER BY thu_tu ASC
      `, [dk.tuyen_id]);
      const laTraChieu = dk.chieu === 'TRA' || dk.chieu === 'TRA_CHIEU';
      const diemTheoChieu = diemDungRes.rows.map((diem) => ({
        ...diem,
        gio_du_kien:
          (laTraChieu ? diem.gio_du_kien_tra_chieu : diem.gio_du_kien_don_sang) ??
          diem.gio_du_kien ??
          null,
      }));
      const diemDung = await boSungToaDoDiemDung(diemTheoChieu);

      const duongDi = await layDuongTuyen(dk.tuyen_id, diemDung);
      let viTriBatDau = null;
      let viTriHienTai = null;
      let legs = null;
      if (
        dk.da_xuong_xe !== true &&
        dk.chuyen_di_id !== null &&
        dk.chuyen_di_id !== undefined
      ) {
        const gps = await truyVan(`
          (SELECT 'bat_dau' AS loai, vi_do, kinh_do, thoi_diem
            FROM vi_tri_xe WHERE chuyen_di_id = $1
            ORDER BY thoi_diem ASC LIMIT 1)
          UNION ALL
          (SELECT 'hien_tai' AS loai, vi_do, kinh_do, thoi_diem
            FROM vi_tri_xe WHERE chuyen_di_id = $1
            ORDER BY thoi_diem DESC LIMIT 1)
        `, [dk.chuyen_di_id]);
        viTriBatDau = gps.rows.find((row) => row.loai === 'bat_dau') ?? null;
        viTriHienTai = gps.rows.find((row) => row.loai === 'hien_tai') ?? null;

        const coTheTinhEta =
          dk.trang_thai === 'DANG_CHAY' &&
          viTriHienTai &&
          laToaDoHopLe(viTriHienTai.vi_do, viTriHienTai.kinh_do) &&
          diemDung.length > 0 &&
          diemDung.every((diem) => laToaDoHopLe(diem.vi_do, diem.kinh_do));
        if (coTheTinhEta) {
          legs = await layChangThoiGianBieu(
            dk.chuyen_di_id,
            viTriHienTai,
            diemDung,
          );
        }
      }

      const thoiGianBieu = tinhThoiGianBieu({
        diemDung: diemDung.map((diem) => ({
          ...diem,
          la_diem_cua_con: Number(diem.id) === Number(dk.diem_dung_cua_con_id),
        })),
        viTriBatDau,
        viTriHienTai,
        trangThai: dk.trang_thai,
        legs: dk.trang_thai === 'DANG_CHAY' ? legs : null,
      });
      dsChuyen.push({
        chuyen_di_id: dk.chuyen_di_id ?? null,
        tuyen_id: dk.tuyen_id,
        chieu: dk.chieu,
        trang_thai: dk.trang_thai,
        da_xuong_xe: dk.da_xuong_xe === true,
        co_chuyen_hom_nay: dk.co_chuyen_hom_nay,
        ten_tuyen: dk.ten_tuyen,
        duong_di: duongDi,
        diem_dung_cua_con_id: dk.diem_dung_cua_con_id,
        gio_du_kien_cua_con: dk.gio_du_kien_cua_con,
        ...thoiGianBieu,
      });
    }

    const duLieu = { capNhatLuc: new Date().toISOString(), chuyen: dsChuyen };
    cacheThoiGianBieu.set(hocSinhId, {
      hetHan: Date.now() + THOI_GIAN_CACHE_MS,
      duLieu,
    });
    res.json(duLieu);
  } catch (e) {
    guiLoiTuException(res, e);
  }
});

router.post('/bao-nghi', async (req, res) => {
  try {
    const { hocSinhId, ngay, lyDo } = req.body;
    if (!(await laConCuaPhuHuynh(req.nguoiDung.id, hocSinhId))) {
      return res.status(403).json({ loi: 'Bạn không có quyền báo nghỉ cho học sinh này!' });
    }
    const kq = await trongGiaoDich(async (client) => {
      const taoBaoNghi = await client.query(`
        INSERT INTO bao_nghi (hoc_sinh_id, ngay, ly_do, tao_boi)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (hoc_sinh_id, ngay) DO UPDATE
          SET ly_do = $3,
              tao_boi = $4,
              da_chap_nhan = FALSE,
              trang_thai = 'PENDING',
              duyet_boi = NULL,
              duyet_luc = NULL
        RETURNING *
      `, [hocSinhId, ngay, lyDo, req.nguoiDung.id]);
      const baoNghi = taoBaoNghi.rows[0];
      const hocSinh = await client.query('SELECT ho_ten FROM hoc_sinh WHERE id = $1', [
        hocSinhId,
      ]);
      const ten = hocSinh.rows?.[0]?.ho_ten || 'học sinh';
      await taoThongBaoChoVaiTro(client, 'QUAN_LY', {
        loaiSuKien: SU_KIEN.ABSENCE_REPORT_CREATED,
        tieuDe: 'Có báo nghỉ mới',
        noiDung: `Phụ huynh báo nghỉ cho ${ten} ngày ${ngay}.`,
        duLieu: { manHinh: 'baoNghi', baoNghiId: baoNghi.id, hocSinhId, ngay },
        khoaChongTrung: `bao-nghi:${baoNghi.id}:created:${ngay}`,
      });
      return taoBaoNghi;
    });
    res.status(201).json(kq.rows[0]);
  } catch (e) { guiLoiTuException(res, e); }
});

router.xoaCacheThoiGianBieu = () => {
  cacheThoiGianBieu.clear();
  cacheChangThoiGianBieu.clear();
  cacheDuongTuyen.clear();
};

module.exports = router;
