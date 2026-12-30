const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = { truyVan: async () => ({ rows: [] }) };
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
    trongGiaoDich: async (callback) => callback({ query: hienTai.truyVan }),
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
  hienTai.truyVan = async () => ({ rows: [] });
});

function token(id, vaiTro) {
  return jwt.sign({
    id,
    vaiTro,
    authVersion: 0,
    sid: '11111111-1111-4111-8111-111111111111',
  }, process.env.JWT_SECRET, { expiresIn: '1h' });
}

async function goi(duongDan, { method = 'GET', id = 10, vaiTro = 'TAI_XE', body } = {}) {
  const tuyChon = {
    method,
    headers: { Authorization: `Bearer ${token(id, vaiTro)}` },
  };
  if (body !== undefined) tuyChon.headers['Content-Type'] = 'application/json';
  if (body !== undefined) tuyChon.body = JSON.stringify(body);
  const response = await fetch(baseUrl + duongDan, tuyChon);
  return { status: response.status, body: await response.json().catch(() => null) };
}

test('tài xế gửi đơn nghỉ phép hợp lệ ở trạng thái chờ duyệt', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (/INSERT INTO don_nghi/.test(sql)) {
      return {
        rows: [{
          id: 1,
          nguoi_dung_id: 10,
          tu_ngay: '2027-01-05',
          den_ngay: '2027-01-06',
          ly_do: 'Việc gia đình',
          trang_thai: 'PENDING',
        }],
      };
    }
    return { rows: [] };
  };

  const kq = await goi('/api/van-hanh/nghi-phep', {
    method: 'POST',
    body: { tuNgay: '2027-01-05', denNgay: '2027-01-06', lyDo: 'Việc gia đình' },
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.trang_thai, 'PENDING');
  assert.equal(cacLenh.length, 3);
  assert.deepEqual(cacLenh[0].params, [10, '2027-01-05', '2027-01-06', 'Việc gia đình']);
  assert.doesNotMatch(cacLenh[0].sql, /trang_thai\s*=/);
  assert.match(cacLenh[1].sql, /SELECT ho_ten FROM nguoi_dung/);
  assert.match(cacLenh[2].sql, /SELECT id FROM nguoi_dung\s+WHERE vai_tro = \$1/);
});

test('từ chối ngày nghỉ sai định dạng hoặc từ ngày sau ngày kết thúc', async () => {
  let soLanTruyVan = 0;
  hienTai.truyVan = async () => {
    soLanTruyVan += 1;
    return { rows: [] };
  };

  for (const body of [
    { tuNgay: '2027-02-30', denNgay: '2027-03-01' },
    { tuNgay: '2027-03-05', denNgay: '2027-03-01' },
  ]) {
    const kq = await goi('/api/van-hanh/nghi-phep', { method: 'POST', body });
    assert.equal(kq.status, 400);
  }
  assert.equal(soLanTruyVan, 0);
});

test('quản lý không được gửi đơn nghỉ phép nhân viên', async () => {
  const kq = await goi('/api/van-hanh/nghi-phep', {
    method: 'POST',
    vaiTro: 'QUAN_LY',
    id: 1,
    body: { tuNgay: '2027-01-05', denNgay: '2027-01-06' },
  });
  assert.equal(kq.status, 403);
});

test('bảo mẫu xem được đơn nghỉ phép của chính mình', async () => {
  let daGoi;
  hienTai.truyVan = async (sql, params) => {
    daGoi = { sql, params };
    return { rows: [{ id: 2, nguoi_dung_id: 20, trang_thai: 'PENDING' }] };
  };

  const kq = await goi('/api/van-hanh/nghi-phep/cua-toi', {
    id: 20,
    vaiTro: 'BAO_MAU',
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.length, 1);
  assert.deepEqual(daGoi.params, [20]);
  assert.match(daGoi.sql, /WHERE nguoi_dung_id = \$1/);
});

test('quản lý không dùng được danh sách đơn nghỉ của nhân viên', async () => {
  const kq = await goi('/api/van-hanh/nghi-phep/cua-toi', {
    vaiTro: 'QUAN_LY',
    id: 1,
  });
  assert.equal(kq.status, 403);
});
