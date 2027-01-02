const { truyVan, pool } = require('./db');
const { tinhThoiGianBieu } = require('./thoiGianBieu');
const { taoThongBaoChoVaiTro, taoThongBaoHeThong } = require('./thongBaoHeThong');

const NGUONG_TRE_PHUT = 10;
const NGUONG_GPS_MAT_MS = 2 * 60 * 1000;
const CHU_KY_KIEM_TRA_GPS_MS = 30 * 1000;

function tinhDanhSachCanhBaoTre({
  diemDung,
  hocSinh,
  viTriHienTai,
  hienTai = new Date(),
  nguongTrePhut = NGUONG_TRE_PHUT,
}) {
  const lichTrinh = tinhThoiGianBieu({
    diemDung,
    viTriHienTai,
    trangThai: 'DANG_CHAY',
    hienTai,
  });
  const diemTheoId = new Map(
    lichTrinh.diem_dung.map((diem) => [Number(diem.id), diem]),
  );

  return hocSinh.flatMap((hoc) => {
    if (hoc.da_hoan_tat === true) return [];
    const diem = diemTheoId.get(Number(hoc.diem_dung_id));
    if (diem?.tre_phut == null || diem.tre_phut < nguongTrePhut) return [];
    return [{
      hocSinhId: Number(hoc.hoc_sinh_id),
      tenHocSinh: hoc.ten_hoc_sinh,
      diemDungId: Number(hoc.diem_dung_id),
      tenDiemDung: diem.ten,
      trePhut: diem.tre_phut,
      gioDen: diem.gio_den_du_kien,
    }];
  });
}

async function phatCanhBaoTre({
  chuyenId,
  viDo,
  kinhDo,
  db = { query: truyVan },
  notifyTrip,
  now = new Date(),
}) {
  const chuyen = await db.query(`
    SELECT cd.id, cd.chieu, cd.ngay, t.ten_tuyen
    FROM chuyen_di cd
    JOIN tuyen t ON t.id = cd.tuyen_id
    WHERE cd.id = $1 AND cd.trang_thai = 'DANG_CHAY'
  `, [chuyenId]);
  if (!chuyen.rows?.[0]) return 0;

  const [diemDung, hocSinh] = await Promise.all([
    db.query(`
      SELECT id, thu_tu, ten, vi_do, kinh_do,
        CASE WHEN $2::text IN ('TRA', 'TRA_CHIEU')
          THEN COALESCE(gio_du_kien_tra_chieu, gio_du_kien)
          ELSE COALESCE(gio_du_kien_don_sang, gio_du_kien)
        END AS gio_du_kien
      FROM diem_dung
      WHERE tuyen_id = $1
      ORDER BY thu_tu
    `, [chuyen.rows[0].id, chuyen.rows[0].chieu]),
    db.query(`
      SELECT DISTINCT hs.id AS hoc_sinh_id, hs.ho_ten AS ten_hoc_sinh,
        dk.diem_dung_id,
        EXISTS (
          SELECT 1 FROM diem_danh dd
          WHERE dd.chuyen_di_id = cd.id
            AND dd.hoc_sinh_id = hs.id
            AND dd.su_kien = CASE
              WHEN cd.chieu IN ('DON', 'DON_SANG') THEN 'LEN_XE'
              ELSE 'XUONG_XE'
            END
        ) AS da_hoan_tat
      FROM chuyen_di cd
      JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id
        AND CASE dk.chieu
          WHEN 'DON' THEN 'DON_SANG'
          WHEN 'TRA' THEN 'TRA_CHIEU'
          ELSE dk.chieu
        END = CASE cd.chieu
          WHEN 'DON' THEN 'DON_SANG'
          WHEN 'TRA' THEN 'TRA_CHIEU'
          ELSE cd.chieu
        END
      JOIN hoc_sinh hs ON hs.id = dk.hoc_sinh_id
      WHERE cd.id = $1
        AND NOT EXISTS (
          SELECT 1 FROM bao_nghi bn
          WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay
            AND bn.trang_thai <> 'REJECTED'
        )
    `, [chuyen.rows[0].id]),
  ]);

  const canhBao = tinhDanhSachCanhBaoTre({
    diemDung: diemDung.rows ?? [],
    hocSinh: hocSinh.rows ?? [],
    viTriHienTai: { vi_do: viDo, kinh_do: kinhDo },
    hienTai: now,
  });
  const gui = notifyTrip || require('./thongBao').taoThongBaoChoChuyen;
  for (const item of canhBao) {
    await gui(db, {
      chuyenId: Number(chuyen.rows[0].id),
      loai: 'TRIP_DELAYED',
      hocSinhId: item.hocSinhId,
      chiTiet: {
        trePhut: item.trePhut,
        gioDen: item.gioDen,
        tenDiemDung: item.tenDiemDung,
      },
    });
  }
  return canhBao.length;
}

function taoGpsMatWorker({
  dbPool = pool,
  notifyRole = taoThongBaoChoVaiTro,
  notifyUsers = taoThongBaoHeThong,
  intervalMs = CHU_KY_KIEM_TRA_GPS_MS,
  thresholdMs = NGUONG_GPS_MAT_MS,
  logger = console,
} = {}) {
  let timer = null;
  let running = false;

  async function pollOnce() {
    if (running) return false;
    running = true;
    try {
      const chuyen = await dbPool.query(`
        SELECT cd.id AS chuyen_di_id, t.ten_tuyen, x.bien_so,
          gps.thoi_diem::text AS gps_cuoi_luc
        FROM chuyen_di cd
        JOIN tuyen t ON t.id = cd.tuyen_id
        LEFT JOIN xe x ON x.id = t.xe_id
        LEFT JOIN LATERAL (
          SELECT thoi_diem
          FROM vi_tri_xe
          WHERE chuyen_di_id = cd.id
          ORDER BY thoi_diem DESC, id DESC
          LIMIT 1
        ) gps ON TRUE
        WHERE cd.trang_thai = 'DANG_CHAY'
          AND cd.bat_dau_luc <= NOW() - ($1 * INTERVAL '1 second')
          AND COALESCE(gps.thoi_diem, cd.bat_dau_luc)
            <= NOW() - ($1 * INTERVAL '1 second')
        ORDER BY cd.id
      `, [Math.ceil(thresholdMs / 1000)]);

      for (const item of chuyen.rows ?? []) {
        const gpsCuoi = item.gps_cuoi_luc
          ? new Date(item.gps_cuoi_luc).toISOString()
          : 'chua-co';
        const phuHuynh = await dbPool.query(`
          SELECT DISTINCT phhs.phu_huynh_id AS id
          FROM chuyen_di cd
          JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id
            AND CASE dk.chieu
              WHEN 'DON' THEN 'DON_SANG'
              WHEN 'TRA' THEN 'TRA_CHIEU'
              ELSE dk.chieu
            END = CASE cd.chieu
              WHEN 'DON' THEN 'DON_SANG'
              WHEN 'TRA' THEN 'TRA_CHIEU'
              ELSE cd.chieu
            END
          JOIN phu_huynh_hoc_sinh phhs ON phhs.hoc_sinh_id = dk.hoc_sinh_id
          WHERE cd.id = $1
            AND NOT EXISTS (
              SELECT 1 FROM diem_danh dd
              WHERE dd.chuyen_di_id = cd.id
                AND dd.hoc_sinh_id = dk.hoc_sinh_id
                AND dd.su_kien = 'XUONG_XE'
            )
            AND NOT EXISTS (
              SELECT 1 FROM bao_nghi bn
              WHERE bn.hoc_sinh_id = dk.hoc_sinh_id AND bn.ngay = cd.ngay
                AND bn.trang_thai <> 'REJECTED'
            )
        `, [item.chuyen_di_id]);
        const khoaChongTrung = `gps-mat:${item.chuyen_di_id}:${gpsCuoi}`;
        const tieuDe = 'Mất tín hiệu GPS';
        const noiDung = item.gps_cuoi_luc
          ? `Vị trí xe tuyến ${item.ten_tuyen} chưa được cập nhật hơn 2 phút. Thông tin vị trí có thể đã cũ.`
          : `Xe tuyến ${item.ten_tuyen} chưa gửi vị trí GPS sau khi bắt đầu chuyến.`;
        await notifyRole(dbPool, 'QUAN_LY', {
          loaiSuKien: 'GPS_STALE',
          tieuDe,
          noiDung: item.gps_cuoi_luc
            ? `Xe tuyến ${item.ten_tuyen} (${item.bien_so || 'chưa rõ biển số'}) đã mất cập nhật GPS hơn 2 phút.`
            : `Xe tuyến ${item.ten_tuyen} (${item.bien_so || 'chưa rõ biển số'}) chưa gửi vị trí GPS sau khi bắt đầu chuyến.`,
          duLieu: {
            manHinh: 'giamSat',
            chuyenDiId: Number(item.chuyen_di_id),
            tuyen: item.ten_tuyen,
          },
          khoaChongTrung,
        });
        await notifyUsers(dbPool, {
          nguoiNhanIds: (phuHuynh.rows ?? []).map((row) => row.id),
          loaiSuKien: 'GPS_STALE',
          tieuDe,
          noiDung,
          duLieu: {
            manHinh: 'theoDoi',
            chuyenDiId: Number(item.chuyen_di_id),
            tuyen: item.ten_tuyen,
          },
          khoaChongTrung,
        });
      }
      return true;
    } catch (error) {
      logger.error?.('GPS stale alert worker error:', error?.message || error);
      return false;
    } finally {
      running = false;
    }
  }

  return {
    pollOnce,
    start() {
      if (timer) return;
      timer = setInterval(() => void pollOnce(), intervalMs);
      timer.unref?.();
      void pollOnce();
    },
    stop() {
      if (timer) clearInterval(timer);
      timer = null;
    },
  };
}

module.exports = {
  CHU_KY_KIEM_TRA_GPS_MS,
  NGUONG_GPS_MAT_MS,
  NGUONG_TRE_PHUT,
  phatCanhBaoTre,
  taoGpsMatWorker,
  tinhDanhSachCanhBaoTre,
};
