const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

let chuyen;
let cacTruyVan;
const hienTai = {
  truyVan: async () => ({ rows: [] }),
};
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: (...args) => hienTai.truyVan(...args),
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
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  chuyen = { id: 7, ngay: '2026-06-01', trang_thai: 'CHUA_CHAY' };
  cacTruyVan = [];
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (sql.includes('UPDATE chuyen_di')) {
      if (Number(params[1]) !== chuyen.id || chuyen.trang_thai !== 'CHUA_CHAY') {
        return { rows: [] };
      }
      chuyen = { ...chuyen, ngay: params[0] };
      return { rows: [{ ...chuyen }] };
    }
    if (sql.includes('SELECT trang_thai FROM chuyen_di')) {
      return chuyen.id === Number(params[0])
        ? { rows: [{ trang_thai: chuyen.trang_thai }] }
        : { rows: [] };
    }
    return { rows: [] };
  };
});

function taoToken(vaiTro = 'QUAN_LY') {
  return jwt.sign({ id: 1, vaiTro }, process.env.JWT_SECRET, { expiresIn: '1h' });
}

async function goi(duongDan, { method = 'GET', vaiTro, body } = {}) {
  const headers = { Authorization: `Bearer ${taoToken(vaiTro)}` };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const response = await fetch(`${baseUrl}${duongDan}`, {
    method,
    headers,
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return {
    status: response.status,
    body: await response.json(),
  };
}

test('lọc chuyến theo ngày ISO và giữ mặc định hôm nay khi không truyền ngày', async () => {
  const daChon = await goi('/api/van-hanh/chuyen-hom-nay?ngay=2026-06-12');
  assert.equal(daChon.status, 200);
  assert.match(cacTruyVan[0].sql, /cd\.ngay = COALESCE\(\$3::date, CURRENT_DATE\)/);
  assert.deepEqual(cacTruyVan[0].params, [1, 'QUAN_LY', '2026-06-12']);

  cacTruyVan = [];
  const macDinh = await goi('/api/van-hanh/chuyen-hom-nay');
  assert.equal(macDinh.status, 200);
  assert.deepEqual(cacTruyVan[0].params, [1, 'QUAN_LY', null]);
});

test('từ chối ngày sai định dạng hoặc không tồn tại trước khi truy vấn', async () => {
  const response = await goi('/api/van-hanh/chuyen-hom-nay?ngay=2026-02-30');

  assert.equal(response.status, 400);
  assert.equal(cacTruyVan.length, 0);
});

test('quản lý đổi ngày chuyến chưa chạy', async () => {
  const response = await goi('/api/van-hanh/chuyen/7/ngay', {
    method: 'PUT',
    body: { ngay: '2026-06-12' },
  });

  assert.equal(response.status, 200);
  assert.equal(response.body.ngay, '2026-06-12');
  assert.match(cacTruyVan[0].sql, /trang_thai = 'CHUA_CHAY'/);
  assert.deepEqual(cacTruyVan[0].params, ['2026-06-12', '7']);
});

test('từ chối đổi ngày bởi tài khoản không phải quản lý mà không truy vấn dữ liệu', async () => {
  const response = await goi('/api/van-hanh/chuyen/7/ngay', {
    method: 'PUT',
    vaiTro: 'TAI_XE',
    body: { ngay: '2026-06-12' },
  });

  assert.equal(response.status, 403);
  assert.equal(cacTruyVan.length, 0);
  assert.equal(chuyen.ngay, '2026-06-01');
});

test('không đổi ngày chuyến đã chạy hoặc đã hoàn thành', async (t) => {
  for (const trangThai of ['DANG_CHAY', 'HOAN_THANH']) {
    chuyen.trang_thai = trangThai;
    cacTruyVan = [];
    const response = await goi('/api/van-hanh/chuyen/7/ngay', {
      method: 'PUT',
      body: { ngay: '2026-06-12' },
    });

    assert.equal(response.status, 409);
    assert.equal(chuyen.ngay, '2026-06-01');
    assert.equal(cacTruyVan.length, 2);
  }
});

test('trả 404 khi chuyến cần đổi ngày không tồn tại', async () => {
  chuyen.id = 8;
  const response = await goi('/api/van-hanh/chuyen/7/ngay', {
    method: 'PUT',
    body: { ngay: '2026-06-12' },
  });

  assert.equal(response.status, 404);
  assert.equal(cacTruyVan.length, 2);
});
