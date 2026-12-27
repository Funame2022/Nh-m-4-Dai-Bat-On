const { truyVan, trongGiaoDich } = require('./db');
const goongMaps = require('./goongMaps');
const { boSungToaDoDiemDung } = require('./diemDungToaDo');
const {
  projectPointToRoute,
  laToaDoHopLe,
} = require('./routeGeometry');
const { guiThongBaoCanhBaoAdmin } = require('./routeNotifications');

const CAU_HINH_MAC_DINH = Object.freeze({
  loai_hinh: 'DO_THI',
  corridor_mem_m: 60,
  thoi_gian_mem_s: 15,
  corridor_khan_cap_m: 120,
  thoi_gian_khan_cap_s: 10,
  nguong_phuc_hoi_m: 30,
  thoi_gian_phuc_hoi_s: 10,
  do_chinh_xac_toi_da_m: 50,
  toc_do_toi_da_km_h: 140,
  heartbeat_mat_s: 30,
  heartbeat_khan_cap_s: 90,
});

function taoLoi(trangThai, message) {
  const error = new Error(message);
  error.trangThai = trangThai;
  return error;
}

function laSoHopLe(giaTri, min, max) {
  if (giaTri === null || giaTri === undefined || giaTri === '') return false;
  const so = Number(giaTri);
  return Number.isFinite(so) && so >= min && so <= max;
}

function docJson(giaTri, fallback) {
  if (giaTri === null || giaTri === undefined) return fallback;
  if (typeof giaTri === 'string') {
    try {
      return JSON.parse(giaTri);
    } catch (_) {
      return fallback;
    }
  }
  return giaTri;
}

function queryFn(db) {
  if (db && typeof db.query === 'function') return db.query.bind(db);
  return truyVan;
}

function tinhToanDiemDungTheoTuyen(stops, segments, legs, durationSeconds) {
  const stopsCoTienDo = (Array.isArray(stops) ? stops : []).map((diem, index) => {
    const viDo = Number(diem.vi_do ?? diem.viDo);
    const kinhDo = Number(diem.kinh_do ?? diem.kinhDo);
    const match = laToaDoHopLe({ viDo, kinhDo })
      ? projectPointToRoute({ viDo, kinhDo }, segments)
      : null;
    return {
      ...diem,
      vi_do: viDo,
      kinh_do: kinhDo,
      thu_tu: diem.thu_tu ?? index + 1,
      legIndex: index,
      progressMeters: match ? Math.round(match.progressMeters * 100) / 100 : null,
      crossTrackMeters: match ? Math.round(match.distanceMeters * 100) / 100 : null,
    };
  });
  const total = stopsCoTienDo.reduce((max, diem) => (
    Number.isFinite(diem.progressMeters) ? Math.max(max, diem.progressMeters) : max
  ), 0);
  return {
    stops: stopsCoTienDo.map((diem) => {
      const leg = Array.isArray(legs) ? legs[diem.legIndex] : null;
      const legDuration = Number(leg?.durationSeconds);
      const legDistance = Number(leg?.distanceMeters);
      const partial = Number.isFinite(leg?.partialProgress) ? leg.partialProgress : 0;
      return {
        ...diem,
        etaSeconds: Number.isFinite(legDuration) && Number.isFinite(total) && total > 0
          ? Math.round((durationSeconds ?? 0) * (Math.max(0, diem.progressMeters ?? 0) / total))
          : null,
        legDistanceMeters: Number.isFinite(legDistance) ? legDistance : null,
        partialProgress: partial,
      };
    }),
    total,
  };
}

function ganTienDoBuoc(steps, segments) {
  if (!Array.isArray(steps)) return [];
  return steps.map((step, index) => {
    const batDau = laToaDoHopLe({ viDo: step.viDo, kinhDo: step.kinhDo })
      ? projectPointToRoute({ viDo: step.viDo, kinhDo: step.kinhDo }, segments)
      : null;
    const ketThuc = laToaDoHopLe({ viDo: step.viDoCuoi, kinhDo: step.kinhDoCuoi })
      ? projectPointToRoute({ viDo: step.viDoCuoi, kinhDo: step.kinhDoCuoi }, segments)
      : null;
    return {
      ...step,
      thu_tu: step.thu_tu ?? index + 1,
      batDauM: batDau ? Math.round(batDau.progressMeters * 100) / 100 : null,
      ketThucM: ketThuc ? Math.round(ketThuc.progressMeters * 100) / 100 : null,
      hienThi: typeof step.huongDan === 'string' ? step.huongDan : '',
    };
  });
}

async function layCauHinhGiamSat(tuyenId, db = truyVan) {
  const query = queryFn(db);
  try {
    const kq = await query(
      'SELECT * FROM cau_hinh_giam_sat WHERE tuyen_id = $1 LIMIT 1',
      [tuyenId],
    );
    if (kq.rows?.[0]) return { ...CAU_HINH_MAC_DINH, ...kq.rows[0] };
  } catch (_) {
    // Migration chưa chạy hoặc DB test chưa có bảng: dùng cấu hình mặc định.
  }
  return { ...CAU_HINH_MAC_DINH };
}

async function layChuyenVaDiemDung(chuyenId, db = truyVan) {
  const query = queryFn(db);
  const chuyenKq = await query(
    'SELECT cd.*, t.ten_tuyen FROM chuyen_di cd JOIN tuyen t ON t.id = cd.tuyen_id WHERE cd.id = $1',
    [chuyenId],
  );
  const chuyen = chuyenKq.rows?.[0];
  if (!chuyen) throw taoLoi(404, 'Không tìm thấy chuyến đi.');
  const cauHinh = docJson(chuyen.cau_hinh_chot, null);
  let rows;
  if (Array.isArray(cauHinh?.diemDung)) {
    rows = cauHinh.diemDung;
  } else {
    const kq = await query(`
      SELECT id, thu_tu, ten, vi_do, kinh_do, gio_du_kien,
        gio_du_kien_don_sang, gio_du_kien_tra_chieu
      FROM diem_dung
      WHERE tuyen_id = $1
      ORDER BY thu_tu ASC
    `, [chuyen.tuyen_id]);
    rows = kq.rows || [];
  }
  let stops = [];
  try {
    stops = await boSungToaDoDiemDung(rows);
  } catch (_) {
    stops = rows;
  }
  if (!Array.isArray(stops) || stops.length === 0) {
    throw taoLoi(409, 'Tuyến chưa có điểm dừng để dẫn đường.');
  }
  const thieu = stops.find((diem) =>
    !laToaDoHopLe({ viDo: diem.vi_do ?? diem.viDo, kinhDo: diem.kinh_do ?? diem.kinhDo }));
  if (thieu) {
    throw taoLoi(
      409,
      `Điểm dừng ${thieu.thu_tu ?? ''}. ${thieu.ten ?? ''} chưa có tọa độ hợp lệ.`.trim(),
    );
  }
  return { chuyen, stops };
}

async function layPhienBanTheoId(id, db = truyVan) {
  if (!id) return null;
  const query = queryFn(db);
  const kq = await query('SELECT * FROM phien_ban_tuyen WHERE id = $1', [id]);
  return kq.rows?.[0] ?? null;
}

async function layTienDoTruoc(chuyenId, phienBanId, db = truyVan) {
  const query = queryFn(db);
  try {
    const kq = await query(`
      SELECT progress_m
      FROM vi_tri_xe
      WHERE chuyen_di_id = $1
        AND phien_ban_tuyen_id = $2
        AND progress_m IS NOT NULL
      ORDER BY id DESC
      LIMIT 1
    `, [chuyenId, phienBanId]);
    const value = kq.rows?.[0]?.progress_m;
    return Number.isFinite(Number(value)) ? Number(value) : null;
  } catch (_) {
    return null;
  }
}

async function layPhienBanHieuLuc(chuyenId, db = truyVan, { viTri = null } = {}) {
  const query = queryFn(db);
  let kq = await query(`
    SELECT * FROM phien_ban_tuyen
    WHERE chuyen_di_id = $1 AND trang_thai = 'HIEU_LUC'
    ORDER BY phien_ban DESC
    LIMIT 1
  `, [chuyenId]);
  let active = kq.rows?.[0] ?? null;
  if (!active) return null;

  let hetHan = false;
  if (active.hieu_luc_den && new Date(active.hieu_luc_den).getTime() <= Date.now()) {
    hetHan = true;
  }
  if (
    !hetHan &&
    active.pham_vi_duyet === 'DEN_DIEM_DUNG_KE_TIEP' &&
    active.diem_dung_ket_thuc_id &&
    viTri &&
    laToaDoHopLe(viTri)
  ) {
    const stops = docJson(active.diem_dung, []);
    const stopKetThuc = Array.isArray(stops)
      ? stops.find((stop) => Number(stop.id) === Number(active.diem_dung_ket_thuc_id))
      : null;
    const match = projectPointToRoute(viTri, docJson(active.segments, []));
    if (
      stopKetThuc &&
      Number.isFinite(Number(stopKetThuc.progressMeters)) &&
      match &&
      match.progressMeters >= Number(stopKetThuc.progressMeters) - 5
    ) {
      hetHan = true;
    }
  }
  if (!hetHan) return active;

  await query(
    "UPDATE phien_ban_tuyen SET trang_thai = 'HET_HIEU_LUC', hieu_luc_den = COALESCE(hieu_luc_den, NOW()) WHERE id = $1",
    [active.id],
  );
  const truoc = await query(`
    SELECT * FROM phien_ban_tuyen
    WHERE chuyen_di_id = $1 AND id <> $2
      AND loai IN ('GOC', 'THAY_THE_DA_DUYET')
      AND trang_thai = 'HET_HIEU_LUC'
    ORDER BY phien_ban DESC
    LIMIT 1
  `, [chuyenId, active.id]);
  if (truoc.rows?.[0]) {
    await query(
      "UPDATE phien_ban_tuyen SET trang_thai = 'HIEU_LUC', hieu_luc_den = NULL WHERE id = $1",
      [truoc.rows[0].id],
    );
    return layPhienBanHieuLuc(chuyenId, db, { viTri: null });
  }
  return null;
}

async function taoPhienBanTuGoong({
  chuyenId,
  origin,
  stops,
  loai = 'GOC',
  trangThai = 'HIEU_LUC',
  taoBoi = null,
  phamViDuyet = null,
  diemDungKetThucId = null,
  hieuLucDen = null,
  db = truyVan,
}) {
  const query = queryFn(db);
  if (!laToaDoHopLe(origin)) throw taoLoi(400, 'Vị trí hiện tại không hợp lệ.');
  const duongDi = await goongMaps.layChiDuongChiTiet(
    { viDo: Number(origin.viDo), kinhDo: Number(origin.kinhDo) },
    stops.map((diem) => ({
      viDo: Number(diem.vi_do ?? diem.viDo),
      kinhDo: Number(diem.kinh_do ?? diem.kinhDo),
    })),
  );
  const segments = duongDi.segments || [];
  const legs = duongDi.legs || [];
  const steps = ganTienDoBuoc(duongDi.steps || [], segments);
  const tinh = tinhToanDiemDungTheoTuyen(
    stops,
    segments,
    legs,
    duongDi.durationSeconds,
  );
  const versionKq = await query(
    'SELECT COALESCE(MAX(phien_ban), 0) + 1 AS phien_ban FROM phien_ban_tuyen WHERE chuyen_di_id = $1',
    [chuyenId],
  );
  const phienBan = Number(versionKq.rows?.[0]?.phien_ban ?? 1);
  const kq = await query(`
    INSERT INTO phien_ban_tuyen
      (chuyen_di_id, phien_ban, loai, nguon, segments, legs, steps, diem_dung,
       tong_khoang_cach_m, tong_thoi_gian_s, trang_thai, pham_vi_duyet,
       diem_dung_ket_thuc_id, hieu_luc_tu, hieu_luc_den, tao_boi)
    VALUES
      ($1, $2, $3, 'GOONG', $4::jsonb, $5::jsonb, $6::jsonb, $7::jsonb,
       $8, $9, $10, $11, $12,
       CASE WHEN $10 = 'HIEU_LUC' THEN NOW() ELSE NULL END,
       $13, $14)
    RETURNING *
  `, [
    chuyenId,
    phienBan,
    loai,
    JSON.stringify(segments),
    JSON.stringify(legs),
    JSON.stringify(steps),
    JSON.stringify(tinh.stops),
    duongDi.distanceMeters,
    duongDi.durationSeconds,
    trangThai,
    phamViDuyet,
    diemDungKetThucId,
    hieuLucDen,
    taoBoi,
  ]);
  return {
    ...kq.rows[0],
    segments,
    legs,
    steps,
    diem_dung: tinh.stops,
  };
}

async function damBaoPhienBanHieuLuc({
  chuyenId,
  origin,
  db = truyVan,
  taoBoi = null,
}) {
  const coSan = await layPhienBanHieuLuc(chuyenId, db, { viTri: origin });
  if (coSan) return { phienBan: coSan, vuaTao: false };
  const { chuyen, stops } = await layChuyenVaDiemDung(chuyenId, db);
  if (chuyen.trang_thai && !['DANG_CHAY', 'CHUA_CHAY'].includes(chuyen.trang_thai)) {
    throw taoLoi(409, 'Chuyến không còn hoạt động để tạo tuyến dẫn đường.');
  }
  try {
    const phienBan = await taoPhienBanTuGoong({
      chuyenId,
      origin,
      stops,
      loai: 'GOC',
      trangThai: 'HIEU_LUC',
      taoBoi,
      db,
    });
    return { phienBan, vuaTao: true };
  } catch (error) {
    // Hai tiến trình (dẫn đường và GPS nền) có thể cùng tạo baseline lần đầu.
    if (error?.code === '23505') {
      const daTao = await layPhienBanHieuLuc(chuyenId, db, { viTri: origin });
      if (daTao) return { phienBan: daTao, vuaTao: false };
    }
    throw error;
  }
}

function chonBuocKeTiep(phienBan, nextStopIndex, progressMeters) {
  const steps = docJson(phienBan.steps, []);
  if (!Array.isArray(steps) || steps.length === 0) return null;
  const theoChang = steps.filter((step) => (
    Number(step.legIndex) === Number(nextStopIndex)
  ));
  const ungVien = (theoChang.length > 0 ? theoChang : steps).find((step) => {
    const ketThuc = Number(step.ketThucM);
    const batDau = Number(step.batDauM);
    if (!Number.isFinite(ketThuc)) return true;
    return ketThuc >= progressMeters &&
      (!Number.isFinite(batDau) || batDau <= progressMeters + 500);
  });
  return ungVien || theoChang[0] || steps[0] || null;
}

function timDiemDungKeTiep(stops, progressMeters) {
  const nextStopIndex = stops.findIndex((stop) => (
    !Number.isFinite(Number(stop.progressMeters)) ||
    Number(stop.progressMeters) >= progressMeters - 5
  ));
  if (nextStopIndex < 0) {
    return { nextStopIndex: stops.length, nextStop: null, distanceToNext: null };
  }
  const nextStop = stops[nextStopIndex];
  return {
    nextStopIndex,
    nextStop,
    distanceToNext: Number.isFinite(Number(nextStop.progressMeters))
      ? Math.max(0, Number(nextStop.progressMeters) - progressMeters)
      : null,
  };
}

function tinhTienDoVaDiemDung(phienBan, origin, {
  previousProgressMeters = null,
} = {}) {
  const segments = docJson(phienBan.segments, []);
  const stops = docJson(phienBan.diem_dung, []);
  const match = projectPointToRoute(origin, segments, {
    previousProgressMeters,
  }) || {
    distanceMeters: null,
    progressMeters: 0,
    totalMeters: Number(phienBan.tong_khoang_cach_m) || 0,
  };
  const dungTienDoTruoc = match.vuotRangBuocTienDo &&
    Number.isFinite(Number(previousProgressMeters));
  const progress = dungTienDoTruoc
    ? Math.max(0, Math.min(Number(previousProgressMeters), match.totalMeters ?? 0))
    : Math.max(0, Math.min(match.progressMeters ?? 0, match.totalMeters ?? 0));
  const { nextStopIndex, nextStop, distanceToNext } =
    timDiemDungKeTiep(stops, progress);
  const remaining = Math.max(0, (match.totalMeters || 0) - progress);
  const totalDuration = Number(phienBan.tong_thoi_gian_s);
  const totalDistance = Number(phienBan.tong_khoang_cach_m) || match.totalMeters || 0;
  const eta = Number.isFinite(totalDuration) && totalDistance > 0
    ? Math.round(totalDuration * (remaining / totalDistance))
    : null;
  const stopsHienThi = stops.map((stop, index) => ({
    ...stop,
    trang_thai: index < nextStopIndex
      ? 'DA_HOAN_THANH'
      : index === nextStopIndex
        ? 'SAP_DEN'
        : 'DU_KIEN',
    khoang_cach_tuyen_m: Number.isFinite(Number(stop.progressMeters))
      ? Math.max(0, Math.round(Number(stop.progressMeters) - progress))
      : null,
    phut_con_lai: Number.isFinite(eta) && Number.isFinite(Number(stop.progressMeters)) &&
      Number.isFinite(totalDistance) && totalDistance > 0
      ? Math.max(0, Math.ceil((totalDuration * (Math.max(0, Number(stop.progressMeters) - progress) / totalDistance)) / 60))
      : null,
    batDauM: undefined,
  }));
  for (const stop of stopsHienThi) {
    delete stop.progressMeters;
    delete stop.crossTrackMeters;
    delete stop.batDauM;
    delete stop.crossTrackMeters;
    delete stop.legIndex;
  }
  const buoc = chonBuocKeTiep(phienBan, nextStopIndex, progress);
  return {
    match,
    progress,
    nextStopIndex,
    nextStop,
    distanceToNext,
    remaining,
    eta,
    stopsHienThi,
    keTiep: buoc
      ? {
          thu_tu: buoc.thu_tu ?? null,
          huongDan: buoc.huongDan ?? buoc.hienThi ?? '',
          khoangCachM: buoc.khoangCachM ?? null,
          thoiGianS: buoc.thoiGianS ?? null,
        }
      : null,
    vuotRangBuocTienDo: !!match.vuotRangBuocTienDo,
  };
}

async function laySuVuHoatDong(chuyenId, db = truyVan) {
  const query = queryFn(db);
  try {
    const kq = await query(`
      SELECT * FROM su_vu_lech_tuyen
      WHERE chuyen_di_id = $1
        AND trang_thai NOT IN ('DA_HET_LECH', 'DA_DONG')
      ORDER BY id DESC
      LIMIT 1
    `, [chuyenId]);
    return kq.rows?.[0] ?? null;
  } catch (_) {
    return null;
  }
}

async function layYeuCauChoDuyet(chuyenId, db = truyVan) {
  const query = queryFn(db);
  try {
    const kq = await query(`
      SELECT * FROM yeu_cau_tuyen_thay_the
      WHERE chuyen_di_id = $1 AND trang_thai = 'CHO_DUYET'
      ORDER BY id DESC
      LIMIT 1
    `, [chuyenId]);
    return kq.rows?.[0] ?? null;
  } catch (_) {
    return null;
  }
}

async function layDanDuong({ chuyenId, origin, db = truyVan, taoBoi = null }) {
  const { phienBan } = await damBaoPhienBanHieuLuc({
    chuyenId,
    origin,
    db,
    taoBoi,
  });
  const tienDoTruoc = await layTienDoTruoc(chuyenId, phienBan.id, db);
  const tinh = tinhTienDoVaDiemDung(phienBan, origin, {
    previousProgressMeters: tienDoTruoc,
  });
  const activeAlert = await laySuVuHoatDong(chuyenId, db);
  const choDuyet = await layYeuCauChoDuyet(chuyenId, db);
  return {
    routeVersion: {
      id: phienBan.id,
      phienBan: phienBan.phien_ban,
      loai: phienBan.loai,
      nguon: phienBan.nguon,
      trangThai: phienBan.trang_thai,
      tongKhoangCachM: phienBan.tong_khoang_cach_m,
      tongThoiGianS: phienBan.tong_thoi_gian_s,
      phamViDuyet: phienBan.pham_vi_duyet ?? null,
      hieuLucDen: phienBan.hieu_luc_den ?? null,
    },
    segments: docJson(phienBan.segments, []),
    legs: docJson(phienBan.legs, []),
    diemDung: tinh.stopsHienThi,
    distanceMeters: tinh.remaining,
    durationSeconds: tinh.eta,
    tienDo: {
      progressM: tinh.progress,
      crossTrackM: tinh.match.distanceMeters,
      vuotRangBuocTienDo: tinh.vuotRangBuocTienDo,
      nextStopIndex: tinh.nextStopIndex,
      nextStopId: tinh.nextStop?.id ?? null,
      nextStopTen: tinh.nextStop?.ten ?? null,
      distanceToNextStopMeters: tinh.distanceToNext,
      remainingDistanceMeters: tinh.remaining,
      etaSeconds: tinh.eta,
    },
    huongDanKeTiep: tinh.keTiep,
    activeAlert,
    yeuCauChoDuyet: choDuyet,
  };
}

async function taoYeuCauThayThe({
  chuyenId,
  nguoiDungId,
  lyDo,
  ghiChu = null,
  origin,
  doChinhXac = null,
  phamViDuyet = 'DEN_DIEM_DUNG_KE_TIEP',
  hieuLucDen = null,
  db = truyVan,
}) {
  const query = queryFn(db);
  const { phienBan: hienTai } = await damBaoPhienBanHieuLuc({
    chuyenId,
    origin,
    db,
    taoBoi: nguoiDungId,
  });
  const daCo = await layYeuCauChoDuyet(chuyenId, db);
  if (daCo) throw taoLoi(409, 'Đã có yêu cầu tuyến thay thế đang chờ duyệt.');
  const match = projectPointToRoute(origin, docJson(hienTai.segments, []));
  const tatCaDiemDung = docJson(hienTai.diem_dung, []);
  const conLai = tatCaDiemDung.filter((diem) => (
    !match ||
    !Number.isFinite(Number(diem.progressMeters)) ||
    Number(diem.progressMeters) >= match.progressMeters - 20
  ));
  const diemDungDeXuat = conLai.length > 0 ? conLai : tatCaDiemDung;
  const deXuat = await taoPhienBanTuGoong({
    chuyenId,
    origin,
    stops: diemDungDeXuat,
    loai: 'THAY_THE_DE_XUAT',
    trangThai: 'DE_XUAT',
    taoBoi: nguoiDungId,
    db,
  });
  const suVu = await laySuVuHoatDong(chuyenId, db);
  const kq = await query(`
    INSERT INTO yeu_cau_tuyen_thay_the
      (chuyen_di_id, su_vu_id, phien_ban_hien_tai_id, phien_ban_de_xuat_id,
       nguoi_gui_id, ly_do, ghi_chu, vi_do, kinh_do, do_chinh_xac,
       pham_vi_duyet, hieu_luc_den)
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
    RETURNING *
  `, [
    chuyenId,
    suVu?.id ?? null,
    hienTai.id,
    deXuat.id,
    nguoiDungId,
    lyDo,
    ghiChu,
    Number(origin.viDo),
    Number(origin.kinhDo),
    doChinhXac,
    phamViDuyet,
    hieuLucDen,
  ]);
  const yeuCau = kq.rows[0];
  if (suVu) {
    await query(`
      UPDATE su_vu_lech_tuyen
      SET trang_thai = 'CHO_PHE_DUYET',
          muc_do = CASE
            WHEN muc_do IN ('KHAN_CAP', 'NGHIEM_TRONG') THEN muc_do
            ELSE 'CANH_BAO'
          END,
          cap_nhat_luc = NOW()
      WHERE id = $1
    `, [suVu.id]);
  }
  await query(`
    INSERT INTO canh_bao_van_hanh
      (su_vu_id, yeu_cau_id, muc_do, kenh, khoa_chong_trung)
    VALUES ($1, $2, 'CANH_BAO', 'UI', $3)
    ON CONFLICT (khoa_chong_trung) DO NOTHING
  `, [suVu?.id ?? null, yeuCau.id, `yeu-cau:${yeuCau.id}:moi`]);
  try {
    await guiThongBaoCanhBaoAdmin(db, {
      loaiSuKien: 'ROUTE_DETOUR_REQUEST',
      tieuDe: 'Có yêu cầu tuyến thay thế',
      noiDung: `Tài xế gửi yêu cầu lệch tuyến: ${lyDo}. Mở mục Giám sát để duyệt.`,
      duLieu: { manHinh: 'giamSat', yeuCauId: yeuCau.id, chuyenDiId: chuyenId },
      khoaChongTrung: `yeu-cau:${yeuCau.id}:thong-bao`,
    });
  } catch (_) {
    // Gửi yêu cầu vẫn thành công nếu thông báo đẩy lỗi.
  }
  await query(`
    INSERT INTO nhat_ky_kiem_toan
      (actor_id, actor_vai_tro, hanh_dong, entity_type, entity_id, du_lieu_sau, ly_do)
    VALUES ($1, 'TAI_XE', 'GUI_YEU_CAU_THAY_THE', 'yeu_cau_tuyen_thay_the', $2, $3::jsonb, $4)
  `, [nguoiDungId, yeuCau.id, JSON.stringify(yeuCau), lyDo]);
  return { yeuCau, deXuat, hienTai, suVu };
}

module.exports = {
  CAU_HINH_MAC_DINH,
  taoLoi,
  docJson,
  layCauHinhGiamSat,
  layChuyenVaDiemDung,
  layPhienBanTheoId,
  layPhienBanHieuLuc,
  taoPhienBanTuGoong,
  damBaoPhienBanHieuLuc,
  timDiemDungKeTiep,
  tinhTienDoVaDiemDung,
  laySuVuHoatDong,
  layYeuCauChoDuyet,
  layDanDuong,
  taoYeuCauThayThe,
};
