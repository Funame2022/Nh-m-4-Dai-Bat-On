const { truyVan } = require('./db');
const {
  docJson,
  layCauHinhGiamSat,
  damBaoPhienBanHieuLuc,
  laySuVuHoatDong,
} = require('./routeGuidance');
const {
  projectPointToRoute,
  haversineMeters,
  laToaDoHopLe,
} = require('./routeGeometry');
const { guiThongBaoCanhBaoAdmin } = require('./routeNotifications');

const TRANG_THAI_DANG_HOAT_DONG = [
  'MOI',
  'CANH_BAO_MEM',
  'CANH_BAO_KHAN_CAP',
  'CHO_PHE_DUYET',
  'TU_CHOI',
  'LEO_THANG',
];

function queryFn(db) {
  if (db && typeof db.query === 'function') return db.query.bind(db);
  return truyVan;
}

function khacMucDo(a, b) {
  return String(a || '') !== String(b || '');
}

async function taoCanhBao(db, {
  suVuId = null,
  yeuCauId = null,
  mucDo,
  kenh = 'UI',
  khoa,
  lanThu = 1,
}) {
  const query = queryFn(db);
  const kq = await query(`
    INSERT INTO canh_bao_van_hanh
      (su_vu_id, yeu_cau_id, muc_do, kenh, lan_thu, khoa_chong_trung)
    VALUES ($1, $2, $3, $4, $5, $6)
    ON CONFLICT (khoa_chong_trung) DO NOTHING
    RETURNING *
  `, [suVuId, yeuCauId, mucDo, kenh, lanThu, khoa]);
  const canhBao = kq.rows?.[0] ?? null;
  if (canhBao && kenh === 'UI') {
    try {
      await guiThongBaoCanhBaoAdmin(db, {
        loaiSuKien: suVuId ? 'ROUTE_DEVIATION_ALERT' : 'ROUTE_DETOUR_REQUEST',
        tieuDe: suVuId
          ? 'Cảnh báo lệch tuyến'
          : 'Có yêu cầu tuyến thay thế',
        noiDung: suVuId
          ? `Có cảnh báo lệch tuyến mức ${mucDo}. Mở mục Giám sát để xử lý.`
          : 'Tài xế vừa gửi yêu cầu tuyến thay thế, đang chờ duyệt.',
        duLieu: {
          manHinh: 'giamSat',
          suVuId,
          yeuCauId,
          mucDo,
        },
        khoaChongTrung: `canh-bao:${khoa}`,
      });
    } catch (_) {
      // Thông báo đẩy là phụ trợ, không chặn ghi nhận GPS.
    }
  }
  return canhBao;
}

async function taoSuVu(db, {
  chuyenId,
  phienBanId,
  loai = 'LECH_TUYEN',
  mucDo = 'THONG_TIN',
  trangThai = 'MOI',
  viDo = null,
  kinhDo = null,
  crossTrackM = null,
  progressM = null,
  accuracy = null,
  duLieu = {},
  suVuTruocId = null,
  now = new Date(),
}) {
  const query = queryFn(db);
  const kq = await query(`
    INSERT INTO su_vu_lech_tuyen
      (chuyen_di_id, phien_ban_tuyen_id, loai, muc_do, trang_thai,
       vi_do, kinh_do, cross_track_m, progress_m, do_chinh_xac,
       bat_dau_luc, cap_nhat_luc, su_vu_truoc_id, du_lieu)
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $11, $12, $13::jsonb)
    RETURNING *
  `, [
    chuyenId,
    phienBanId,
    loai,
    mucDo,
    trangThai,
    viDo,
    kinhDo,
    crossTrackM,
    progressM,
    accuracy,
    now,
    suVuTruocId,
    JSON.stringify(duLieu),
  ]);
  return kq.rows?.[0] ?? null;
}

async function capNhatSuVu(db, id, fields) {
  const query = queryFn(db);
  const keys = Object.keys(fields);
  if (keys.length === 0) return null;
  const sets = [];
  const params = [];
  let index = 1;
  for (const key of keys) {
    if (key === 'du_lieu') {
      sets.push(`${key} = $${index}::jsonb`);
      params.push(JSON.stringify(fields[key] ?? {}));
    } else {
      sets.push(`${key} = $${index}`);
      params.push(fields[key]);
    }
    index += 1;
  }
  params.push(id);
  const kq = await query(
    `UPDATE su_vu_lech_tuyen SET ${sets.join(', ')} WHERE id = $${index} RETURNING *`,
    params,
  );
  return kq.rows?.[0] ?? null;
}

async function laySuVuTheoLoaiDangHoatDong(chuyenId, loai, db) {
  const query = queryFn(db);
  const kq = await query(`
    SELECT * FROM su_vu_lech_tuyen
    WHERE chuyen_di_id = $1 AND loai = $2
      AND trang_thai::text = ANY($3::text[])
    ORDER BY id DESC
    LIMIT 1
  `, [chuyenId, loai, TRANG_THAI_DANG_HOAT_DONG]);
  return kq.rows?.[0] ?? null;
}

async function taoSuVuGpsNghiNgo(db, {
  chuyenId,
  phienBanId,
  lyDo,
  viDo,
  kinhDo,
  accuracy,
  now,
}) {
  const daCo = await laySuVuTheoLoaiDangHoatDong(chuyenId, 'GPS_NGHI_NGO', db);
  if (daCo) return { suVu: daCo, suKien: [] };
  const suVu = await taoSuVu(db, {
    chuyenId,
    phienBanId,
    loai: 'GPS_NGHI_NGO',
    mucDo: 'KHAN_CAP',
    trangThai: 'CANH_BAO_KHAN_CAP',
    viDo,
    kinhDo,
    accuracy,
    duLieu: { lyDo },
    now,
  });
  if (!suVu) return { suVu: null, suKien: [] };
  const canhBao = await taoCanhBao(db, {
    suVuId: suVu.id,
    mucDo: 'KHAN_CAP',
    kenh: 'UI',
    khoa: `gps-nghi-ngo:${suVu.id}:KHAN_CAP:UI`,
  });
  return {
    suVu,
    suKien: [{ type: 'su_vu_cap_nhat', data: suVu, canhBao }],
  };
}

function thoiDiem(value, fallback) {
  const date = value ? new Date(value) : null;
  return date && !Number.isNaN(date.getTime()) ? date : fallback;
}

function giayTu(a, now) {
  if (!a) return 0;
  const start = new Date(a).getTime();
  if (!Number.isFinite(start)) return 0;
  return Math.max(0, (now.getTime() - start) / 1000);
}

async function xuLyGps({
  chuyenId,
  tuyenId,
  viTriId = null,
  viDo,
  kinhDo,
  doChinhXac = null,
  thoiDiemDo = null,
  isMocked = null,
  db = truyVan,
  now = new Date(),
}) {
  const query = queryFn(db);
  const point = { viDo: Number(viDo), kinhDo: Number(kinhDo) };
  if (!laToaDoHopLe(point)) return { boQua: true, lyDo: 'TOA_DO_KHONG_HOP_LE', suKien: [] };
  const { phienBan } = await damBaoPhienBanHieuLuc({
    chuyenId,
    origin: point,
    db,
  });
  if (!phienBan) return { boQua: true, lyDo: 'CHUA_CO_TUYEN', suKien: [] };
  const segments = docJson(phienBan.segments, []);
  if (!Array.isArray(segments) || segments.length === 0) {
    return { boQua: true, lyDo: 'TUYEN_KHONG_CO_HINH_HOC', suKien: [] };
  }
  const suKienTinHieu = [];
  try {
    const dongMatTin = await query(`
      UPDATE su_vu_lech_tuyen
      SET trang_thai = 'DA_DONG',
          muc_do = 'THONG_TIN',
          ket_thuc_luc = COALESCE(ket_thuc_luc, NOW()),
          cap_nhat_luc = NOW(),
          ly_do_dong = 'DA_CO_GPS_TRO_LAI'
      WHERE chuyen_di_id = $1
        AND loai IN ('MAT_TIN_HIEU', 'QUYEN_VI_TRI')
        AND trang_thai::text NOT IN ('DA_HET_LECH', 'DA_DONG')
      RETURNING *
    `, [chuyenId]);
    for (const suVu of dongMatTin.rows || []) {
      suKienTinHieu.push({ type: 'su_vu_da_ket_thuc', data: suVu });
    }
  } catch (_) {
    // Không để lỗi phụ trợ làm hỏng việc ghi GPS.
  }
  let maTuyen = tuyenId;
  if (!Number.isSafeInteger(Number(maTuyen)) || Number(maTuyen) < 1) {
    const tuyenKq = await query(
      'SELECT tuyen_id FROM chuyen_di WHERE id = $1 LIMIT 1',
      [chuyenId],
    );
    maTuyen = tuyenKq.rows?.[0]?.tuyen_id;
  }
  const config = await layCauHinhGiamSat(maTuyen, db);
  let progressTruoc = null;
  let thoiGianTruoc = null;
  if (viTriId) {
    try {
      const truocKq = await query(`
        SELECT progress_m,
          COALESCE(thoi_diem_do, thoi_diem, nhan_luc) AS thoi_gian
        FROM vi_tri_xe
        WHERE chuyen_di_id = $1
          AND phien_ban_tuyen_id = $2
          AND progress_m IS NOT NULL
          AND id < $3
        ORDER BY id DESC
        LIMIT 1
      `, [chuyenId, phienBan.id, viTriId]);
      const rowTruoc = truocKq.rows?.[0];
      const value = rowTruoc?.progress_m;
      if (Number.isFinite(Number(value))) progressTruoc = Number(value);
      thoiGianTruoc = rowTruoc?.thoi_gian ?? null;
    } catch (_) {
      progressTruoc = null;
      thoiGianTruoc = null;
    }
  }
  const match = projectPointToRoute(point, segments, {
    previousProgressMeters: progressTruoc,
  });
  if (!match) return { boQua: true, lyDo: 'KHONG_CHIEU_DUOC_TUYEN', suKien: [] };
  if (match.vuotRangBuocTienDo) {
    const hienTai = thoiDiem(thoiDiemDo, now);
    const truoc = thoiDiem(thoiGianTruoc, null);
    const giay = truoc ? (hienTai.getTime() - truoc.getTime()) / 1000 : null;
    const coTheDiChuyen = progressTruoc !== null &&
      giay !== null && giay > 0 &&
      match.progressMeters > progressTruoc &&
      (match.progressMeters - progressTruoc) <=
        (Number(config.toc_do_toi_da_km_h) / 3.6) * giay + 200;
    if (!coTheDiChuyen) {
      return {
        boQua: true,
        lyDo: 'NHUAY_TIEN_DO_TUYEN',
        match,
        phienBan,
        suKien: suKienTinHieu,
      };
    }
  }
  const accuracy = Number.isFinite(Number(doChinhXac)) && Number(doChinhXac) >= 0
    ? Number(doChinhXac)
    : null;

  if (viTriId) {
    await query(`
      UPDATE vi_tri_xe
      SET phien_ban_tuyen_id = $1, cross_track_m = $2, progress_m = $3,
          nhan_luc = NOW(), chat_luong = $4
      WHERE id = $5
    `, [
      phienBan.id,
      Math.round(match.distanceMeters * 100) / 100,
      Math.round(match.progressMeters * 100) / 100,
      accuracy === null || accuracy > config.do_chinh_xac_toi_da_m
        ? 'GPS_KHONG_DU_TIN_CAY'
        : 'HOP_LE',
      viTriId,
    ]);
  }

  if (isMocked === true) {
    return {
      ...(await taoSuVuGpsNghiNgo(db, {
        chuyenId,
        phienBanId: phienBan.id,
        lyDo: 'MOCK_LOCATION',
        viDo: point.viDo,
        kinhDo: point.kinhDo,
        accuracy,
        now,
      })),
      match,
      phienBan,
      boQua: false,
      suKien: suKienTinHieu,
    };
  }

  if (viTriId && accuracy !== null) {
    const truocKq = await query(`
      SELECT vi_do, kinh_do, thoi_diem_do, thoi_diem
      FROM vi_tri_xe
      WHERE chuyen_di_id = $1 AND id < $2
      ORDER BY id DESC
      LIMIT 1
    `, [chuyenId, viTriId]);
    const truoc = truocKq.rows?.[0];
    if (truoc) {
      const thoiGianTruoc = thoiDiem(truoc.thoi_diem_do || truoc.thoi_diem, null);
      const hienTai = thoiDiem(thoiDiemDo, now);
      const giay = thoiGianTruoc ? (hienTai.getTime() - thoiGianTruoc.getTime()) / 1000 : NaN;
      const khoangCach = haversineMeters(
        { viDo: Number(truoc.vi_do), kinhDo: Number(truoc.kinh_do) },
        point,
      );
      if (
        Number.isFinite(giay) && giay > 0 && giay <= 120 &&
        Number.isFinite(khoangCach) &&
        khoangCach > (Number(config.toc_do_toi_da_km_h) / 3.6) * giay + 200
      ) {
        return {
          ...(await taoSuVuGpsNghiNgo(db, {
            chuyenId,
            phienBanId: phienBan.id,
            lyDo: 'NHUAY_VI_TRI_BAT_THUONG',
            viDo: point.viDo,
            kinhDo: point.kinhDo,
            accuracy,
            now,
          })),
          match,
          phienBan,
          boQua: false,
          suKien: suKienTinHieu,
        };
      }
    }
  }

  if (accuracy === null || accuracy > config.do_chinh_xac_toi_da_m) {
    await capNhatSuVuChatLuong(db, {
      chuyenId,
      phienBanId: phienBan.id,
      viDo: point.viDo,
      kinhDo: point.kinhDo,
      accuracy,
      match,
      now,
    });
    return {
      boQua: false,
      chatLuong: 'GPS_KHONG_DU_TIN_CAY',
      match,
      phienBan,
      suKien: suKienTinHieu,
    };
  }

  const dieuChinh = Math.max(0, match.distanceMeters - accuracy);
  const vuotMem = dieuChinh > Number(config.corridor_mem_m);
  const vuotKhanCap = dieuChinh > Number(config.corridor_khan_cap_m);
  const trongNguongPhucHoi = dieuChinh <= Number(config.nguong_phuc_hoi_m);
  let suVu = await laySuVuTheoLoaiDangHoatDong(chuyenId, 'LECH_TUYEN', db);
  let duLieu = docJson(suVu?.du_lieu, {});
  if (!duLieu || typeof duLieu !== 'object') duLieu = {};
  const nowIso = now.toISOString();
  const suKien = [];
  let created = false;
  const coSan = !!suVu;

  if (vuotKhanCap) {
    if (!duLieu.viPhamMemTu) duLieu.viPhamMemTu = nowIso;
    if (!duLieu.viPhamKhanTu) duLieu.viPhamKhanTu = nowIso;
    duLieu.trongNguongTu = null;
    const duMem = giayTu(duLieu.viPhamMemTu, now);
    const duKhanCap = giayTu(duLieu.viPhamKhanTu, now);
    const duDeKhanCap = duKhanCap >= Number(config.thoi_gian_khan_cap_s ?? 0);
    const duDeMem = duMem >= Number(config.thoi_gian_mem_s ?? 0);

    if (!suVu && (duDeMem || duDeKhanCap)) {
      suVu = await taoSuVu(db, {
        chuyenId,
        phienBanId: phienBan.id,
        mucDo: duDeKhanCap ? 'KHAN_CAP' : 'CANH_BAO',
        trangThai: duDeKhanCap ? 'CANH_BAO_KHAN_CAP' : 'CANH_BAO_MEM',
        viDo: point.viDo,
        kinhDo: point.kinhDo,
        crossTrackM: match.distanceMeters,
        progressM: match.progressMeters,
        accuracy,
        duLieu,
        now,
      });
      created = true;
    }

    if (suVu && duDeKhanCap) {
      const laTuChoi = ['TU_CHOI', 'LEO_THANG'].includes(suVu.trang_thai);
      const mucMoi = laTuChoi ? 'NGHIEM_TRONG' : 'KHAN_CAP';
      const trangThaiMoi = suVu.trang_thai === 'CHO_PHE_DUYET'
        ? suVu.trang_thai
        : laTuChoi
          ? 'LEO_THANG'
          : 'CANH_BAO_KHAN_CAP';
      const canCapNhat = created ||
        khacMucDo(suVu.muc_do, mucMoi) ||
        khacMucDo(suVu.trang_thai, trangThaiMoi);
      if (canCapNhat) {
        suVu = await capNhatSuVu(db, suVu.id, {
          muc_do: mucMoi,
          trang_thai: trangThaiMoi,
          vi_do: point.viDo,
          kinh_do: point.kinhDo,
          cross_track_m: match.distanceMeters,
          progress_m: match.progressMeters,
          do_chinh_xac: accuracy,
          canh_bao_khan_cap_luc: suVu.canh_bao_khan_cap_luc || now,
          cap_nhat_luc: now,
          du_lieu: duLieu,
        }) || suVu;
        const canhBao = await taoCanhBao(db, {
          suVuId: suVu.id,
          mucDo: mucMoi,
          kenh: 'UI',
          khoa: `su-vu:${suVu.id}:${mucMoi}:UI`,
        });
        if (!created && canhBao) {
          suKien.push({ type: 'su_vu_cap_nhat', data: suVu, canhBao });
        }
      } else {
        suVu = await capNhatSuVu(db, suVu.id, {
          vi_do: point.viDo,
          kinh_do: point.kinhDo,
          cross_track_m: match.distanceMeters,
          progress_m: match.progressMeters,
          do_chinh_xac: accuracy,
          cap_nhat_luc: now,
          du_lieu: duLieu,
        }) || suVu;
      }
    } else if (suVu && !created) {
      suVu = await capNhatSuVu(db, suVu.id, {
        vi_do: point.viDo,
        kinh_do: point.kinhDo,
        cross_track_m: match.distanceMeters,
        progress_m: match.progressMeters,
        do_chinh_xac: accuracy,
        cap_nhat_luc: now,
        du_lieu: duLieu,
      }) || suVu;
    } else if (!suVu) {
      return {
        boQua: false,
        chatLuong: 'HOP_LE',
        match,
        phienBan,
        suKien: suKienTinHieu,
        dangTheoDoi: true,
      };
    }
  } else if (vuotMem) {
    duLieu.viPhamKhanTu = null;
    duLieu.trongNguongTu = null;
    if (!duLieu.viPhamMemTu) duLieu.viPhamMemTu = nowIso;
    const duMem = giayTu(duLieu.viPhamMemTu, now);
    if (!suVu && duMem >= Number(config.thoi_gian_mem_s ?? 0)) {
      suVu = await taoSuVu(db, {
        chuyenId,
        phienBanId: phienBan.id,
        mucDo: 'CANH_BAO',
        trangThai: 'CANH_BAO_MEM',
        viDo: point.viDo,
        kinhDo: point.kinhDo,
        crossTrackM: match.distanceMeters,
        progressM: match.progressMeters,
        accuracy,
        duLieu,
        now,
      });
      created = true;
    } else if (suVu) {
      suVu = await capNhatSuVu(db, suVu.id, {
        vi_do: point.viDo,
        kinh_do: point.kinhDo,
        cross_track_m: match.distanceMeters,
        progress_m: match.progressMeters,
        do_chinh_xac: accuracy,
        cap_nhat_luc: now,
        du_lieu: duLieu,
      }) || suVu;
    }
  } else if (trongNguongPhucHoi) {
    duLieu.viPhamMemTu = null;
    duLieu.viPhamKhanTu = null;
    if (!duLieu.trongNguongTu) duLieu.trongNguongTu = nowIso;
    if (suVu) {
      const duPhucHoi = giayTu(duLieu.trongNguongTu, now);
      if (duPhucHoi >= Number(config.thoi_gian_phuc_hoi_s ?? 0)) {
        suVu = await capNhatSuVu(db, suVu.id, {
          muc_do: 'THONG_TIN',
          trang_thai: 'DA_HET_LECH',
          ket_thuc_luc: now,
          ly_do_dong: 'DA_TRO_LAI_TUYEN',
          vi_do: point.viDo,
          kinh_do: point.kinhDo,
          cross_track_m: match.distanceMeters,
          progress_m: match.progressMeters,
          cap_nhat_luc: now,
          du_lieu: duLieu,
        }) || suVu;
        suKien.push({ type: 'su_vu_da_ket_thuc', data: suVu });
        suVu = null;
      } else {
        suVu = await capNhatSuVu(db, suVu.id, {
          vi_do: point.viDo,
          kinh_do: point.kinhDo,
          cross_track_m: match.distanceMeters,
          progress_m: match.progressMeters,
          do_chinh_xac: accuracy,
          cap_nhat_luc: now,
          du_lieu: duLieu,
        }) || suVu;
      }
    }
  } else {
    duLieu.viPhamMemTu = null;
    duLieu.viPhamKhanTu = null;
    duLieu.trongNguongTu = null;
    if (suVu) {
      suVu = await capNhatSuVu(db, suVu.id, {
        vi_do: point.viDo,
        kinh_do: point.kinhDo,
        cross_track_m: match.distanceMeters,
        progress_m: match.progressMeters,
        do_chinh_xac: accuracy,
        cap_nhat_luc: now,
        du_lieu: duLieu,
      }) || suVu;
    }
  }

  if (created && suVu) {
    const mucDo = suVu.muc_do || 'CANH_BAO';
    const canhBao = await taoCanhBao(db, {
      suVuId: suVu.id,
      mucDo,
      kenh: 'UI',
      khoa: `su-vu:${suVu.id}:${mucDo}:UI`,
    });
    suKien.push({ type: 'su_vu_cap_nhat', data: suVu, canhBao });
  }
  return {
    boQua: false,
    chatLuong: 'HOP_LE',
    match,
    phienBan,
    suVu,
    suKien: [...suKienTinHieu, ...suKien],
    dangTheoDoi: !!suVu,
  };
}

async function capNhatSuVuChatLuong(db, {
  chuyenId,
  phienBanId,
  viDo,
  kinhDo,
  accuracy,
  match,
  now,
}) {
  const daCo = await laySuVuTheoLoaiDangHoatDong(chuyenId, 'GPS_YEU', db);
  if (daCo) {
    const duLieu = docJson(daCo.du_lieu, {});
    duLieu.lanCuoi = now.toISOString();
    await capNhatSuVu(db, daCo.id, {
      vi_do: viDo,
      kinh_do: kinhDo,
      cross_track_m: match?.distanceMeters ?? null,
      progress_m: match?.progressMeters ?? null,
      do_chinh_xac: accuracy,
      cap_nhat_luc: now,
      du_lieu: duLieu,
    });
  }
}

async function xuLyGpsAnToan(args) {
  try {
    return await xuLyGps(args);
  } catch (error) {
    console.error('Route monitor warning:', error?.message || error);
    return { boQua: true, lyDo: 'LOI_THEO_DOI_TUYEN', suKien: [] };
  }
}

module.exports = {
  TRANG_THAI_DANG_HOAT_DONG,
  taoCanhBao,
  taoSuVu,
  capNhatSuVu,
  xuLyGps,
  xuLyGpsAnToan,
  laySuVuTheoLoaiDangHoatDong,
};
