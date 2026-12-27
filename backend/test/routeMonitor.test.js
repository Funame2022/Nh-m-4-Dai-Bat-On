const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');

const state = {
  activeVersion: null,
  config: null,
  incidents: [],
  alerts: [],
  nextIncidentId: 1,
};

const banGocVersion = {
  id: 11,
  chuyen_di_id: 7,
  phien_ban: 1,
  loai: 'GOC',
  nguon: 'GOONG',
  segments: [[
    { viDo: 10.0, kinhDo: 106.0 },
    { viDo: 10.01, kinhDo: 106.0 },
  ]],
  legs: [],
  steps: [],
  diem_dung: [
    { id: 101, thu_tu: 1, ten: 'Điểm 1', vi_do: 10.005, kinh_do: 106.0, progressMeters: 555 },
    { id: 102, thu_tu: 2, ten: 'Điểm 2', vi_do: 10.01, kinh_do: 106.0, progressMeters: 1111 },
  ],
  tong_khoang_cach_m: 1111,
  tong_thoi_gian_s: 120,
  trang_thai: 'HIEU_LUC',
  hieu_luc_den: null,
};

function docJsonParam(value) {
  if (value === null || value === undefined) return {};
  if (typeof value === 'string') {
    try {
      return JSON.parse(value);
    } catch (_) {
      return {};
    }
  }
  return value;
}

function capNhatIncident(id, sql, params) {
  const row = state.incidents.find((item) => Number(item.id) === Number(id));
  if (!row) return null;
  const keys = [...sql.matchAll(/(\w+)\s*=\s*\$(\d+)/g)].map((match) => ({
    key: match[1],
    index: Number(match[2]) - 1,
  }));
  for (const { key, index } of keys) {
    row[key] = key === 'du_lieu' ? docJsonParam(params[index]) : params[index];
  }
  return { ...row };
}

async function query(sql, params = []) {
  if (/FROM phien_ban_tuyen/.test(sql) && /trang_thai = 'HIEU_LUC'/.test(sql)) {
    const row = state.activeVersion;
    return { rows: row ? [{ ...row }] : [] };
  }
  if (/FROM cau_hinh_giam_sat/.test(sql)) {
    return { rows: state.config ? [{ ...state.config }] : [] };
  }
  if (/UPDATE vi_tri_xe/.test(sql)) return { rows: [] };
  if (/UPDATE su_vu_lech_tuyen\s+SET trang_thai = 'DA_DONG'[\s\S]*MAT_TIN_HIEU/.test(sql)) {
    return { rows: [] };
  }
  if (/SELECT vi_do, kinh_do, thoi_diem_do, thoi_diem/.test(sql)) return { rows: [] };
  if (/SELECT \* FROM su_vu_lech_tuyen/.test(sql) && /loai = \$2/.test(sql)) {
    const [chuyenId, loai, trangThais] = params;
    const rows = state.incidents.filter((item) => (
      Number(item.chuyen_di_id) === Number(chuyenId) &&
      item.loai === loai &&
      trangThais.includes(item.trang_thai)
    )).sort((a, b) => b.id - a.id);
    return { rows: rows.length ? [{ ...rows[0] }] : [] };
  }
  if (/INSERT INTO su_vu_lech_tuyen/.test(sql)) {
    const [
      chuyenId, phienBanId, loai, mucDo, trangThai, viDo, kinhDo,
      crossTrack, progress, accuracy, now, suVuTruocId, duLieu,
    ] = params;
    const row = {
      id: state.nextIncidentId++,
      chuyen_di_id: chuyenId,
      phien_ban_tuyen_id: phienBanId,
      loai,
      muc_do: mucDo,
      trang_thai: trangThai,
      vi_do: viDo,
      kinh_do: kinhDo,
      cross_track_m: crossTrack,
      progress_m: progress,
      do_chinh_xac: accuracy,
      bat_dau_luc: now,
      cap_nhat_luc: now,
      su_vu_truoc_id: suVuTruocId,
      du_lieu: docJsonParam(duLieu),
    };
    state.incidents.push(row);
    return { rows: [{ ...row }] };
  }
  if (/UPDATE su_vu_lech_tuyen SET/.test(sql)) {
    const id = params[params.length - 1];
    const row = capNhatIncident(id, sql, params);
    return { rows: row ? [row] : [] };
  }
  if (/INSERT INTO canh_bao_van_hanh/.test(sql)) {
    const existing = state.alerts.find((item) => item.khoa_chong_trung === params[5]);
    if (existing) return { rows: [] };
    const row = {
      id: state.alerts.length + 1,
      su_vu_id: params[0],
      yeu_cau_id: params[1],
      muc_do: params[2],
      kenh: params[3],
      lan_thu: params[4],
      khoa_chong_trung: params[5],
    };
    state.alerts.push(row);
    return { rows: [row] };
  }
  return { rows: [] };
}

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: query,
    trongGiaoDich: async (callback) => callback({ query }),
    pool: { end: async () => {} },
  },
};

const { xuLyGps } = require('../src/routeMonitor');
const { laySuVuTheoLoaiDangHoatDong } = require('../src/routeMonitor');

beforeEach(() => {
  state.activeVersion = { ...banGocVersion };
  state.config = {
    tuyen_id: 4,
    corridor_mem_m: 30,
    thoi_gian_mem_s: 0,
    corridor_khan_cap_m: 60,
    thoi_gian_khan_cap_s: 0,
    nguong_phuc_hoi_m: 10,
    thoi_gian_phuc_hoi_s: 0,
    do_chinh_xac_toi_da_m: 50,
    toc_do_toi_da_km_h: 140,
  };
  state.incidents = [];
  state.alerts = [];
  state.nextIncidentId = 1;
});

test('GPS lệch khỏi hành lang khẩn cấp tạo sự vụ và cảnh báo một lần', async () => {
  const now = new Date('2026-12-27T01:00:00.000Z');
  const first = await xuLyGps({
    chuyenId: 7,
    tuyenId: 4,
    viDo: 10.005,
    kinhDo: 106.0012,
    doChinhXac: 5,
    now,
  });
  assert.equal(first.suVu.loai, 'LECH_TUYEN');
  assert.equal(first.suVu.trang_thai, 'CANH_BAO_KHAN_CAP');
  assert.equal(first.suVu.muc_do, 'KHAN_CAP');
  assert.equal(first.suKien.length, 1);
  assert.equal(first.suKien[0].type, 'su_vu_cap_nhat');
  assert.equal(state.alerts.length, 1);

  const second = await xuLyGps({
    chuyenId: 7,
    tuyenId: 4,
    viDo: 10.005,
    kinhDo: 106.0012,
    doChinhXac: 5,
    now: new Date(now.getTime() + 5000),
  });
  assert.equal(second.suKien.length, 0);
  assert.equal(state.incidents.length, 1);
  assert.equal(state.alerts.length, 1);
});

test('GPS trở lại trong ngưỡng phục hồi đóng sự vụ lệch tuyến', async () => {
  const now = new Date('2026-12-27T01:00:00.000Z');
  await xuLyGps({
    chuyenId: 7,
    tuyenId: 4,
    viDo: 10.005,
    kinhDo: 106.0012,
    doChinhXac: 5,
    now,
  });
  const back = await xuLyGps({
    chuyenId: 7,
    tuyenId: 4,
    viDo: 10.005,
    kinhDo: 106.00001,
    doChinhXac: 5,
    now: new Date(now.getTime() + 6000),
  });
  assert.equal(back.suVu, null);
  assert.equal(back.suKien.some((item) => item.type === 'su_vu_da_ket_thuc'), true);
  const active = await laySuVuTheoLoaiDangHoatDong(7, 'LECH_TUYEN', { query });
  assert.equal(active, null);
});

test('GPS có độ chính xác kém không kết luận lệch tuyến và có cờ chất lượng', async () => {
  const result = await xuLyGps({
    chuyenId: 7,
    tuyenId: 4,
    viDo: 10.005,
    kinhDo: 106.0012,
    doChinhXac: 200,
    now: new Date('2026-12-27T01:00:00.000Z'),
  });
  assert.equal(result.boQua, false);
  assert.equal(result.chatLuong, 'GPS_KHONG_DU_TIN_CAY');
  assert.equal(result.suVu, undefined);
  assert.equal(state.incidents.length, 0);
});

test('cờ mock location tạo sự vụ GPS_NGHI_NGO mức khẩn cấp', async () => {
  const result = await xuLyGps({
    chuyenId: 7,
    tuyenId: 4,
    viDo: 10.005,
    kinhDo: 106.0012,
    doChinhXac: 5,
    isMocked: true,
    now: new Date('2026-12-27T01:00:00.000Z'),
  });
  assert.equal(result.suVu.loai, 'GPS_NGHI_NGO');
  assert.equal(result.suVu.muc_do, 'KHAN_CAP');
  assert.equal(result.suVu.trang_thai, 'CANH_BAO_KHAN_CAP');
});
