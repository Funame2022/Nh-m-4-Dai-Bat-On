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

test('GET chuyen-hom-nay chi doc cac chuyen da tao, khong tu tao du lieu', async () => {
  const ngay = new Date().toISOString().slice(0, 10);
  const chuyen = {
    id: 31,
    tuyen_id: 4,
    ngay,
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_CHAY',
  };
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    return { rows: [chuyen] };
  };

  const response = await goi(
    `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
    10,
    'TAI_XE',
  );

  assert.equal(response.status, 200);
  assert.deepEqual(response.body, [chuyen]);
  assert.equal(cacTruyVan.length, 1);
  assert.match(cacTruyVan[0].sql, /SELECT cd\.\*/);
  assert.doesNotMatch(
    cacTruyVan[0].sql,
    /INSERT|UPDATE|DELETE|FOR UPDATE|pg_advisory_xact_lock/i,
  );
  assert.deepEqual(cacTruyVan[0].params, [10, 'TAI_XE', ngay]);
});

async function goi(duongDan, id, vaiTro) {
  const response = await fetch(`${baseUrl}${duongDan}`, {
    headers: { Authorization: `Bearer ${token(id, vaiTro)}` },
  });
  return { status: response.status, body: await response.json() };
}

test('GET chuyen-hom-nay chi liet ke chuyen da tao cho nhan vien duoc giao', async () => {
  const ngay = new Date().toISOString().slice(0, 10);
  const chuyen = {
    id: 31,
    tuyen_id: 4,
    ngay,
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_CHAY',
  };
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    return { rows: [chuyen] };
  };

  for (const [id, vaiTro] of [[10, 'TAI_XE'], [20, 'BAO_MAU']]) {
    cacTruyVan.length = 0;
    const response = await goi(
      `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
      id,
      vaiTro,
    );

    assert.equal(response.status, 200);
    assert.deepEqual(response.body, [chuyen]);
    assert.equal(cacTruyVan.length, 1);
    assert.match(cacTruyVan[0].sql, /SELECT cd\.\*/);
    assert.match(cacTruyVan[0].sql, /tx\.nguoi_dung_id = \$1 OR bm\.nguoi_dung_id = \$1/);
    assert.doesNotMatch(
      cacTruyVan[0].sql,
      /INSERT|UPDATE|DELETE|FOR UPDATE|pg_advisory_xact_lock/i,
    );
    assert.deepEqual(cacTruyVan[0].params, [id, vaiTro, ngay]);
  }
});

test('GET cho phép đọc ngày quá khứ va tu choi ngay sai dinh dang', async () => {
  const quaKhu = await goi(
    '/api/van-hanh/chuyen-hom-nay?ngay=2000-01-01',
    10,
    'TAI_XE',
  );

  assert.equal(quaKhu.status, 200);
  assert.deepEqual(quaKhu.body, []);
  assert.equal(cacTruyVan.length, 1);
  assert.match(cacTruyVan[0].sql, /COALESCE\(\$3::date, CURRENT_DATE\)/);
  assert.doesNotMatch(cacTruyVan[0].sql, /INSERT|UPDATE|DELETE/i);
  assert.deepEqual(cacTruyVan[0].params, [10, 'TAI_XE', '2000-01-01']);

  cacTruyVan.length = 0;
  const sai = await goi(
    '/api/van-hanh/chuyen-hom-nay?ngay=2026-02-30',
    10,
    'TAI_XE',
  );

  assert.equal(sai.status, 400);
  assert.equal(cacTruyVan.length, 0);
});

test('GET tra 503 neu truy van danh sach chuyen gap loi DB', async () => {
  const ngay = new Date().toISOString().slice(0, 10);
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    throw new Error('mat ket noi');
  };

  const response = await goi(
    `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
    10,
    'TAI_XE',
  );

  assert.equal(response.status, 503);
  assert.equal(response.body.loi, 'Không thể tải danh sách chuyến đi. Vui lòng thử lại.');
  assert.equal(cacTruyVan.length, 1);
  assert.doesNotMatch(cacTruyVan[0].sql, /INSERT|UPDATE|DELETE/i);
});

test('GET chuyen-hom-nay tu tao chuyen hom nay cho tuyen duoc phan cong', async () => {
  const chuyen = {
    id: 41,
    tuyen_id: 15,
    ngay: new Date().toISOString().slice(0, 10),
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_CHAY',
  };
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (/INSERT INTO chuyen_di/.test(sql)) return { rows: [] };
    return { rows: [chuyen] };
  };

  const response = await goi('/api/van-hanh/chuyen-hom-nay', 10, 'TAI_XE');

  assert.equal(response.status, 200);
  assert.deepEqual(response.body, [chuyen]);
  assert.equal(cacTruyVan.length, 2);
  assert.match(cacTruyVan[0].sql, /INSERT INTO chuyen_di/);
  assert.match(cacTruyVan[0].sql, /ON CONFLICT \(tuyen_id, ngay, chieu\) DO NOTHING/);
  assert.deepEqual(cacTruyVan[0].params, [10]);
  assert.match(cacTruyVan[1].sql, /SELECT cd\.\*/);
});
