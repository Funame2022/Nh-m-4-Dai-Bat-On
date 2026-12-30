const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const { bamTokenQr } = require('../src/studentQr');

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
    trongGiaoDich: async (callback) => callback({
      query: (sql, params) => hienTai.truyVan(sql, params),
    }),
    pool: { end: async () => {} },
  },
};

const phuHuynhRouter = require('../src/routes/phuHuynh');
const token = jwt.sign({
  id: 4,
  vaiTro: 'PHU_HUYNH',
  authVersion: 0,
  sid: '11111111-1111-4111-8111-111111111111',
}, process.env.JWT_SECRET, {
  expiresIn: '1h',
});
let server;
let baseUrl;
let parentOwnsStudent = true;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/phu-huynh', phuHuynhRouter);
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
  parentOwnsStudent = true;
  hienTai.truyVan = async (sql) => {
    if (sql.includes('INSERT INTO ma_qr_hoc_sinh')) {
      return {
        rows: parentOwnsStudent
          ? [{ het_han_luc: '2026-12-27T14:20:00.000Z' }]
          : [],
      };
    }
    if (sql.includes('DELETE FROM ma_qr_hoc_sinh')) return { rows: [] };
    if (sql.includes('FROM phu_huynh_hoc_sinh')) return { rows: [{ '?column?': 1 }] };
    if (sql.includes('FROM dang_ky_tuyen dk')) {
      if (!sql.includes('LEFT JOIN chuyen_di cd')) return { rows: [] };
      return {
        rows: [{
          hoc_sinh_id: 11,
          chuyen_di_id: null,
          chieu: 'DON_SANG',
          trang_thai: 'CHUA_TAO',
          co_chuyen_hom_nay: false,
          ten_tuyen: 'Tuyến 01',
          ten_diem_dung: 'Cổng trường',
          gio_du_kien: '07:10:00',
          vi_do: null,
          kinh_do: null,
        }],
      };
    }
    return { rows: [] };
  };
});

async function goiTheoDoi() {
  const response = await fetch(`${baseUrl}/api/phu-huynh/con/11/theo-doi`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  return { status: response.status, body: await response.json() };
}

test('vẫn trả tuyến và giờ đón khi chưa có chuyến vận hành hôm nay', async () => {
  let sqlDaChay = '';
  const truyVanGoc = hienTai.truyVan;
  hienTai.truyVan = async (sql, params) => {
    if (sql.includes('FROM dang_ky_tuyen dk')) sqlDaChay = sql;
    return truyVanGoc(sql, params);
  };

  const response = await goiTheoDoi();

  assert.equal(response.status, 200);
  assert.equal(response.body.length, 1);
  assert.equal(response.body[0].ten_tuyen, 'Tuyến 01');
  assert.equal(response.body[0].gio_du_kien, '07:10:00');
  assert.equal(response.body[0].chuyen_di_id, null);
  assert.equal(response.body[0].co_chuyen_hom_nay, false);
  assert.match(sqlDaChay, /LEFT JOIN chuyen_di cd/);
  assert.match(sqlDaChay, /WHEN 'DON' THEN 'DON_SANG'/);
});

test('không trả tuyến của học sinh không thuộc phụ huynh', async () => {
  hienTai.truyVan = async () => ({ rows: [] });

  const response = await goiTheoDoi();

  assert.equal(response.status, 403);
});

test('cấp QR ngẫu nhiên, chỉ lưu hash và giới hạn thời gian sử dụng', async () => {
  let hashDaLuu;
  const sqlDaChay = [];
  hienTai.truyVan = async (sql, params = []) => {
    sqlDaChay.push(sql);
    if (sql.includes('FROM phu_huynh_hoc_sinh') && sql.includes('FOR UPDATE')) {
      return { rows: parentOwnsStudent ? [{ '?column?': 1 }] : [] };
    }
    if (sql.includes('INSERT INTO ma_qr_hoc_sinh')) {
      hashDaLuu = params[2];
      assert.match(sql, /INTERVAL '2 minutes'/);
      return { rows: [{ het_han_luc: '2026-12-27T14:20:00.000Z' }] };
    }
    return { rows: [] };
  };

  const response = await fetch(`${baseUrl}/api/phu-huynh/con/11/ma-qr`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store, private');
  assert.match(body.token, /^[A-Za-z0-9_-]{43}$/);
  assert.equal(hashDaLuu, bamTokenQr(body.token));
  assert.notEqual(hashDaLuu, body.token);
  assert.ok(sqlDaChay.findIndex((sql) => sql.includes('UPDATE ma_qr_hoc_sinh')) <
    sqlDaChay.findIndex((sql) => sql.includes('INSERT INTO ma_qr_hoc_sinh')));
});

test('không cấp QR cho học sinh không thuộc phụ huynh', async () => {
  parentOwnsStudent = false;
  hienTai.truyVan = async (sql) => (
    sql.includes('FROM phu_huynh_hoc_sinh') ? { rows: [] } : { rows: [] }
  );

  const response = await fetch(`${baseUrl}/api/phu-huynh/con/11/ma-qr`, {
    headers: { Authorization: `Bearer ${token}` },
  });

  assert.equal(response.status, 403);
});

test('thu hồi các mã QR còn hiệu lực của học sinh thuộc phụ huynh', async () => {
  let sqlThuHoi = '';
  hienTai.truyVan = async (sql) => {
    if (sql.includes('FROM phu_huynh_hoc_sinh')) {
      return { rows: [{ '?column?': 1 }] };
    }
    if (sql.includes('UPDATE ma_qr_hoc_sinh')) {
      sqlThuHoi = sql;
      return { rows: [{ id: 1 }, { id: 2 }] };
    }
    return { rows: [] };
  };

  const response = await fetch(`${baseUrl}/api/phu-huynh/con/11/ma-qr`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${token}` },
  });
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(body.thuHoi, 2);
  assert.match(sqlThuHoi, /thu_hoi_luc = NOW\(\)/);
  assert.match(sqlThuHoi, /het_han_luc > NOW\(\)/);
});
