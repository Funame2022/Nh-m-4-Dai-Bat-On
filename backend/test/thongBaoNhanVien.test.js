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

async function goi(duongDan, { method = 'GET', id = 10, vaiTro = 'TAI_XE' } = {}) {
  const response = await fetch(baseUrl + duongDan, {
    method,
    headers: { Authorization: `Bearer ${token(id, vaiTro)}` },
  });
  return { status: response.status, body: await response.json().catch(() => null) };
}

test('tài xế chỉ nhận danh sách thông báo của chính mình', async () => {
  let daGoi;
  hienTai.truyVan = async (sql, params) => {
    daGoi = { sql, params };
    return { rows: [{ id: 1, nguoi_nhan_id: 10, tieu_de: 'Phân công mới' }] };
  };

  const kq = await goi('/api/van-hanh/thong-bao-nhan-vien', { id: 10 });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.length, 1);
  assert.deepEqual(daGoi.params, [10]);
  assert.match(daGoi.sql, /WHERE nguoi_nhan_id = \$1/);
});

test('bảo mẫu đánh dấu đã đọc thông báo của chính mình', async () => {
  let daGoi;
  hienTai.truyVan = async (sql, params) => {
    daGoi = { sql, params };
    return {
      rows: [{
        id: 5,
        nguoi_nhan_id: 20,
        da_doc_luc: '2026-12-13T00:00:00.000Z',
      }],
    };
  };

  const kq = await goi('/api/van-hanh/thong-bao-nhan-vien/5/doc', {
    method: 'PATCH',
    id: 20,
    vaiTro: 'BAO_MAU',
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.id, 5);
  assert.deepEqual(daGoi.params, ['5', 20]);
  assert.match(daGoi.sql, /WHERE id = \$1 AND nguoi_nhan_id = \$2/);
});

test('người dùng khác không thể đánh dấu thông báo không thuộc mình', async () => {
  hienTai.truyVan = async () => ({ rows: [] });

  const kq = await goi('/api/van-hanh/thong-bao-nhan-vien/5/doc', {
    method: 'PATCH',
    id: 99,
    vaiTro: 'TAI_XE',
  });

  assert.equal(kq.status, 404);
});

test('quản lý không dùng được API thông báo nhân viên', async () => {
  const danhSach = await goi('/api/van-hanh/thong-bao-nhan-vien', {
    vaiTro: 'QUAN_LY',
    id: 1,
  });
  assert.equal(danhSach.status, 403);

  const doc = await goi('/api/van-hanh/thong-bao-nhan-vien/5/doc', {
    method: 'PATCH',
    vaiTro: 'QUAN_LY',
    id: 1,
  });
  assert.equal(doc.status, 403);
});

test('id thông báo không hợp lệ bị từ chối trước khi truy vấn', async () => {
  let soLanTruyVan = 0;
  hienTai.truyVan = async () => {
    soLanTruyVan += 1;
    return { rows: [] };
  };

  const kq = await goi('/api/van-hanh/thong-bao-nhan-vien/0/doc', {
    method: 'PATCH',
    id: 10,
  });

  assert.equal(kq.status, 400);
  assert.equal(soLanTruyVan, 0);
});
