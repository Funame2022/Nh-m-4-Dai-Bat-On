const express = require('express');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { guiLoiTuException } = require('../apiErrors');
const { SU_KIEN } = require('../thongBaoCatalog');
const { taoThongBaoChoVaiTro } = require('../thongBaoHeThong');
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
