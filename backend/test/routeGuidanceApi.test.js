const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = '[REDACTED_API_KEY]';
process.env.GOONG_API_KEY = '[REDACTED_API_KEY]';

function encodePolyline(points) {
  const encodeValue = (value) => {
    let v = value < 0 ? ~(value << 1) : value << 1;
    let out = '';
    while (v >= 0x20) {
      out += String.fromCharCode((0x20 | (v & 0x1f)) + 63);
      v >>= 5;
    }
    out += String.fromCharCode(v + 63);
    return out;
  };
  let lastLat = 0;
  let lastLng = 0;
  let result = '';
  for (const point of points) {
    const lat = Math.round(point.viDo * 1e5);
    const lng = Math.round(point.kinhDo * 1e5);
    result += encodeValue(lat - lastLat);
    result += encodeValue(lng - lastLng);
    lastLat = lat;
    lastLng = lng;
  }
  return result;
}

const encodedRoute = encodePolyline([
  { viDo: 10.0, kinhDo: 106.0 },
  { viDo: 10.01, kinhDo: 106.0 },
]);

const activeVersion = {
  id: 11,
  chuyen_di_id: 7,
  phien_ban: 1,
  loai: 'GOC',
  nguon: 'GOONG',
  segments: [encodedRoute],
  legs: [{ distanceMeters: 1111, durationSeconds: 120 }],
  steps: [
    {
      thu_tu: 1,
      legIndex: 0,
      huongDan: 'Đi thẳng đến điểm 1',
      khoangCachM: 555,
      thoiGianS: 60,
      batDauM: 0,
      ketThucM: 555,
    },
    {
      thu_tu: 2,
      legIndex: 1,
      huongDan: 'Đi thẳng đến điểm 2',
      khoangCachM: 556,
      thoiGianS: 60,
      batDauM: 555,
      ketThucM: 1111,
    },
  ],
  diem_dung: [
    { id: 101, thu_tu: 1, ten: 'Điểm 1', vi_do: 10.005, kinh_do: 106.0, progressMeters: 555 },
    { id: 102, thu_tu: 2, ten: 'Điểm 2', vi_do: 10.01, kinh_do: 106.0, progressMeters: 1111 },
  ],
  tong_khoang_cach_m: 1111,
  tong_thoi_gian_s: 120,
  trang_thai: 'HIEU_LUC',
  hieu_luc_den: null,
};

const cacTruyVan = [];
let soLanGoiGoong = 0;
const fetchGoc = global.fetch;

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: (sql, params) => {
      if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
        return Promise.resolve({
          rows: [{ vai_tro: params[1], dang_hoat_dong: true, auth_version: 0 }],
        });
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return Promise.resolve({ rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] });
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return Promise.resolve({ rows: [] });
      }
      cacTruyVan.push({ sql, params });
      if (/SELECT 1 FROM chuyen_di cd/.test(sql)) return Promise.resolve({ rows: [{ id: 7 }] });
      if (/SELECT \* FROM chuyen_di WHERE id = \$1/.test(sql)) {
        return Promise.resolve({ rows: [{ id: 7, tuyen_id: 2, cau_hinh_chot: null }] });
      }
      if (/SELECT 'TAI_XE' AS vai_tro/.test(sql)) {
        return Promise.resolve({ rows: [{ vai_tro: 'TAI_XE', nguoi_dung_id: 10 }] });
      }
      if (/FROM phien_ban_tuyen/.test(sql) && /trang_thai = 'HIEU_LUC'/.test(sql)) {
        return Promise.resolve({ rows: [{ ...activeVersion }] });
      }
      if (/FROM su_vu_lech_tuyen/.test(sql)) return Promise.resolve({ rows: [] });
      if (/FROM yeu_cau_tuyen_thay_the/.test(sql)) return Promise.resolve({ rows: [] });
      return Promise.resolve({ rows: [] });
    },
    trongGiaoDich: async (callback) => callback({ query: () => Promise.resolve({ rows: [] }) }),
    pool: { end: async () => {} },
  },
};

const vanHanhRouter = require('../src/routes/vanHanh');
let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/van-hanh', vanHanhRouter);
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  global.fetch = fetchGoc;
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  cacTruyVan.length = 0;
  soLanGoiGoong = 0;
  global.fetch = async () => {
    soLanGoiGoong += 1;
    throw new Error('Không được gọi Goong khi đã có phiên bản tuyến hiệu lực');
  };
});

function token(vaiTro = 'TAI_XE') {
  return jwt.sign(
    {
      id: 10,
      vaiTro,
      authVersion: 0,
      sid: '11111111-1111-4111-8111-111111111111',
    },
    process.env.JWT_SECRET,
    { expiresIn: '1h' },
  );
}

async function goi(path) {
  const response = await fetchGoc(`${baseUrl}${path}`, {
    headers: { Authorization: `Bearer ${token()}` },
  });
  return { status: response.status, body: await response.json() };
}

test('GET dan-duong trả tuyến hiện hành, tiến độ, stop kế tiếp và hướng dẫn', async () => {
  const response = await goi(
    '/api/van-hanh/chuyen/7/dan-duong?viDo=10.006&kinhDo=106.00005',
  );

  assert.equal(response.status, 200);
  assert.equal(response.body.routeVersion.id, 11);
  assert.equal(response.body.routeVersion.phienBan, 1);
  assert.deepEqual(response.body.segments, [encodedRoute]);
  assert.equal(response.body.diemDung.length, 2);
  assert.equal(response.body.diemDung[0].trang_thai, 'DA_HOAN_THANH');
  assert.equal(response.body.diemDung[1].trang_thai, 'SAP_DEN');
  assert.equal(response.body.tienDo.nextStopIndex, 1);
  assert.equal(response.body.tienDo.nextStopId, 102);
  assert.ok(response.body.tienDo.distanceToNextStopMeters > 430);
  assert.ok(response.body.tienDo.distanceToNextStopMeters < 460);
  assert.equal(response.body.huongDanKeTiep.huongDan, 'Đi thẳng đến điểm 2');
  assert.equal(response.body.steps, undefined);
  assert.equal(Object.hasOwn(response.body.huongDanKeTiep, 'chiDan'), false);
  assert.equal(soLanGoiGoong, 0);
});

test('GET dan-duong từ chối tọa độ không hợp lệ trước khi truy vấn', async () => {
  const response = await goi('/api/van-hanh/chuyen/7/dan-duong?viDo=100&kinhDo=106');
  assert.equal(response.status, 400);
  assert.equal(cacTruyVan.length, 0);
});
