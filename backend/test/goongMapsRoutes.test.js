const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const fakeDb = {
  truyVan: async (sql, params) => {
    if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
      return { rows: [{ vai_tro: params[1], dang_hoat_dong: true, auth_version: 0 }] };
    }
    if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
      return { rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] };
    }
    if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
      return { rows: [] };
    }
    return { rows: [] };
  },
  trongGiaoDich: async (callback) => callback({ query: async () => ({ rows: [] }) }),
  pool: { end: async () => {} },
};
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: fakeDb,
};

const goongMaps = require('../src/goongMaps');
const router = require('../src/routes/goongMaps');
const TOKEN_QUAN_LY = jwt.sign({
  id: 1,
  vaiTro: 'QUAN_LY',
  authVersion: 0,
  sid: '11111111-1111-4111-8111-111111111111',
}, process.env.JWT_SECRET);
const TOKEN_PHU_HUYNH = jwt.sign({
  id: 4,
  vaiTro: 'PHU_HUYNH',
  authVersion: 0,
  sid: '11111111-1111-4111-8111-111111111111',
}, process.env.JWT_SECRET);

let server;
let baseUrl;
let daGoi;
const goc = {
  timGoiY: goongMaps.timGoiY,
  layChiTietDiaDiem: goongMaps.layChiTietDiaDiem,
  daoNguocToaDo: goongMaps.daoNguocToaDo,
};

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/quan-ly/dia-diem', router);
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  goongMaps.timGoiY = goc.timGoiY;
  goongMaps.layChiTietDiaDiem = goc.layChiTietDiaDiem;
  goongMaps.daoNguocToaDo = goc.daoNguocToaDo;
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  daGoi = [];
  goongMaps.timGoiY = async (q, options) => {
    daGoi.push({ ham: 'timGoiY', q, options });
    return [{ placeId: 'goong-p1', text: 'Chợ Bến Thành, TP.HCM' }];
  };
  goongMaps.layChiTietDiaDiem = async (placeId) => {
    daGoi.push({ ham: 'layChiTietDiaDiem', placeId });
    return { placeId, diaChi: 'Chợ Bến Thành', viDo: 10.77, kinhDo: 106.7 };
  };
  goongMaps.daoNguocToaDo = async (viDo, kinhDo) => {
    daGoi.push({ ham: 'daoNguocToaDo', viDo, kinhDo });
    return { placeId: 'goong-reverse-1', diaChi: 'Quận 1', viDo: 10.77, kinhDo: 106.7 };
  };
});

async function goi(path, token = TOKEN_QUAN_LY) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  const response = await fetch(baseUrl + path, { headers });
  const body = await response.json().catch(() => null);
  return { status: response.status, body };
}

test('route địa điểm từ chối thiếu token hoặc sai vai trò', async () => {
  assert.equal((await goi('/api/quan-ly/dia-diem/goi-y?q=chợ%20bến', null)).status, 401);
  assert.equal((await goi('/api/quan-ly/dia-diem/goi-y?q=chợ%20bến', TOKEN_PHU_HUYNH)).status, 403);
  assert.equal(daGoi.length, 0);
});

test('GET goi-y trả gợi ý và chuyển đủ tham số', async () => {
  const kq = await goi(
    '/api/quan-ly/dia-diem/goi-y?q=ch%E1%BB%A3%20b%E1%BA%BFn&sessionToken=phien-1&viDo=10.77&kinhDo=106.7',
  );
  assert.equal(kq.status, 200);
  assert.deepEqual(kq.body.goiY, [{ placeId: 'goong-p1', text: 'Chợ Bến Thành, TP.HCM' }]);
  assert.deepEqual(daGoi[0], {
    ham: 'timGoiY',
    q: 'chợ bến',
    options: { sessionToken: 'phien-1', viDo: '10.77', kinhDo: '106.7' },
  });
});

test('GET goi-y từ chối query ngắn và tọa độ không hợp lệ trước khi gọi Goong', async () => {
  assert.equal((await goi('/api/quan-ly/dia-diem/goi-y?q=a')).status, 400);
  assert.equal((await goi('/api/quan-ly/dia-diem/goi-y?q=ab')).status, 400);
  assert.equal((await goi('/api/quan-ly/dia-diem/goi-y?q=ch%E1%BB%A3%20b%E1%BA%BFn&viDo=91&kinhDo=106')).status, 400);
  assert.equal(daGoi.length, 0);
});

test('GET dao-nguoc không bị route placeId bắt nhầm và trả địa chỉ đảo ngược', async () => {
  const kq = await goi('/api/quan-ly/dia-diem/dao-nguoc?viDo=10.77&kinhDo=106.7');
  assert.equal(kq.status, 200);
  assert.equal(kq.body.placeId, 'goong-reverse-1');
  assert.equal(daGoi[0].ham, 'daoNguocToaDo');
});

test('GET placeId trả chi tiết địa điểm và từ chối Place ID rỗng', async () => {
  const kq = await goi('/api/quan-ly/dia-diem/goong-p1');
  assert.equal(kq.status, 200);
  assert.equal(kq.body.diaChi, 'Chợ Bến Thành');
  assert.equal(daGoi[0].ham, 'layChiTietDiaDiem');
  assert.equal((await goi('/api/quan-ly/dia-diem/%20')).status, 400);
});
