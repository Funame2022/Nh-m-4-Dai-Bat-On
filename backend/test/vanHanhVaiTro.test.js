const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-vai-tro-thu-nghiem';

let soLanGhi = 0;
const hienTai = {
  truyVan: async () => ({ rows: [{ id: 7 }] }),
  trongGiaoDich: async () => {
    soLanGhi += 1;
    return { id: 7, trang_thai: 'DANG_CHAY' };
  },
};

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: (...args) => hienTai.truyVan(...args),
    trongGiaoDich: (...args) => hienTai.trongGiaoDich(...args),
    pool: { end: async () => {} },
  },
};
const duongDanGps = require.resolve('../src/giamSatSocket');
require.cache[duongDanGps] = {
  id: duongDanGps,
  filename: duongDanGps,
  loaded: true,
  exports: { phatCapNhatGps: async () => {} },
};
const duongDanThongBao = require.resolve('../src/thongBao');
require.cache[duongDanThongBao] = {
  id: duongDanThongBao,
  filename: duongDanThongBao,
  loaded: true,
  exports: { taoThongBaoChoChuyen: async () => {} },
};

const router = require('../src/routes/vanHanh');
let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/van-hanh', router);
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
  soLanGhi = 0;
});

async function goi(path, vaiTro, { method = 'POST', body = {} } = {}) {
  const token = jwt.sign({ id: 1, vaiTro }, process.env.JWT_SECRET);
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  return { status: response.status, body: await response.json().catch(() => null) };
}

test('chặn bảo mẫu bắt đầu/kết thúc chuyến và gửi GPS', async () => {
  const batDau = await goi('/api/van-hanh/chuyen/7/bat-dau', 'BAO_MAU');
  const ketThuc = await goi('/api/van-hanh/chuyen/7/ket-thuc', 'BAO_MAU');
  const gps = await goi('/api/van-hanh/chuyen/7/vi-tri', 'BAO_MAU', {
    body: { viDo: 10.77, kinhDo: 106.69 },
  });

  assert.deepEqual([batDau.status, ketThuc.status, gps.status], [403, 403, 403]);
  assert.equal(soLanGhi, 0);
});

test('chặn tài xế ghi điểm danh học sinh', async () => {
  const ketQua = await goi('/api/van-hanh/chuyen/7/diem-danh', 'TAI_XE', {
    body: { hocSinhId: 9, suKien: 'LEN_XE' },
  });

  assert.equal(ketQua.status, 403);
  assert.equal(soLanGhi, 0);
});
