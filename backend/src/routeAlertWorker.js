const { pool } = require('./db');
const { layCauHinhGiamSat } = require('./routeGuidance');
const {
  taoSuVu,
  capNhatSuVu,
  taoCanhBao,
  laySuVuTheoLoaiDangHoatDong,
} = require('./routeMonitor');

function laNgayHopLe(value) {
  if (!value) return null;
  const time = new Date(value).getTime();
  return Number.isFinite(time) ? time : null;
}

async function quetMatTinHieu(db = pool, { now = new Date() } = {}) {
  const kq = await db.query(`
    SELECT cd.id, cd.tuyen_id, cd.bat_dau_luc,
      (
        SELECT MAX(GREATEST(
          COALESCE(vt.thoi_diem, TIMESTAMP '1970-01-01 00:00:00'),
          COALESCE(vt.nhan_luc, TIMESTAMP '1970-01-01 00:00:00'),
          COALESCE(vt.thoi_diem_do, TIMESTAMP '1970-01-01 00:00:00')
        ))
        FROM vi_tri_xe vt
        WHERE vt.chuyen_di_id = cd.id
      ) AS lan_cuoi_gps,
      (
        SELECT hb.lan_cuoi_thay
        FROM heartbeat_thiet_bi hb
        WHERE hb.chuyen_di_id = cd.id
      ) AS lan_cuoi_heartbeat
    FROM chuyen_di cd
    WHERE cd.trang_thai = 'DANG_CHAY'
  `);
  const suKien = [];
  for (const chuyen of kq.rows || []) {
    const config = await layCauHinhGiamSat(chuyen.tuyen_id, db);
    const mocGps = laNgayHopLe(chuyen.lan_cuoi_gps);
    const mocHeartbeat = laNgayHopLe(chuyen.lan_cuoi_heartbeat);
    const mocCuoi = Math.max(mocGps ?? 0, mocHeartbeat ?? 0);
    const batDau = laNgayHopLe(chuyen.bat_dau_luc) ?? now.getTime();
    const tuLuc = mocCuoi > 0 ? mocCuoi : batDau;
    const giay = Math.max(0, (now.getTime() - tuLuc) / 1000);
    if (giay < Number(config.heartbeat_mat_s)) continue;

    const mucDo = giay >= Number(config.heartbeat_khan_cap_s)
      ? 'KHAN_CAP'
      : 'CANH_BAO';
    const trangThai = mucDo === 'KHAN_CAP'
      ? 'CANH_BAO_KHAN_CAP'
      : 'CANH_BAO_MEM';
    const daCo = await laySuVuTheoLoaiDangHoatDong(chuyen.id, 'MAT_TIN_HIEU', db);
    let suVu = daCo;
    if (!daCo) {
      suVu = await taoSuVu(db, {
        chuyenId: chuyen.id,
        loai: 'MAT_TIN_HIEU',
        mucDo,
        trangThai,
        duLieu: {
          lyDo: 'KHONG_NHAN_GPS_HOAC_HEARTBEAT',
          giayMatTinHieu: Math.round(giay),
        },
        now,
      });
    } else if (daCo.muc_do === 'CANH_BAO' && mucDo === 'KHAN_CAP') {
      const duLieu = {
        ...(daCo.du_lieu && typeof daCo.du_lieu === 'object' ? daCo.du_lieu : {}),
        lyDo: 'KHONG_NHAN_GPS_HOAC_HEARTBEAT',
        giayMatTinHieu: Math.round(giay),
      };
      suVu = await capNhatSuVu(db, daCo.id, {
        muc_do: mucDo,
        trang_thai: trangThai,
        canh_bao_khan_cap_luc: now,
        cap_nhat_luc: now,
        du_lieu: duLieu,
      });
    }
    if (!suVu) continue;
    if (!daCo || suVu.id !== daCo.id || daCo.muc_do !== suVu.muc_do || daCo.muc_do !== mucDo) {
      const canhBao = await taoCanhBao(db, {
        suVuId: suVu.id,
        mucDo,
        kenh: 'UI',
        khoa: `su-vu:${suVu.id}:${mucDo}:UI`,
      });
      if (canhBao) {
        suKien.push({ type: 'su_vu_cap_nhat', data: suVu, canhBao });
      }
    }
  }
  return suKien;
}

function batDauWorkerCanhBao(databasePool = pool, intervalMs = 15000) {
  const timer = setInterval(async () => {
    try {
      const suKien = await quetMatTinHieu(databasePool);
      if (suKien.length > 0) {
        const { phatSuKienAdmin } = require('./giamSatSocket');
        for (const item of suKien) {
          phatSuKienAdmin(item.type, { suVu: item.data, canhBao: item.canhBao });
        }
      }
    } catch (error) {
      console.error('Route alert worker warning:', error?.message || error);
    }
  }, intervalMs);
  if (typeof timer.unref === 'function') timer.unref();
  return timer;
}

module.exports = {
  quetMatTinHieu,
  batDauWorkerCanhBao,
};
