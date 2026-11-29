const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = {
  truyVan: async () => ({ rows: [] }),
  trongGiaoDich: async (callback) => callback({ query: async () => ({ rows: [] }) }),
};

const fakeDb = {
  truyVan: (sql, params) => hienTai.truyVan(sql, params),
  trongGiaoDich: (callback) => hienTai.trongGiaoDich(callback),
  pool: { end: async () => {} },
};

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: fakeDb,
};

const vanHanhRouter = require('../src/routes/vanHanh');
const TOKEN = jwt.sign({ id: 1, vaiTro: 'QUAN_LY' }, process.env.JWT_SECRET, { expiresIn: '1h' });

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
  hienTai.truyVan = async () => ({ rows: [] });
  hienTai.trongGiaoDich = async (callback) => callback({ query: async () => ({ rows: [] }) });
});

async function goiKetThuc(duongDan) {
  const phanHoi = await fetch(baseUrl + duongDan, {
    method: 'POST',
    headers: { Authorization: `Bearer ${TOKEN}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ boQua: false }),
  });
  const body = await phanHoi.json().catch(() => null);
  return { status: phanHoi.status, body };
}

test('từ chối kết thúc khi còn học sinh chưa hoàn tất nếu không bỏ qua', async () => {
  hienTai.truyVan = async () => ({
    rows: [{ ho_ten: 'Nguyễn Hoàng Nam', da_len: true, da_xuong: false }],
  });

  const kq = await goiKetThuc('/api/van-hanh/chuyen/7/ket-thuc');

  assert.equal(kq.status, 409);
  assert.match(kq.body.canhBao, /chưa hoàn tất/);
});

test('cho phép kết thúc khi có cờ boQua=true', async () => {
  let daCapNhat = false;
  hienTai.truyVan = async () => ({
    rows: [{ ho_ten: 'Nguyễn Hoàng Nam', da_len: true, da_xuong: false }],
  });
  hienTai.trongGiaoDich = async () => {
    daCapNhat = true;
    return { id: 7, trang_thai: 'HOAN_THANH' };
  };

  const kq = await goiKetThuc('/api/van-hanh/chuyen/7/ket-thuc?boQua=true');

  assert.equal(kq.status, 200);
  assert.equal(kq.body.trang_thai, 'HOAN_THANH');
  assert.equal(daCapNhat, true);
});
