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
    trongGiaoDich: async (fn) => fn({ query: hienTai.truyVan }),
    pool: { end: async () => {} },
  },
};

const vanHanhRouter = require('../src/routes/vanHanh');
const token = (id, vaiTro) => jwt.sign({
  id,
  vaiTro,
  authVersion: 0,
  sid: '11111111-1111-4111-8111-111111111111',
}, process.env.JWT_SECRET);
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
  server.closeAllConnections?.();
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

test('GET chuyen-hom-nay chi doc cac chuyen da tao, khong tu tao du lieu', async () => {
  const ngay = '2026-12-28';
  const chuyen = {
    id: 31,
    tuyen_id: 4,
    ngay,
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_CHAY',
  };
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (/SELECT cd\.\*/.test(sql)) return { rows: [chuyen] };
    if (/SELECT 'TAI_XE' AS vai_tro/.test(sql)) {
      return { rows: [{ vai_tro: 'TAI_XE', nguoi_dung_id: 10 }] };
    }
    return { rows: [] };
  };

  const response = await goi(
    `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
    10,
    'TAI_XE',
  );

  assert.equal(response.status, 200);
  assert.deepEqual(response.body, [chuyen]);
  assert.match(cacTruyVan[0].sql, /SELECT cd\.\*/);
  for (const q of cacTruyVan) {
    assert.doesNotMatch(
      q.sql,
      /INSERT|UPDATE|DELETE|FOR UPDATE|pg_advisory_xact_lock/i,
    );
  }
  assert.deepEqual(cacTruyVan[0].params, [ngay]);
});

test('GET chuyen-hom-nay chi liet ke chuyen da tao cho nhan vien duoc giao', async () => {
  const ngay = '2026-12-28';
  const chuyen = {
    id: 31,
    tuyen_id: 4,
    ngay,
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_CHAY',
  };
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    if (/SELECT cd\.\*/.test(sql)) return { rows: [chuyen] };
    if (/SELECT 'TAI_XE' AS vai_tro/.test(sql)) {
      return {
        rows: [
          { vai_tro: 'TAI_XE', nguoi_dung_id: 10 },
          { vai_tro: 'BAO_MAU', nguoi_dung_id: 20 },
        ],
      };
    }
    return { rows: [] };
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
    assert.match(cacTruyVan[0].sql, /SELECT cd\.\*/);
    for (const q of cacTruyVan) {
      assert.doesNotMatch(
        q.sql,
        /INSERT|UPDATE|DELETE|FOR UPDATE|pg_advisory_xact_lock/i,
      );
    }
    assert.deepEqual(cacTruyVan[0].params, [ngay]);
  }

  const nguoiLa = await goi(
    `/api/van-hanh/chuyen-hom-nay?ngay=${ngay}`,
    99,
    'TAI_XE',
  );
  assert.equal(nguoiLa.status, 200);
  assert.deepEqual(nguoiLa.body, []);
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
  assert.match(
    cacTruyVan[0].sql,
    /COALESCE\(\$1::date, \(NOW\(\) AT TIME ZONE 'Asia\/Ho_Chi_Minh'\)::date\)/,
  );
  assert.doesNotMatch(cacTruyVan[0].sql, /INSERT|UPDATE|DELETE/i);
  assert.deepEqual(cacTruyVan[0].params, ['2000-01-01']);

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
  const ngay = '2026-12-28';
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

test('GET chuyen-hom-nay khong tao lai chuyen bi xoa khi nhan vien refresh', async () => {
  hienTai.truyVan = async (sql, params) => {
    cacTruyVan.push({ sql, params });
    return { rows: [] };
  };

  const response = await goi('/api/van-hanh/chuyen-hom-nay', 10, 'TAI_XE');

  assert.equal(response.status, 200);
  assert.deepEqual(response.body, []);
  assert.equal(cacTruyVan.length, 1);
  assert.match(cacTruyVan[0].sql, /SELECT cd\.\*/);
  assert.doesNotMatch(cacTruyVan[0].sql, /INSERT|UPDATE|DELETE/i);
  assert.deepEqual(cacTruyVan[0].params, [null]);
});
