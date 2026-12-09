const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = { truyVan: async () => ({ rows: [] }) };
const cacTruyVan = [];
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: (...args) => hienTai.truyVan(...args),
    trongGiaoDich: async (fn) => fn({ query: hienTai.truyVan }),
    pool: { end: async () => {} },
  },
};

const vanHanhRouter = require('../src/routes/vanHanh');
const token = (id, vaiTro) => jwt.sign({ id, vaiTro }, process.env.JWT_SECRET);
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
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  cacTruyVan.length = 0;
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    return { rows: [] };
  };
});

async function goi(duongDan, id, vaiTro) {
  const response = await fetch(`${baseUrl}${duongDan}`, {
    headers: { Authorization: `Bearer ${token(id, vaiTro)}` },
  });
  return { status: response.status, body: await response.json() };
}

test('tạo các ca còn thiếu cho tuyến được giao khi tài xế hoặc bảo mẫu tải ca hôm nay', async () => {
  for (const [id, vaiTro] of [[10, 'TAI_XE'], [20, 'BAO_MAU']]) {
    cacTruyVan.length = 0;
    const response = await goi('/api/van-hanh/chuyen-hom-nay', id, vaiTro);

    assert.equal(response.status, 200);
    assert.deepEqual(response.body, []);
    assert.equal(cacTruyVan.length, 2);
    assert.match(cacTruyVan[0].sql, /INSERT INTO chuyen_di/);
    assert.match(cacTruyVan[0].sql, /CROSS JOIN \(VALUES \('DON_SANG'\), \('TRA_CHIEU'\)\)/);
    assert.match(cacTruyVan[0].sql, /ON CONFLICT \(tuyen_id, ngay, chieu\) DO NOTHING/);
    assert.match(cacTruyVan[0].sql, /tx\.nguoi_dung_id = \$1 OR bm\.nguoi_dung_id = \$1/);
    assert.deepEqual(cacTruyVan[0].params, [id, vaiTro, null]);
    assert.match(cacTruyVan[1].sql, /SELECT cd\.\*/);
  }
});

test('không tạo chuyến cho ngày quá khứ và từ chối ngày sai định dạng', async () => {
  const quaKhu = await goi(
    '/api/van-hanh/chuyen-hom-nay?ngay=2000-01-01',
    10,
    'TAI_XE',
  );

  assert.equal(quaKhu.status, 200);
  assert.equal(cacTruyVan.length, 2);
  assert.match(cacTruyVan[0].sql, /COALESCE\(\$3::date, CURRENT_DATE\) >= CURRENT_DATE/);
  assert.match(cacTruyVan[1].sql, /SELECT cd\.\*/);

  cacTruyVan.length = 0;
  const sai = await goi(
    '/api/van-hanh/chuyen-hom-nay?ngay=2026-02-30',
    10,
    'TAI_XE',
  );

  assert.equal(sai.status, 400);
  assert.equal(cacTruyVan.length, 0);
});
