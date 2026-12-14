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
    truyVan: (sql, params) => {
      if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
        return Promise.resolve({ rows: [{ vai_tro: params[1], dang_hoat_dong: true }] });
      }
      return hienTai.truyVan(sql, params);
    },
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
  const ngay = new Date().toISOString().slice(0, 10);

  for (const [id, vaiTro] of [[10, 'TAI_XE'], [20, 'BAO_MAU']]) {
    cacTruyVan.length = 0;
    const response = await goi(
      `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
      id,
      vaiTro,
    );

    assert.equal(response.status, 200);
    assert.deepEqual(response.body, []);
    assert.equal(cacTruyVan.length, 4);
    assert.match(cacTruyVan[0].sql, /pg_advisory_xact_lock/);
    assert.match(cacTruyVan[1].sql, /SELECT t\.id/);
    assert.match(cacTruyVan[1].sql, /FOR UPDATE OF t/);
    assert.match(cacTruyVan[2].sql, /INSERT INTO chuyen_di/);
    assert.match(cacTruyVan[2].sql, /CROSS JOIN \(VALUES \('DON_SANG'\), \('TRA_CHIEU'\)\)/);
    assert.match(cacTruyVan[2].sql, /AND NOT EXISTS/);
    assert.doesNotMatch(cacTruyVan[2].sql, /ON CONFLICT \(tuyen_id, ngay, chieu\)/);
    assert.match(cacTruyVan[2].sql, /tx\.nguoi_dung_id = \$1 OR bm\.nguoi_dung_id = \$1/);
    assert.match(cacTruyVan[2].sql, /nd_tx\.dang_hoat_dong = TRUE/);
    assert.match(
      cacTruyVan[2].sql,
      /t\.bao_mau_id IS NULL OR nd_bm\.dang_hoat_dong = TRUE/,
    );
    assert.match(cacTruyVan[2].sql, /FROM don_nghi dn/);
    assert.match(cacTruyVan[2].sql, /dn\.trang_thai = 'APPROVED'/);
    assert.match(cacTruyVan[2].sql, /t\.bao_mau_id IS NOT NULL/);
    assert.deepEqual(cacTruyVan[0].params, [731082146]);
    assert.deepEqual(cacTruyVan[1].params, [id, vaiTro]);
    assert.deepEqual(cacTruyVan[2].params, [id, vaiTro, ngay]);
    assert.deepEqual(cacTruyVan[3].params, [id, vaiTro, ngay]);
    assert.match(cacTruyVan[3].sql, /SELECT cd\.\*/);
  }
});

test('không tạo chuyến cho ngày quá khứ và từ chối ngày sai định dạng', async () => {
  const quaKhu = await goi(
    '/api/van-hanh/chuyen-hom-nay?ngay=2000-01-01',
    10,
    'TAI_XE',
  );

  assert.equal(quaKhu.status, 200);
  assert.equal(cacTruyVan.length, 4);
  assert.match(cacTruyVan[2].sql, /COALESCE\(\$3::date, CURRENT_DATE\) >= CURRENT_DATE/);
  assert.match(cacTruyVan[3].sql, /SELECT cd\.\*/);

  cacTruyVan.length = 0;
  const sai = await goi(
    '/api/van-hanh/chuyen-hom-nay?ngay=2026-02-30',
    10,
    'TAI_XE',
  );

  assert.equal(sai.status, 400);
  assert.equal(cacTruyVan.length, 0);
});

test('tạo ca được cả khi cơ sở dữ liệu không có unique index cho khóa chuyến', async () => {
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (/ON CONFLICT \(tuyen_id, ngay, chieu\)/.test(sql)) {
      const error = new Error('no unique constraint matching ON CONFLICT');
      error.code = '42P10';
      throw error;
    }
    return { rows: [] };
  };

  const ngay = new Date().toISOString().slice(0, 10);
  const response = await goi(
    `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
    10,
    'TAI_XE',
  );

  assert.equal(response.status, 200);
  assert.equal(cacTruyVan.length, 4);
  assert.match(cacTruyVan[0].sql, /pg_advisory_xact_lock/);
  assert.match(cacTruyVan[1].sql, /FOR UPDATE OF t/);
  assert.match(cacTruyVan[2].sql, /AND NOT EXISTS/);
  assert.doesNotMatch(cacTruyVan[2].sql, /ON CONFLICT \(tuyen_id, ngay, chieu\)/);
});

test('trả lỗi dịch vụ thay vì làm rơi request khi DB từ chối tạo ca', async () => {
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (/INSERT INTO chuyen_di/.test(sql)) {
      const error = new Error('no unique constraint matching ON CONFLICT');
      error.code = '42P10';
      throw error;
    }
    return { rows: [] };
  };

  const response = await goi('/api/van-hanh/chuyen-hom-nay', 10, 'TAI_XE');

  assert.equal(response.status, 503);
  assert.equal(response.body.loi, 'Không thể tải danh sách chuyến đi. Vui lòng thử lại.');
});
