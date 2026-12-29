const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = { truyVan: async () => ({ rows: [] }), trongGiaoDich: async (cb) => cb({ query: hienTai.truyVan }) };
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: (sql, params) => {
      if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
        return Promise.resolve({ rows: [{ vai_tro: params[1], dang_hoat_dong: true, auth_version: 0 }] });
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return Promise.resolve({ rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] });
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return Promise.resolve({ rows: [] });
      }
      return hienTai.truyVan(sql, params);
    },
    trongGiaoDich: (cb) => hienTai.trongGiaoDich(cb),
    pool: { end: async () => {} },
  },
};

const quanLyRouter = require('../src/routes/quanLy');
const token = jwt.sign({
  id: 1,
  vaiTro: 'QUAN_LY',
  authVersion: 0,
  sid: '11111111-1111-4111-8111-111111111111',
}, process.env.JWT_SECRET, { expiresIn: '1h' });
let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/quan-ly', quanLyRouter);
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
  hienTai.trongGiaoDich = async (cb) => cb({ query: hienTai.truyVan });
});

async function goi(path, method, body) {
  const res = await fetch(baseUrl + path, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  return { status: res.status, body: await res.json().catch(() => null) };
}

test('PUT điểm dừng nhận giờ riêng theo chiều và trả alias đúng chiều', async () => {
  const lenh = [];
  hienTai.trongGiaoDich = async (cb) => cb({
    query: async (sql, params) => {
      lenh.push({ sql, params });
      if (/SELECT id FROM tuyen/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE tuyen_id = \$1 AND thu_tu/.test(sql)) return { rows: [] };
      if (/SELECT id FROM diem_dung/.test(sql)) return { rows: [{ id: 5 }] };
      if (/UPDATE diem_dung/.test(sql)) {
        return {
          rows: [{
            id: 5,
            tuyen_id: 2,
            thu_tu: 3,
            ten: 'A',
            gio_du_kien: '07:30',
            gio_du_kien_don_sang: '07:30',
            gio_du_kien_tra_chieu: '15:40',
            vi_do: 10.7,
            kinh_do: 106.7,
          }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });
  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/5', 'PUT', {
    thuTu: 3,
    ten: 'A',
    viDo: 10.7,
    kinhDo: 106.7,
    gioDuKienDonSang: '07:30',
    gioDuKienTraChieu: '15:40',
    chieu: 'TRA_CHIEU',
  });
  assert.equal(kq.status, 200);
  assert.equal(kq.body.gio_du_kien, '15:40');
  assert.equal(kq.body.gio_du_kien_don_sang, '07:30');
  const capNhat = lenh.find(({ sql }) => /UPDATE diem_dung/.test(sql));
  assert.equal(capNhat.params[5], '07:30');
  assert.equal(capNhat.params[7], '07:30');
  assert.equal(capNhat.params[9], '15:40');
});

test('POST điểm dừng không truyền thứ tự tự lấy MAX + 1 trong transaction', async () => {
  const lenh = [];
  hienTai.trongGiaoDich = async (cb) => cb({
    query: async (sql, params) => {
      lenh.push({ sql, params });
      if (/SELECT id FROM tuyen/.test(sql)) return { rows: [{ id: 2 }] };
      if (/COALESCE\(MAX\(thu_tu\)/.test(sql)) return { rows: [{ thu_tu: 4 }] };
      if (/INSERT INTO diem_dung/.test(sql)) {
        return { rows: [{ id: 9, tuyen_id: 2, thu_tu: params[1], ten: 'B', gio_du_kien_don_sang: '06:45', gio_du_kien_tra_chieu: null }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });
  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', 'POST', {
    ten: 'B',
    viDo: 10.7,
    kinhDo: 106.7,
    gioDuKienDonSang: '06:45',
  });
  assert.equal(kq.status, 201);
  assert.equal(kq.body.thu_tu, 4);
  const chen = lenh.find(({ sql }) => /INSERT INTO diem_dung/.test(sql));
  assert.equal(chen.params[1], 4);
  assert.equal(chen.params[6], '06:45');
  assert.equal(chen.params[7], null);
});

test('PUT từ chối giờ theo chiều sai định dạng trước khi mở giao dịch', async () => {
  let moGd = false;
  hienTai.trongGiaoDich = async () => { moGd = true; throw new Error('khong duoc'); };
  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/5', 'PUT', {
    thuTu: 1,
    ten: 'A',
    viDo: 10.7,
    kinhDo: 106.7,
    gioDuKienTraChieu: '25:00',
  });
  assert.equal(kq.status, 400);
  assert.equal(moGd, false);
});
