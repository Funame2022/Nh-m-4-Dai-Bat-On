const { test, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const {
  taoYeuCauThayThe,
  tinhTienDoVaDiemDung,
} = require('../src/routeGuidance');

const activeVersion = {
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

const state = { versions: [], requests: [], alerts: [], audits: [] };
const fetchGoc = global.fetch;
const khoaGoc = process.env.GOONG_API_KEY;

beforeEach(() => {
  state.versions = [{ ...activeVersion }];
  state.requests = [];
  state.alerts = [];
  state.audits = [];
  process.env.GOONG_API_KEY = '[REDACTED_API_KEY]';
  global.fetch = async () => new Response(JSON.stringify({
    routes: [{
      overview_polyline: { points: 'route-moi' },
      legs: [{
        distance: { value: 700 },
        duration: { value: 90 },
        steps: [{
          html_instructions: 'Đi thẳng <b>đến điểm 2</b>',
          distance: { value: 700 },
          duration: { value: 90 },
          start_location: { lat: 10.006, lng: 106.0 },
          end_location: { lat: 10.01, lng: 106.0 },
        }],
      }],
    }],
  }), { status: 200, headers: { 'Content-Type': 'application/json' } });
});

afterEach(() => {
  global.fetch = fetchGoc;
  if (khoaGoc === undefined) delete process.env.GOONG_API_KEY;
  else process.env.GOONG_API_KEY = khoaGoc;
});

async function query(sql, params = []) {
  if (/FROM phien_ban_tuyen[\s\S]*trang_thai = 'HIEU_LUC'/.test(sql)) {
    const row = state.versions.find((item) => item.trang_thai === 'HIEU_LUC');
    return { rows: row ? [{ ...row }] : [] };
  }
  if (/SELECT COALESCE\(MAX\(phien_ban\)/.test(sql)) {
    const max = Math.max(0, ...state.versions.map((item) => item.phien_ban));
    return { rows: [{ phien_ban: max + 1 }] };
  }
  if (/INSERT INTO phien_ban_tuyen/.test(sql)) {
    const row = {
      id: 12,
      chuyen_di_id: params[0],
      phien_ban: params[1],
      loai: params[2],
      nguon: 'GOONG',
      segments: JSON.parse(params[3]),
      legs: JSON.parse(params[4]),
      steps: JSON.parse(params[5]),
      diem_dung: JSON.parse(params[6]),
      tong_khoang_cach_m: params[7],
      tong_thoi_gian_s: params[8],
      trang_thai: params[9],
      pham_vi_duyet: params[10],
      diem_dung_ket_thuc_id: params[11],
      hieu_luc_den: params[12],
      tao_boi: params[13],
    };
    state.versions.push(row);
    return { rows: [{ ...row }] };
  }
  if (/SELECT \* FROM yeu_cau_tuyen_thay_the[\s\S]*trang_thai = 'CHO_DUYET'/.test(sql)) {
    return { rows: state.requests.filter((item) => item.trang_thai === 'CHO_DUYET') };
  }
  if (/FROM su_vu_lech_tuyen/.test(sql)) return { rows: [] };
  if (/INSERT INTO yeu_cau_tuyen_thay_the/.test(sql)) {
    const row = {
      id: 21,
      chuyen_di_id: params[0],
      su_vu_id: params[1],
      phien_ban_hien_tai_id: params[2],
      phien_ban_de_xuat_id: params[3],
      nguoi_gui_id: params[4],
      ly_do: params[5],
      ghi_chu: params[6],
      vi_do: params[7],
      kinh_do: params[8],
      do_chinh_xac: params[9],
      pham_vi_duyet: params[10],
      hieu_luc_den: params[11],
      trang_thai: 'CHO_DUYET',
    };
    state.requests.push(row);
    return { rows: [{ ...row }] };
  }
  if (/INSERT INTO canh_bao_van_hanh/.test(sql)) {
    state.alerts.push(params);
    return { rows: [] };
  }
  if (/INSERT INTO nhat_ky_kiem_toan/.test(sql)) {
    state.audits.push(params);
    return { rows: [] };
  }
  return { rows: [] };
}

const db = { query };

test('Tạo yêu cầu thay thế chỉ giữ các điểm dừng còn lại và lưu route đề xuất bất biến', async () => {
  const result = await taoYeuCauThayThe({
    chuyenId: 7,
    nguoiDungId: 10,
    lyDo: 'Kẹt xe',
    origin: { viDo: 10.006, kinhDo: 106.0 },
    doChinhXac: 5,
    db,
  });

  assert.equal(result.yeuCau.trang_thai, 'CHO_DUYET');
  assert.equal(result.yeuCau.phien_ban_hien_tai_id, 11);
  assert.equal(result.yeuCau.phien_ban_de_xuat_id, 12);
  assert.equal(result.deXuat.phien_ban, 2);
  assert.equal(result.deXuat.loai, 'THAY_THE_DE_XUAT');
  assert.equal(result.deXuat.trang_thai, 'DE_XUAT');
  assert.deepEqual(result.deXuat.diem_dung.map((item) => item.id), [102]);
  assert.equal(result.deXuat.steps[0].huongDan, 'Đi thẳng đến điểm 2');
  assert.equal(state.alerts.length, 1);
  assert.equal(state.audits.length, 1);
});

test('tinhTienDoVaDiemDung dùng tiến độ tuần tự để không đánh dấu nhầm điểm đã qua trên tuyến quay đầu', () => {
  const phienBan = {
    id: 99,
    segments: [
      [
        { viDo: 10.0, kinhDo: 106.0 },
        { viDo: 10.01, kinhDo: 106.0 },
      ],
      [
        { viDo: 10.01, kinhDo: 106.0 },
        { viDo: 10.0, kinhDo: 106.0 },
      ],
    ],
    steps: [],
    diem_dung: [
      { id: 101, thu_tu: 1, ten: 'B', vi_do: 10.01, kinh_do: 106.0, progressMeters: 1111, legIndex: 0 },
      { id: 102, thu_tu: 2, ten: 'A', vi_do: 10.0, kinh_do: 106.0, progressMeters: 2222, legIndex: 1 },
    ],
    tong_khoang_cach_m: 2222,
    tong_thoi_gian_s: 300,
  };
  const origin = { viDo: 10.005, kinhDo: 106.0 };

  const khongTienDo = tinhTienDoVaDiemDung(phienBan, origin);
  assert.equal(khongTienDo.nextStopIndex, 0);

  const coTienDo = tinhTienDoVaDiemDung(phienBan, origin, {
    previousProgressMeters: 1500,
  });
  assert.equal(coTienDo.vuotRangBuocTienDo, false);
  assert.ok(coTienDo.progress > 1400);
  assert.ok(coTienDo.progress < 1800);
  assert.equal(coTienDo.nextStopIndex, 1);
  assert.equal(coTienDo.stopsHienThi[0].trang_thai, 'DA_HOAN_THANH');
  assert.equal(coTienDo.stopsHienThi[1].trang_thai, 'SAP_DEN');
});
