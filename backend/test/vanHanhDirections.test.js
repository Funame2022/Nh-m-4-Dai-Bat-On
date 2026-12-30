const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';
process.env.GOONG_API_KEY = 'khoa-thu-nghiem-goong';

const hienTai = { truyVan: async () => ({ rows: [] }) };
const cacTruyVan = [];
const cacUrlGoong = [];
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
          rows: [{
            vai_tro: params[1],
            dang_hoat_dong: true,
            auth_version: 0,
          }],
        });
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return Promise.resolve({ rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] });
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return Promise.resolve({ rows: [] });
      }
      return hienTai.truyVan(sql, params);
    },
    trongGiaoDich: async (callback) => callback({ query: hienTai.truyVan }),
    pool: { end: async () => {} },
  },
};

const vanHanhRouter = require('../src/routes/vanHanh');
let server;
let baseUrl;

before(async () => {
  const app = express();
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
  cacUrlGoong.length = 0;
  global.fetch = async (url) => {
    cacUrlGoong.push(new URL(url));
    const index = cacUrlGoong.length;
    return new Response(JSON.stringify({
      routes: [{
        overview_polyline: { points: `polyline-${index}` },
        legs: [{
          distance: { value: 500 },
          duration: { value: 120 },
        }],
      }],
    }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
  };
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (/SELECT 1 FROM chuyen_di cd/.test(sql)) {
      return { rows: [{ id: 7 }] };
    }
    if (/SELECT \* FROM chuyen_di WHERE id = \$1/.test(sql)) {
      return { rows: [{ id: 7, tuyen_id: 4, cau_hinh_chot: null }] };
    }
    if (/SELECT 'TAI_XE' AS vai_tro/.test(sql)) {
      return { rows: [{ vai_tro: 'TAI_XE', nguoi_dung_id: 10 }] };
    }
    if (/SELECT tuyen_id, chieu, cau_hinh_chot FROM chuyen_di/.test(sql)) {
      return { rows: [{ tuyen_id: 4, chieu: 'DON_SANG', cau_hinh_chot: null }] };
    }
    if (/FROM diem_dung/.test(sql)) {
      return {
        rows: [
          { id: 11, thu_tu: 1, ten: 'Điểm 1', vi_do: 10.78, kinh_do: 106.71, gio_du_kien: null, gio_du_kien_don_sang: null, gio_du_kien_tra_chieu: null },
          { id: 12, thu_tu: 2, ten: 'Điểm 2', vi_do: 10.79, kinh_do: 106.72, gio_du_kien: null, gio_du_kien_don_sang: null, gio_du_kien_tra_chieu: null },
        ],
      };
    }
    return { rows: [] };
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

async function goi(path, vaiTro = 'TAI_XE') {
  const response = await fetchGoc(`${baseUrl}${path}`, {
    headers: { Authorization: `Bearer ${token(vaiTro)}` },
  });
  return { status: response.status, body: await response.json() };
}

test('GET duong-di ve cac chang Goong theo thu tu diem dung va yeu cau dung quyen', async () => {
  const response = await goi(
    '/api/van-hanh/chuyen/7/duong-di?viDo=10.77&kinhDo=106.7',
  );

  assert.equal(response.status, 200);
  assert.deepEqual(response.body, {
    segments: ['polyline-1', 'polyline-2'],
    legs: [
      { distanceMeters: 500, durationSeconds: 120 },
      { distanceMeters: 500, durationSeconds: 120 },
    ],
    distanceMeters: 1000,
    durationSeconds: 240,
    diemDung: [
      { id: 11, thu_tu: 1, ten: 'Điểm 1', vi_do: 10.78, kinh_do: 106.71, gio_du_kien: null, gio_du_kien_don_sang: null, gio_du_kien_tra_chieu: null },
      { id: 12, thu_tu: 2, ten: 'Điểm 2', vi_do: 10.79, kinh_do: 106.72, gio_du_kien: null, gio_du_kien_don_sang: null, gio_du_kien_tra_chieu: null },
    ],
  });
  assert.equal(cacUrlGoong.length, 2);
  assert.equal(cacUrlGoong[0].searchParams.get('origin'), '10.77,106.7');
  assert.equal(cacUrlGoong[0].searchParams.get('destination'), '10.78,106.71');
  assert.equal(cacUrlGoong[1].searchParams.get('origin'), '10.78,106.71');
  assert.equal(cacUrlGoong[1].searchParams.get('destination'), '10.79,106.72');
  assert.ok(cacTruyVan.some(({ sql }) => /ORDER BY thu_tu ASC/.test(sql)));
});

test('GET duong-di tu choi thieu toa do hien tai truoc khi truy van', async () => {
  const response = await goi('/api/van-hanh/chuyen/7/duong-di');

  assert.equal(response.status, 400);
  assert.equal(cacTruyVan.length, 0);
  assert.equal(cacUrlGoong.length, 0);
});
