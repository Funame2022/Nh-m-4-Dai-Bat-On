const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';
process.env.GOONG_API_KEY = 'khoa-thu-nghiem-goong';

const goiGoong = [];
const fetchGoc = global.fetch;
let duLieu = {};
let tuChoiQuyen = false;
let cacTruyVan = [];

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: async (sql, params) => {
      cacTruyVan.push(sql);
      if (/SELECT vai_tro, dang_hoat_dong, auth_version[\s\S]+FROM nguoi_dung/.test(sql)) {
        return {
          rows: [{ vai_tro: params[1], dang_hoat_dong: true, auth_version: 0 }],
        };
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return { rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] };
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return { rows: [] };
      }
      if (/LEFT JOIN LATERAL/.test(sql)) {
        return {
          rows: [{
            chuyen_di_id: 30,
            vi_do: null,
            kinh_do: null,
            do_chinh_xac: null,
            thoi_diem_do: null,
            cap_nhat_luc: null,
            da_xuong_xe: true,
          }],
        };
      }
      if (sql.includes('FROM phu_huynh_hoc_sinh')) {
        return { rows: tuChoiQuyen ? [] : [{ '?column?': 1 }] };
      }
      if (sql.includes('AS diem_dung_cua_con_id')) {
        return { rows: duLieu.dangKy ?? [] };
      }
      if (sql.includes('FROM diem_dung') && sql.includes('ORDER BY thu_tu ASC')) {
        return { rows: duLieu.diemDung ?? [] };
      }
      if (sql.includes('FROM vi_tri_xe')) {
        return { rows: duLieu.gps ?? [] };
      }
      return { rows: [] };
    },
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

before(async () => {
  const app = express();
  app.use('/api/phu-huynh', phuHuynhRouter);
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  global.fetch = fetchGoc;
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  goiGoong.length = 0;
  cacTruyVan = [];
  tuChoiQuyen = false;
  phuHuynhRouter.xoaCacheThoiGianBieu();
  duLieu = {
    dangKy: [{
      tuyen_id: 10,
      chuyen_di_id: 30,
      chieu: 'TRA_CHIEU',
      trang_thai: 'DANG_CHAY',
      da_xuong_xe: false,
      co_chuyen_hom_nay: true,
      ten_tuyen: 'Liên Quân',
      diem_dung_cua_con_id: 21,
      gio_du_kien_cua_con: '07:12:00',
    }],
    diemDung: [
      {
        id: 20, thu_tu: 1, ten: 'Cổng chính', dia_chi: '1 Đường A',
        vi_do: 10.77, kinh_do: 106.7, gio_du_kien: '07:05:00',
      },
      {
        id: 21, thu_tu: 2, ten: 'Ngã tư B', dia_chi: '2 Đường B',
        vi_do: 10.78, kinh_do: 106.71, gio_du_kien: '07:12:00',
      },
    ],
    gps: [
      { loai: 'bat_dau', vi_do: 10.76, kinh_do: 106.69, thoi_diem: '2026-12-14T23:50:00.000Z' },
      { loai: 'hien_tai', vi_do: 10.765, kinh_do: 106.695, thoi_diem: '2026-12-15T00:00:00.000Z' },
    ],
  };
  global.fetch = async (url) => {
    goiGoong.push(new URL(url));
    return new Response(JSON.stringify({
      routes: [{
        overview_polyline: { points: 'polyline' },
        legs: [{ distance: { value: 1000 }, duration: { value: 300 } }],
      }],
    }), { status: 200, headers: { 'content-type': 'application/json' } });
  };
});

async function goi(hocSinhId = 11, query = '') {
  const response = await fetchGoc(
    `${baseUrl}/api/phu-huynh/con/${hocSinhId}/thoi-gian-bieu${query}`,
    { headers: { Authorization: `Bearer ${token}` } },
  );
  return { status: response.status, body: await response.json() };
}

async function goiTheoDoi(hocSinhId = 11) {
  const response = await fetchGoc(
    `${baseUrl}/api/phu-huynh/con/${hocSinhId}/theo-doi`,
    { headers: { Authorization: `Bearer ${token}` } },
  );
  return { status: response.status, body: await response.json() };
}

test('trả 403 khi học sinh không thuộc phụ huynh', async () => {
  tuChoiQuyen = true;
  const response = await goi();
  assert.equal(response.status, 403);
  assert.equal(goiGoong.length, 0);
});

test('chưa có chuyến vẫn trả điểm dừng, giờ dự kiến và hình học tuyến', async () => {
  duLieu.dangKy = [{
    tuyen_id: 10,
    chuyen_di_id: null,
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_TAO',
    co_chuyen_hom_nay: false,
    ten_tuyen: 'Liên Quân',
    diem_dung_cua_con_id: 21,
    gio_du_kien_cua_con: '07:12:00',
  }];

  const response = await goi();

  assert.equal(response.status, 200);
  assert.equal(response.body.chuyen.length, 1);
  const chuyen = response.body.chuyen[0];
  assert.equal(chuyen.trang_thai, 'CHUA_TAO');
  assert.equal(chuyen.nguon_uoc_tinh, 'CHUA_CO_DU_LIEU');
  assert.equal(chuyen.diem_dung.length, 2);
  assert.equal(chuyen.diem_dung[1].la_diem_cua_con, true);
  assert.equal(chuyen.diem_dung[1].gio_du_kien, '07:12:00');
  assert.equal(chuyen.diem_dung[1].phut_con_lai, null);
  assert.equal(chuyen.vi_tri_bat_dau, null);
  assert.deepEqual(chuyen.duong_di, ['polyline']);
  assert.equal(goiGoong.length, 1);
});

test('chuyến đang chạy trả vị trí bắt đầu và ETA từng trạm theo Goong', async () => {
  const response = await goi(11, '?lamMoi=1');

  assert.equal(response.status, 200);
  const chuyen = response.body.chuyen[0];
  assert.equal(chuyen.nguon_uoc_tinh, 'GOONG');
  assert.equal(chuyen.vi_tri_bat_dau.vi_do, 10.76);
  assert.equal(chuyen.vi_tri_hien_tai.vi_do, 10.765);
  assert.equal(chuyen.da_xuong_xe, false);
  assert.deepEqual(chuyen.duong_di, ['polyline']);
  assert.equal(chuyen.diem_dung.length, 2);
  assert.equal(chuyen.diem_dung[0].khoang_cach_m, 1000);
  assert.equal(chuyen.diem_dung[1].khoang_cach_m, 2000);
  assert.equal(chuyen.diem_dung[0].phut_con_lai, 5);
  assert.equal(chuyen.diem_dung[1].phut_con_lai, 11);
  assert.equal(chuyen.dung_tram_giay, 45);
  assert.ok(chuyen.diem_dung[0].gio_den_du_kien);
  assert.equal(goiGoong.length, 3);
  assert.equal(goiGoong[0].searchParams.get('origin'), '10.77,106.7');
  assert.equal(goiGoong[0].searchParams.get('destination'), '10.78,106.71');
  assert.equal(goiGoong[1].searchParams.get('origin'), '10.765,106.695');
  assert.equal(goiGoong[1].searchParams.get('destination'), '10.77,106.7');
  assert.equal(goiGoong[2].searchParams.get('origin'), '10.77,106.7');
  assert.equal(goiGoong[2].searchParams.get('destination'), '10.78,106.71');

  const phuHuynhCuaHocSinhKhac = await goi(12, '?lamMoi=1');
  assert.equal(phuHuynhCuaHocSinhKhac.status, 200);
  assert.equal(goiGoong.length, 3);
});

test('Goong lỗi thì vẫn trả ETA ước lượng theo khoảng cách', async () => {
  global.fetch = async () => {
    goiGoong.push('loi');
    return new Response('upstream error', { status: 500 });
  };

  const response = await goi(11, '?lamMoi=1');

  assert.equal(response.status, 200);
  const chuyen = response.body.chuyen[0];
  assert.equal(chuyen.nguon_uoc_tinh, 'KHOANG_CACH');
  assert.ok(chuyen.diem_dung.every((diem) => diem.phut_con_lai !== null));
  assert.ok(chuyen.diem_dung[1].khoang_cach_m > 0);
});

test('khi học sinh đã xuống xe thì thời gian biểu không trả tọa độ GPS của xe', async () => {
  duLieu.dangKy[0].da_xuong_xe = true;

  const response = await goi(11, '?lamMoi=1');

  assert.equal(response.status, 200);
  const chuyen = response.body.chuyen[0];
  assert.equal(chuyen.da_xuong_xe, true);
  assert.equal(chuyen.vi_tri_hien_tai, null);
  assert.equal(chuyen.vi_tri_bat_dau, null);
  assert.equal(
    cacTruyVan.some((sql) => /FROM vi_tri_xe/.test(sql)),
    false,
  );
});

test('API theo dõi ẩn tọa độ và thời điểm GPS sau khi học sinh xuống xe', async () => {
  const response = await goiTheoDoi();

  assert.equal(response.status, 200);
  assert.equal(response.body[0].da_xuong_xe, true);
  assert.equal(response.body[0].vi_do, null);
  assert.equal(response.body[0].kinh_do, null);
  assert.equal(response.body[0].cap_nhat_luc, null);
});

test('cache 15 giây tránh gọi lại Goong, lamMoi giữ cache tuyến cùng vị trí', async () => {
  await goi();
  assert.equal(goiGoong.length, 3);

  const lanHai = await goi();
  assert.equal(lanHai.status, 200);
  assert.equal(goiGoong.length, 3);

  const lamMoi = await goi(11, '?lamMoi=1');
  assert.equal(lamMoi.status, 200);
  assert.equal(goiGoong.length, 3);
});
