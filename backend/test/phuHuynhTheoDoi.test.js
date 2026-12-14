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
        return Promise.resolve({ rows: [{ vai_tro: params[1], dang_hoat_dong: true }] });
      }
      return hienTai.truyVan(sql, params);
    },
    pool: { end: async () => {} },
  },
};

const phuHuynhRouter = require('../src/routes/phuHuynh');
const token = jwt.sign({ id: 4, vaiTro: 'PHU_HUYNH' }, process.env.JWT_SECRET, {
  expiresIn: '1h',
});
let server;
let baseUrl;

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
  hienTai.truyVan = async (sql) => {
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
