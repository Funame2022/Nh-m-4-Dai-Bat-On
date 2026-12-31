const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = {
  truyVan: async () => ({ rows: [] }),
  trongGiaoDich: async (callback) => callback({ query: async () => ({ rows: [] }) }),
};

const fakeDb = {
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
  trongGiaoDich: (callback) => hienTai.trongGiaoDich(callback),
  pool: { end: async () => {} },
};

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: fakeDb,
};

const socketCalls = { revokedUserIds: [] };
const giamSatSocket = require('../src/giamSatSocket');
giamSatSocket.dongPhienNguoiDung = (userId) =>
  socketCalls.revokedUserIds.push(Number(userId));

const quanLyRouter = require('../src/routes/quanLy');
const goongMaps = require('../src/goongMaps');
const TOKEN = jwt.sign({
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
  socketCalls.revokedUserIds.length = 0;
  hienTai.truyVan = async () => ({ rows: [] });
  hienTai.trongGiaoDich = async (callback) => callback({ query: async () => ({ rows: [] }) });
});

async function goi(duongDan, tuyChon = {}) {
  const headers = { Authorization: `Bearer ${TOKEN}`, ...(tuyChon.headers || {}) };
  if (tuyChon.body !== undefined) headers['Content-Type'] = 'application/json';
  const phanHoi = await fetch(baseUrl + duongDan, { ...tuyChon, headers });
  const body = await phanHoi.json().catch(() => null);
  return { status: phanHoi.status, body };
}

const BODY_DIEM_DUNG = {
  thuTu: 4,
  ten: ' Cổng phụ ',
  viDo: 10.75,
  kinhDo: 106.68,
  gioDuKien: '07:15',
};

function taiXeDatTheoXe(overrides = {}) {
  return {
    tai_xe_dang_hoat_dong: true,
    ho_ten: 'Tài Xế Đạt',
    so_gplx: 'GPLX-TEST',
    trang_thai_gplx: 'DAT',
    han_gplx: '2999-12-31',
    hang_gplx: 'D2',
    han_ho_so: '2999-12-31',
    trang_thai_ho_so: 'ACTIVE',
    ma_cccd: '012345678901',
    han_cccd: '2999-12-31',
    ngay_sinh: '1990-01-01',
    que_quan: 'Hà Nội',
    dia_chi_thuong_tru: 'Hà Nội',
    nguoi_lien_he_khan_cap: 'Người liên hệ',
    sdt_lien_he_khan_cap: '0900000000',
    giay_to_bat_buoc_thieu: [],
    xe_id: 1,
    hang_gplx_yeu_cau: 'D2',
    ...overrides,
  };
}

function goiCapNhat(tuyenId = 2, diemDungId = 5, body = BODY_DIEM_DUNG) {
  return goi(`/api/quan-ly/tuyen/${tuyenId}/diem-dung/${diemDungId}`, {
    method: 'PUT',
    body: JSON.stringify(body),
  });
}

test('GET /tuyen/:id/duong-di tra hinh hoc Goong theo thu tu diem dung', async () => {
  const layChiDuongGoc = goongMaps.layChiDuong;
  let dauVao;
  goongMaps.layChiDuong = async (diemXuatPhat, diemDung) => {
    dauVao = { diemXuatPhat, diemDung };
    return {
      segments: ['duong-1', 'duong-2'],
      legs: [
        { distanceMeters: 1200, durationSeconds: 180 },
        { distanceMeters: 800, durationSeconds: 120 },
      ],
      distanceMeters: 2000,
      durationSeconds: 300,
    };
  };
  hienTai.truyVan = async (sql) => {
    assert.match(sql, /FROM diem_dung/);
    return {
      rows: [
        { id: 11, thu_tu: 1, ten: 'Cổng trường', vi_do: 10.77, kinh_do: 106.7 },
        { id: 12, thu_tu: 2, ten: 'Ngã tư', vi_do: 10.78, kinh_do: 106.71 },
        { id: 13, thu_tu: 3, ten: 'Điểm cuối', vi_do: 10.79, kinh_do: 106.72 },
      ],
    };
  };

  try {
    const kq = await goi('/api/quan-ly/tuyen/2/duong-di');

    assert.equal(kq.status, 200);
    assert.deepEqual(kq.body, {
      segments: ['duong-1', 'duong-2'],
      legs: [
        { distanceMeters: 1200, durationSeconds: 180 },
        { distanceMeters: 800, durationSeconds: 120 },
      ],
      distanceMeters: 2000,
      durationSeconds: 300,
    });
    assert.deepEqual(dauVao, {
      diemXuatPhat: { viDo: 10.77, kinhDo: 106.7 },
      diemDung: [
        { viDo: 10.78, kinhDo: 106.71 },
        { viDo: 10.79, kinhDo: 106.72 },
      ],
    });
  } finally {
    goongMaps.layChiDuong = layChiDuongGoc;
  }
});

test('GET /tuyen/:id/duong-di tu choi diem thieu toa do truoc khi goi Goong', async () => {
  const layChiDuongGoc = goongMaps.layChiDuong;
  let soLanGoiGoong = 0;
  goongMaps.layChiDuong = async () => {
    soLanGoiGoong += 1;
    return { segments: [], legs: [], distanceMeters: 0, durationSeconds: 0 };
  };
  hienTai.truyVan = async () => ({
    rows: [
      { id: 11, thu_tu: 1, ten: 'Cổng trường', vi_do: 10.77, kinh_do: 106.7 },
      { id: 12, thu_tu: 2, ten: 'Điểm chưa có tọa độ', vi_do: null, kinh_do: null },
    ],
  });

  try {
    const kq = await goi('/api/quan-ly/tuyen/2/duong-di');

    assert.equal(kq.status, 409);
    assert.match(kq.body.loi, /chưa có tọa độ hợp lệ/);
    assert.equal(soLanGoiGoong, 0);
  } finally {
    goongMaps.layChiDuong = layChiDuongGoc;
  }
});

test('GET /kiem-tra-xe/ngoai-le tra checklist chua dat cho quan ly duyet', async () => {
  const checklist = {
    lop_xe: true,
    den_xe: true,
    phanh: false,
    day_an_toan: true,
    cua_xe: true,
    thiet_bi_khan_cap: true,
  };
  hienTai.truyVan = async (sql) => {
    assert.match(sql, /FROM kiem_tra_xe_chuyen kx/);
    assert.match(sql, /cd\.trang_thai = 'CHUA_CHAY'/);
    assert.match(sql, /kx\.ngoai_le_boi IS NULL/);
    return {
      rows: [
        {
          chuyen_di_id: 42,
          ten_tuyen: 'Tuyến 01',
          bien_so: '51A-12345',
          cac_muc: checklist,
        },
      ],
    };
  };

  const response = await goi('/api/quan-ly/kiem-tra-xe/ngoai-le');

  assert.equal(response.status, 200);
  assert.equal(response.body.length, 1);
  assert.equal(response.body[0].chuyen_di_id, 42);
  assert.deepEqual(response.body[0].cac_muc, checklist);
});

// ================= GET /dang-ky-tuyen =================

test('GET /dang-ky-tuyen loc theo bo loc va tra ve cac cot join', async () => {
  const daGoi = [];
  hienTai.truyVan = async (sql, params) => {
    daGoi.push({ sql, params });
    return {
      rows: [{
        hoc_sinh_id: 7,
        tuyen_id: 2,
        diem_dung_id: 5,
        chieu: 'DON_SANG',
        ma_hs: 'HS007',
        ho_ten: 'Nguyễn Văn A',
        ten_tuyen: 'Tuyến 02',
        ten_diem_dung: 'Điểm 05',
        thu_tu_diem_dung: 3,
      }],
    };
  };

  const kq = await goi('/api/quan-ly/dang-ky-tuyen?hocSinhId=7&tuyenId=2&chieu=DON_SANG');

  assert.equal(kq.status, 200);
  assert.equal(daGoi.length, 1);
  assert.deepEqual(daGoi[0].params, [7, 2, 'DON_SANG']);
  assert.match(daGoi[0].sql, /FROM dang_ky_tuyen dk/);
  assert.match(daGoi[0].sql, /JOIN hoc_sinh/);
  assert.match(daGoi[0].sql, /JOIN tuyen/);
  assert.match(daGoi[0].sql, /dd\.ten AS ten_diem_dung/);
  assert.match(daGoi[0].sql, /dd\.thu_tu AS thu_tu_diem_dung/);
  assert.match(daGoi[0].sql, /dd\.gio_du_kien::text/);
  assert.equal(kq.body[0].ma_hs, 'HS007');
  assert.equal(kq.body[0].ten_diem_dung, 'Điểm 05');
  assert.equal(kq.body[0].thu_tu_diem_dung, 3);
});

test('GET /dang-ky-tuyen khong co bo loc thi tra ve tat ca', async () => {
  const daGoi = [];
  hienTai.truyVan = async (sql, params) => {
    daGoi.push({ sql, params });
    return { rows: [] };
  };

  const kq = await goi('/api/quan-ly/dang-ky-tuyen');

  assert.equal(kq.status, 200);
  assert.deepEqual(daGoi[0].params, []);
  assert.doesNotMatch(daGoi[0].sql, /WHERE/);
});

test('GET /dang-ky-tuyen tu choi bo loc khong hop le', async () => {
  let soLanGoiDb = 0;
  hienTai.truyVan = async () => {
    soLanGoiDb += 1;
    return { rows: [] };
  };

  const dsDuongDanSai = [
    '/api/quan-ly/dang-ky-tuyen?hocSinhId=abc',
    '/api/quan-ly/dang-ky-tuyen?hocSinhId=0',
    '/api/quan-ly/dang-ky-tuyen?hocSinhId=9007199254740993',
    '/api/quan-ly/dang-ky-tuyen?tuyenId=-1',
    '/api/quan-ly/dang-ky-tuyen?tuyenId=1.5',
    '/api/quan-ly/dang-ky-tuyen?tuyenId=2147483648',
    '/api/quan-ly/dang-ky-tuyen?chieu=SAI',
    '/api/quan-ly/dang-ky-tuyen?chieu=DON',
  ];

  for (const duongDan of dsDuongDanSai) {
    const kq = await goi(duongDan);
    assert.equal(kq.status, 400, duongDan);
  }
  assert.equal(soLanGoiDb, 0);
});

// ================= PUT /tuyen/:tuyenId/diem-dung/:diemDungId =================

test('PUT diem dung cap nhat thanh cong va giu tuyen_id', async () => {
  const cacLenh = [];
  let daGiaoDich = false;
  hienTai.trongGiaoDich = async (callback) => {
    daGiaoDich = true;
    return callback({
      query: async (sql, params) => {
        cacLenh.push({ sql, params });
        if (/FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
        if (/SELECT id FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
          return { rows: [{ id: 5 }] };
        }
        if (/thu_tu = \$2 AND id <> \$3/.test(sql)) return { rows: [] };
        if (/UPDATE diem_dung/.test(sql)) {
          return {
            rows: [{
              id: 5,
              tuyen_id: 2,
              thu_tu: 4,
              ten: 'Cổng phụ',
              vi_do: 10.75,
              kinh_do: 106.68,
              gio_du_kien: '07:15',
            }],
          };
        }
        throw new Error(`SQL khong mong doi: ${sql}`);
      },
    });
  };

  const kq = await goiCapNhat();

  assert.equal(kq.status, 200);
  assert.equal(daGiaoDich, true);
  assert.equal(kq.body.id, 5);
  assert.equal(kq.body.tuyen_id, 2);
  assert.equal(kq.body.thu_tu, 4);

  const lenhCapNhat = cacLenh.find(({ sql }) => /UPDATE diem_dung/.test(sql));
  assert.deepEqual(lenhCapNhat.params, [4, 'Cổng phụ', 10.75, 106.68, true, '07:15', true, '07:15', true, '07:15', null, null, 5, 2]);
});

test('PUT diem dung tu choi toa do khong hop le', async () => {
  let daGiaoDich = false;
  hienTai.trongGiaoDich = async () => {
    daGiaoDich = true;
    throw new Error('khong duoc mo giao dich');
  };

  const dsBodySai = [
    { ...BODY_DIEM_DUNG, viDo: 91 },
    { ...BODY_DIEM_DUNG, viDo: -91 },
    { ...BODY_DIEM_DUNG, viDo: 'abc' },
    { ...BODY_DIEM_DUNG, kinhDo: 181 },
    { ...BODY_DIEM_DUNG, kinhDo: -181 },
  ];

  for (const body of dsBodySai) {
    const kq = await goiCapNhat(2, 5, body);
    assert.equal(kq.status, 400);
  }
  assert.equal(daGiaoDich, false);
});

test('PUT diem dung tu choi body khong hop le', async () => {
  let daGiaoDich = false;
  hienTai.trongGiaoDich = async () => {
    daGiaoDich = true;
    throw new Error('khong duoc mo giao dich');
  };

  const dsBodySai = [
    { ...BODY_DIEM_DUNG, thuTu: 0 },
    { ...BODY_DIEM_DUNG, thuTu: 1.5 },
    { ...BODY_DIEM_DUNG, thuTu: 2147483648 },
    { ...BODY_DIEM_DUNG, ten: '   ' },
    { ...BODY_DIEM_DUNG, gioDuKien: '7:15' },
    { ...BODY_DIEM_DUNG, gioDuKien: '24:00' },
    { thuTu: 1, ten: 'A', viDo: 0, kinhDo: 0 },
  ];

  for (const body of dsBodySai) {
    const kq = await goiCapNhat(2, 5, body);
    assert.equal(kq.status, 400);
  }
  assert.equal(daGiaoDich, false);
});

test('PUT diem dung tu choi id tuyen hoac diem dung khong hop le', async () => {
  let daGiaoDich = false;
  hienTai.trongGiaoDich = async () => {
    daGiaoDich = true;
    throw new Error('khong duoc mo giao dich');
  };

  assert.equal((await goiCapNhat('abc', 5)).status, 400);
  assert.equal((await goiCapNhat(2, '0')).status, 400);
  assert.equal(daGiaoDich, false);
});

test('PUT diem dung tra 404 khi khong tim thay tuyen', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FOR UPDATE/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goiCapNhat(99, 5);
  assert.equal(kq.status, 404);
});

test('PUT diem dung tra 404 khi diem dung khong thuoc tuyen', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goiCapNhat(2, 999);
  assert.equal(kq.status, 404);
});

test('PUT diem dung tra 409 khi thu tu bi trung trong tuyen', async () => {
  let soLanCapNhat = 0;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [{ id: 5 }] };
      }
      if (/thu_tu = \$2 AND id <> \$3/.test(sql)) return { rows: [{ id: 9 }] };
      if (/UPDATE diem_dung/.test(sql)) soLanCapNhat += 1;
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goiCapNhat();
  assert.equal(kq.status, 409);
  assert.equal(soLanCapNhat, 0);
});

// ================= POST /tuyen/:tuyenId/diem-dung =================

test('POST diem dung them thanh cong', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE tuyen_id = \$1 AND thu_tu = \$2/.test(sql)) {
        return { rows: [] };
      }
      if (/INSERT INTO diem_dung/.test(sql)) {
        return {
          rows: [{
            id: 8,
            tuyen_id: 2,
            thu_tu: 4,
            ten: 'Cổng phụ',
            vi_do: 10.75,
            kinh_do: 106.68,
            gio_du_kien: '07:15',
          }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', {
    method: 'POST',
    body: JSON.stringify(BODY_DIEM_DUNG),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.id, 8);
  assert.equal(kq.body.tuyen_id, 2);
  const lenhChen = cacLenh.find(({ sql }) => /INSERT INTO diem_dung/.test(sql));
  assert.deepEqual(lenhChen.params, [2, 4, 'Cổng phụ', 10.75, 106.68, '07:15', '07:15', '07:15', null, null]);
});

test('POST diem dung tra 409 khi thu tu bi trung trong tuyen', async () => {
  let daChen = false;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE tuyen_id = \$1 AND thu_tu = \$2/.test(sql)) {
        return { rows: [{ id: 9 }] };
      }
      if (/INSERT INTO diem_dung/.test(sql)) daChen = true;
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', {
    method: 'POST',
    body: JSON.stringify(BODY_DIEM_DUNG),
  });

  assert.equal(kq.status, 409);
  assert.equal(daChen, false);
});

test('PUT diem-dung-thu-tu sap xep day du cac diem trong mot giao dich', async () => {
  const capNhatThuTu = [];
  const ketQua = [
    { id: 7, tuyen_id: 2, thu_tu: 1 },
    { id: 5, tuyen_id: 2, thu_tu: 2 },
    { id: 6, tuyen_id: 2, thu_tu: 3 },
  ];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      if (/SELECT id FROM tuyen/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id, thu_tu FROM diem_dung/.test(sql)) {
        return {
          rows: [
            { id: 5, thu_tu: 1 },
            { id: 6, thu_tu: 2 },
            { id: 7, thu_tu: 3 },
          ],
        };
      }
      if (/UPDATE diem_dung SET thu_tu/.test(sql)) {
        capNhatThuTu.push(params);
        return { rows: [] };
      }
      if (/SELECT \* FROM diem_dung/.test(sql)) return { rows: ketQua };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung-thu-tu', {
    method: 'PUT',
    body: JSON.stringify({ danhSachIds: [7, 5, 6] }),
  });

  assert.equal(kq.status, 200);
  assert.deepEqual(kq.body.map((diem) => diem.id), [7, 5, 6]);
  assert.deepEqual(capNhatThuTu.map(([thuTu]) => thuTu), [4, 5, 6, 1, 2, 3]);
  assert.ok(capNhatThuTu.every(([, id, tuyenId]) => tuyenId === 2 && [5, 6, 7].includes(id)));
});

test('PUT diem-dung-thu-tu tu choi danh sach trung lap hoac khong day du', async () => {
  let soLanGiaoDich = 0;
  hienTai.trongGiaoDich = async (callback) => {
    soLanGiaoDich += 1;
    return callback({
      query: async (sql) => {
        if (/SELECT id FROM tuyen/.test(sql)) return { rows: [{ id: 2 }] };
        if (/SELECT id, thu_tu FROM diem_dung/.test(sql)) {
          return { rows: [{ id: 5, thu_tu: 1 }, { id: 6, thu_tu: 2 }] };
        }
        throw new Error(`SQL khong mong doi: ${sql}`);
      },
    });
  };

  const trung = await goi('/api/quan-ly/tuyen/2/diem-dung-thu-tu', {
    method: 'PUT',
    body: JSON.stringify({ danhSachIds: [5, 5] }),
  });
  const khongDayDu = await goi('/api/quan-ly/tuyen/2/diem-dung-thu-tu', {
    method: 'PUT',
    body: JSON.stringify({ danhSachIds: [5] }),
  });

  assert.equal(trung.status, 400);
  assert.equal(khongDayDu.status, 409);
  assert.equal(soLanGiaoDich, 1);
});

// ================= GET /giam-sat =================

test('GET /giam-sat lay vi tri va thoi diem tu cung mot ban ghi GPS moi nhat', async () => {
  let sqlNhan = '';
  hienTai.truyVan = async (sql) => {
    sqlNhan = sql;
    return {
      rows: [{
        id: 1,
        vi_do: 10.1,
        kinh_do: 106.2,
        vi_tri_cap_nhat_luc: '2026-11-17T01:00:00.000Z',
      }],
    };
  };

  const kq = await goi('/api/quan-ly/giam-sat');

  assert.equal(kq.status, 200);
  assert.match(sqlNhan, /LEFT JOIN LATERAL/);
  assert.match(sqlNhan, /ORDER BY\s+thoi_diem DESC,\s*id DESC/i);
  assert.match(sqlNhan, /vt\.vi_do/);
  assert.match(sqlNhan, /vt\.kinh_do/);
  assert.match(sqlNhan, /vt\.thoi_diem AS vi_tri_cap_nhat_luc/);
  assert.doesNotMatch(sqlNhan, /\(SELECT vi_do FROM vi_tri_xe/);
  assert.equal(kq.body[0].vi_do, 10.1);
  assert.equal(kq.body[0].kinh_do, 106.2);
  assert.equal(kq.body[0].vi_tri_cap_nhat_luc, '2026-11-17T01:00:00.000Z');
});

test('GET /giam-sat tra ve null khi chuyen di chua co GPS', async () => {
  hienTai.truyVan = async () => ({
    rows: [{ id: 1, vi_do: null, kinh_do: null, vi_tri_cap_nhat_luc: null }],
  });

  const kq = await goi('/api/quan-ly/giam-sat');

  assert.equal(kq.status, 200);
  assert.equal(kq.body[0].vi_do, null);
  assert.equal(kq.body[0].kinh_do, null);
  assert.equal(kq.body[0].vi_tri_cap_nhat_luc, null);
});

// ================= PHÂN QUYỀN CRUD XE / TÀI XẾ =================

const DS_VAI_TRO_KHONG_PHAI_QUAN_LY = [
  'PHU_HUYNH',
  'TAI_XE',
  'BAO_MAU',
  'UNKNOWN',
];

const DS_ROUTE_CRUD_XE_TAI_XE = [
  ['GET', '/api/quan-ly/xe'],
  ['POST', '/api/quan-ly/xe'],
  ['PUT', '/api/quan-ly/xe/1'],
  ['DELETE', '/api/quan-ly/xe/1'],
  ['GET', '/api/quan-ly/tai-xe'],
  ['POST', '/api/quan-ly/tai-xe'],
  ['PUT', '/api/quan-ly/tai-xe/1'],
  ['DELETE', '/api/quan-ly/tai-xe/1'],
  ['PATCH', '/api/quan-ly/tai-xe/1/mo-khoa'],
  ['PATCH', '/api/quan-ly/bao-mau/1/mo-khoa'],
];

test('CRUD xe/tai-xe tu choi vai tro khong phai QUAN_LY ma khong goi DB', async () => {
  let soLanTruyVan = 0;
  let soLanGiaoDich = 0;
  hienTai.truyVan = async () => {
    soLanTruyVan += 1;
    return { rows: [] };
  };
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    throw new Error('khong duoc mo giao dich');
  };

  for (const vaiTro of DS_VAI_TRO_KHONG_PHAI_QUAN_LY) {
    const token = jwt.sign(
      {
        id: 1,
        vaiTro,
        authVersion: 0,
        sid: '11111111-1111-4111-8111-111111111111',
      },
      process.env.JWT_SECRET,
      { expiresIn: '1h' }
    );
    for (const [method, duongDan] of DS_ROUTE_CRUD_XE_TAI_XE) {
      const kq = await goi(duongDan, {
        method,
        headers: { Authorization: `Bearer ${token}` },
      });
      assert.equal(kq.status, 403, `${vaiTro} ${method} ${duongDan}`);
    }
  }

  assert.equal(soLanTruyVan, 0);
  assert.equal(soLanGiaoDich, 0);
});

test('CRUD xe/tai-xe khong co token tra 401 ma khong goi DB', async () => {
  let soLanTruyVan = 0;
  let soLanGiaoDich = 0;
  hienTai.truyVan = async () => {
    soLanTruyVan += 1;
    return { rows: [] };
  };
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    throw new Error('khong duoc mo giao dich');
  };

  for (const [method, duongDan] of DS_ROUTE_CRUD_XE_TAI_XE) {
    const kq = await goi(duongDan, {
      method,
      headers: { Authorization: '' },
    });
    assert.equal(kq.status, 401, `${method} ${duongDan}`);
  }

  assert.equal(soLanTruyVan, 0);
  assert.equal(soLanGiaoDich, 0);
});

test('GET /tai-xe tra ve trang thai dang hoat dong', async () => {
  let daGoi;
  hienTai.truyVan = async (sql) => {
    daGoi = sql;
    return { rows: [{ id: 1, dang_hoat_dong: false }] };
  };

  const kq = await goi('/api/quan-ly/tai-xe');

  assert.equal(kq.status, 200);
  assert.equal(kq.body[0].dang_hoat_dong, false);
  assert.match(daGoi, /nd\.dang_hoat_dong/);
});

test('GET /lop tra ve lop kem truong de admin chon', async () => {
  let daGoi;
  hienTai.truyVan = async (sql) => {
    daGoi = sql;
    return { rows: [{ id: 3, ten_lop: '10A1', ten_truong: 'THPT A' }] };
  };

  const kq = await goi('/api/quan-ly/lop');

  assert.equal(kq.status, 200);
  assert.equal(kq.body[0].ten_lop, '10A1');
  assert.match(daGoi, /FROM lop l/);
  assert.match(daGoi, /JOIN truong tr/);
  assert.match(daGoi, /ORDER BY tr\.ten ASC, l\.ten_lop ASC/);
});

// ================= DELETE TUYEN =================

function cauHinhXoaTuyen({ coChuyenDi, coDangKy, coTuyen = true }) {
  const cacLenh = [];
  let soLanGiaoDich = 0;
  let soLanTruyVan = 0;

  hienTai.truyVan = async (sql, params) => {
    soLanTruyVan += 1;
    cacLenh.push({ sql, params, qua: 'truyVan' });
    return { rows: [] };
  };

  hienTai.trongGiaoDich = async (callback) => {
    soLanGiaoDich += 1;
    return callback({
      query: async (sql, params) => {
        cacLenh.push({ sql, params, qua: 'giaoDich' });

        if (/SELECT id FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
          return { rows: coTuyen ? [{ id: 2 }] : [] };
        }
        if (/EXISTS\(SELECT 1 FROM chuyen_di/.test(sql)) {
          return {
            rows: [{
              co_chuyen_di: coChuyenDi,
              co_dang_ky: coDangKy,
            }],
          };
        }
        if (/DELETE FROM diem_dung/.test(sql)) return { rows: [] };
        if (/DELETE FROM tuyen/.test(sql)) return { rows: [] };
        throw new Error(`SQL khong mong doi: ${sql}`);
      },
    });
  };

  return {
    cacLenh,
    laySoLanGiaoDich: () => soLanGiaoDich,
    laySoLanTruyVan: () => soLanTruyVan,
  };
}

test('DELETE tuyen co chuyen di tra 409 va khong xoa diem dung', async () => {
  const theoDoi = cauHinhXoaTuyen({
    coChuyenDi: true,
    coDangKy: false,
  });

  const kq = await goi('/api/quan-ly/tuyen/2', { method: 'DELETE' });

  assert.equal(kq.status, 409);
  assert.equal(theoDoi.laySoLanGiaoDich(), 1);
  assert.equal(theoDoi.laySoLanTruyVan(), 0);
  assert.ok(
    !theoDoi.cacLenh.some(({ sql }) => /DELETE FROM diem_dung/.test(sql)),
    'khong duoc xoa diem dung khi tuyen con chuyen di'
  );
  assert.ok(
    !theoDoi.cacLenh.some(({ sql }) => /DELETE FROM tuyen/.test(sql)),
    'khong duoc xoa tuyen khi tuyen con chuyen di'
  );
  assert.match(kq.body.loi, /chuyến đi|đăng ký/);
});

test('DELETE tuyen co hoc sinh dang ky tra 409 va khong xoa diem dung', async () => {
  const theoDoi = cauHinhXoaTuyen({
    coChuyenDi: false,
    coDangKy: true,
  });

  const kq = await goi('/api/quan-ly/tuyen/2', { method: 'DELETE' });

  assert.equal(kq.status, 409);
  assert.equal(theoDoi.laySoLanGiaoDich(), 1);
  assert.equal(theoDoi.laySoLanTruyVan(), 0);
  assert.ok(
    !theoDoi.cacLenh.some(({ sql }) => /DELETE FROM diem_dung/.test(sql)),
    'khong duoc xoa diem dung khi tuyen con dang ky'
  );
  assert.ok(
    !theoDoi.cacLenh.some(({ sql }) => /DELETE FROM tuyen/.test(sql)),
    'khong duoc xoa tuyen khi tuyen con dang ky'
  );
  assert.match(kq.body.loi, /chuyến đi|đăng ký/);
});

test('DELETE tuyen khong ton tai tra 404 va khong xoa du lieu', async () => {
  const theoDoi = cauHinhXoaTuyen({
    coChuyenDi: false,
    coDangKy: false,
    coTuyen: false,
  });

  const kq = await goi('/api/quan-ly/tuyen/99', { method: 'DELETE' });

  assert.equal(kq.status, 404);
  assert.equal(theoDoi.laySoLanGiaoDich(), 1);
  assert.equal(theoDoi.laySoLanTruyVan(), 0);
  assert.ok(
    !theoDoi.cacLenh.some(({ sql }) => /DELETE FROM diem_dung/.test(sql)),
    'khong duoc xoa diem dung khi tuyen khong ton tai'
  );
  assert.ok(
    !theoDoi.cacLenh.some(({ sql }) => /DELETE FROM tuyen/.test(sql)),
    'khong duoc xoa tuyen khi tuyen khong ton tai'
  );
});

test('DELETE tuyen khong co tham chieu xoa diem dung va tuyen trong cung giao dich', async () => {
  const theoDoi = cauHinhXoaTuyen({
    coChuyenDi: false,
    coDangKy: false,
  });

  const kq = await goi('/api/quan-ly/tuyen/2', { method: 'DELETE' });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.thongBao, 'Đã xóa tuyến');
  assert.equal(theoDoi.laySoLanGiaoDich(), 1);
  assert.equal(theoDoi.laySoLanTruyVan(), 0);

  const viTriXoaDiemDung = theoDoi.cacLenh.findIndex(({ sql }) =>
    /DELETE FROM diem_dung/.test(sql)
  );
  const viTriXoaTuyen = theoDoi.cacLenh.findIndex(({ sql }) =>
    /DELETE FROM tuyen/.test(sql)
  );

  assert.ok(viTriXoaDiemDung >= 0, 'phai xoa diem dung');
  assert.ok(viTriXoaTuyen >= 0, 'phai xoa tuyen');
  assert.ok(
    viTriXoaDiemDung < viTriXoaTuyen,
    'phai xoa diem dung truoc tuyen'
  );
});

test('DELETE /dang-ky-tuyen xoa theo hoc sinh, tuyen va chieu', async () => {
  let daGoi;
  hienTai.truyVan = async (sql, params) => {
    daGoi = { sql, params };
    return { rows: [{ hoc_sinh_id: 7 }] };
  };

  for (const chieu of ['TRA_CHIEU', 'DON']) {
    const kq = await goi(`/api/quan-ly/dang-ky-tuyen/7/2/${chieu}`, {
      method: 'DELETE',
    });

    assert.equal(kq.status, 200);
    assert.deepEqual(daGoi.params, [7, 2, chieu]);
    assert.match(daGoi.sql, /DELETE FROM dang_ky_tuyen/);
    assert.match(
      daGoi.sql,
      /WHERE hoc_sinh_id = \$1 AND tuyen_id = \$2 AND chieu = \$3/,
    );
  }
});

test('DELETE /dang-ky-tuyen tu choi khoa khong hop le truoc khi truy van', async () => {
  let soLanGoiDb = 0;
  hienTai.truyVan = async () => {
    soLanGoiDb += 1;
    return { rows: [] };
  };

  const dsDuongDanSai = [
    '/api/quan-ly/dang-ky-tuyen/0/2/DON_SANG',
    '/api/quan-ly/dang-ky-tuyen/7/2147483648/DON_SANG',
    '/api/quan-ly/dang-ky-tuyen/7/2/SAI',
  ];

  for (const duongDan of dsDuongDanSai) {
    const kq = await goi(duongDan, { method: 'DELETE' });
    assert.equal(kq.status, 400, duongDan);
  }
  assert.equal(soLanGoiDb, 0);
});

test('DELETE /tuyen/:id/diem-dung xóa điểm dừng rồi đánh lại thứ tự còn lại', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) =>
    callback({
      query: async (sql, params) => {
        cacLenh.push({ sql, params });
        if (/FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
        if (/DELETE FROM diem_dung/.test(sql)) return { rows: [{ id: 5 }] };
        if (/SELECT id, thu_tu FROM diem_dung/.test(sql)) {
          return { rows: [{ id: 6, thu_tu: 2 }, { id: 7, thu_tu: 3 }] };
        }
        return { rows: [] };
      },
    });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/5', { method: 'DELETE' });

  assert.equal(kq.status, 200);
  assert.deepEqual(cacLenh[1].params, [5, 2]);
  assert.match(cacLenh[1].sql, /DELETE FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/);
  assert.deepEqual(cacLenh[2].params, [2]);
  const capNhat = cacLenh.filter(({ sql }) => /UPDATE diem_dung SET thu_tu/.test(sql));
  assert.equal(capNhat.length, 4);
  assert.deepEqual(
    capNhat.map(({ params }) => params),
    [[4, 6, 2], [5, 7, 2], [1, 6, 2], [2, 7, 2]],
  );
});

test('DELETE /tuyen/:id/diem-dung tra 404 khi điểm dừng không thuộc tuyến', async () => {
  hienTai.trongGiaoDich = async (callback) =>
    callback({
      query: async (sql) => {
        if (/FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
        if (/DELETE FROM diem_dung/.test(sql)) return { rows: [] };
        return { rows: [] };
      },
    });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/9', { method: 'DELETE' });
  assert.equal(kq.status, 404);
});

test('DELETE /tuyen/:id/diem-dung tra 409 khi điểm dừng còn đăng ký', async () => {
  hienTai.trongGiaoDich = async (callback) =>
    callback({
      query: async (sql) => {
        if (/FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
        if (/DELETE FROM diem_dung/.test(sql)) {
          const loi = new Error('violates foreign key constraint');
          loi.code = '23503';
          throw loi;
        }
        return { rows: [] };
      },
    });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/5', { method: 'DELETE' });
  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /dang duoc dang ky/i);
});

test('DELETE /tuyen/:id/diem-dung tu choi id khong hop le truoc khi truy van', async () => {
  let soLanGoiDb = 0;
  hienTai.trongGiaoDich = async (callback) => {
    soLanGoiDb += 1;
    return callback({ query: async () => ({ rows: [] }) });
  };

  for (const duongDan of [
    '/api/quan-ly/tuyen/0/diem-dung/5',
    '/api/quan-ly/tuyen/2/diem-dung/0',
    '/api/quan-ly/tuyen/abc/diem-dung/5',
  ]) {
    const kq = await goi(duongDan, { method: 'DELETE' });
    assert.equal(kq.status, 400, duongDan);
  }
  assert.equal(soLanGoiDb, 0);
});

// ================= TẠO TÀI XẾ / VÔ HIỆU HÓA / ĐĂNG KÝ TUYẾN =================

test('POST /tai-xe tu choi thieu hoac mat khau qua ngan truoc khi mo giao dich', async () => {
  let soLanGiaoDich = 0;
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    throw new Error('khong duoc mo giao dich');
  };

  for (const body of [
    { email: 'tx@example.com', hoTen: 'Tài Xế', soGplx: 'GPLX1' },
    { email: 'tx@example.com', matKhau: '123456', hoTen: 'Tài Xế', soGplx: 'GPLX1' },
    { email: 'tx@example.com', matKhau: '', hoTen: 'Tài Xế', soGplx: 'GPLX1' },
  ]) {
    const kq = await goi('/api/quan-ly/tai-xe', {
      method: 'POST',
      body: JSON.stringify(body),
    });
    assert.equal(kq.status, 400);
  }
  assert.equal(soLanGiaoDich, 0);
});

test('POST /tai-xe voi mat khau hop le tao tai khoan va ho so trong cung giao dich', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        return { rows: [{ id: 11, email: 'tx@example.com', ho_ten: 'Tài Xế', sdt: '0909' }] };
      }
      if (/INSERT INTO tai_xe\s*\(/.test(sql)) {
        return { rows: [{ id: 3, nguoi_dung_id: 11, so_gplx: 'GPLX1', han_gplx: null }] };
      }
      if (/INSERT INTO tai_xe_gplx_lich_su/.test(sql)) return { rows: [] };
      if (/INSERT INTO tai_xe_ho_so_truong_nguon/.test(sql)) return { rows: [] };
      if (/INSERT INTO tai_xe_ho_so_audit/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe', {
    method: 'POST',
    body: JSON.stringify({
      email: 'tx@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Tài Xế',
      sdt: '0909',
      soGplx: 'GPLX1',
    }),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.id, 3);
  assert.equal(kq.body.nguoi_dung_id, 11);
  assert.equal(cacLenh.length, 6);
  assert.ok(cacLenh.some(({ sql }) => /INSERT INTO tai_xe_gplx_lich_su/.test(sql)));
  assert.ok(cacLenh.some(({ sql }) => /INSERT INTO tai_xe_ho_so_truong_nguon/.test(sql)));
  assert.ok(cacLenh.some(({ sql }) => /INSERT INTO tai_xe_ho_so_audit/.test(sql)));
  assert.notEqual(cacLenh[0].params[1], '123456');
});

test('PUT /tai-xe/:id sửa thông tin và ép kiểu danh sách trường audit', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT tx\.\*, nd\.ho_ten, nd\.sdt/.test(sql)) {
        return {
          rows: [{
            id: 3,
            nguoi_dung_id: 11,
            ho_ten: 'Tài Xế',
            sdt: '0901000001',
            so_gplx: 'GPLX1',
            han_gplx: '2999-12-31',
            hang_gplx: 'D2',
            ngay_cap_gplx: '2020-01-01',
            ma_cccd: null,
            ngay_cap_cccd: null,
            han_cccd: null,
            ngay_sinh: null,
            que_quan: null,
            dia_chi_thuong_tru: null,
            nguoi_lien_he_khan_cap: null,
            sdt_lien_he_khan_cap: null,
            trang_thai_gplx: 'CHO_XAC_MINH',
            trang_thai_ho_so: 'DRAFT',
          }],
        };
      }
      if (/UPDATE tai_xe/.test(sql)) {
        return {
          rows: [{
            id: 3,
            nguoi_dung_id: 11,
            trang_thai_gplx: 'CHO_XAC_MINH',
          }],
        };
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/3', {
    method: 'PUT',
    body: JSON.stringify({
      hoTen: 'Tài Xế',
      sdt: '0901000002',
      soGplx: 'GPLX1',
      hanGplx: '2999-12-31',
      hangGplx: 'D2',
      ngayCapGplx: '2020-01-01',
    }),
  });

  assert.equal(kq.status, 200);
  const audit = cacLenh.find(({ sql }) =>
    /INSERT INTO tai_xe_ho_so_audit/.test(sql));
  assert.ok(audit);
  assert.match(audit.sql, /to_jsonb\(\$2::text\[\]\)/);
});

test('POST /tai-xe/:id/xac-minh-gplx ghi trạng thái và lịch sử khi GPLX hợp lệ', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      cacLenh.push(sql);
      if (/SELECT \* FROM tai_xe WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return {
          rows: [{
            id: 3,
            so_gplx: 'GPLX1',
            hang_gplx: 'D2',
            ngay_cap_gplx: '2020-01-01',
            han_gplx: '2999-12-31',
          }],
        };
      }
      if (/UPDATE tai_xe/.test(sql)) {
        return {
          rows: [{
            id: 3,
            trang_thai_gplx: 'DAT',
            gplx_xac_minh_luc: '2026-01-01T00:00:00.000Z',
            gplx_ly_do_tu_choi: null,
          }],
        };
      }
      if (/INSERT INTO tai_xe_gplx_lich_su/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/3/xac-minh-gplx', {
    method: 'POST',
    body: JSON.stringify({ trangThai: 'DAT', ghiChu: 'Đã kiểm tra GPLX gốc.' }),
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.trang_thai_gplx, 'DAT');
  assert.ok(cacLenh.some((sql) => /UPDATE tai_xe/.test(sql)));
  assert.ok(cacLenh.some((sql) => /INSERT INTO tai_xe_gplx_lich_su/.test(sql)));
});

test('POST /tai-xe/:id/xac-minh-gplx ép kiểu tham số PostgreSQL rõ ràng', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      cacLenh.push(sql);
      if (/SELECT \* FROM tai_xe WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return {
          rows: [{
            id: 3,
            so_gplx: 'GPLX1',
            hang_gplx: 'D2',
            ngay_cap_gplx: '2020-01-01',
            han_gplx: '2999-12-31',
          }],
        };
      }
      if (/UPDATE tai_xe/.test(sql)) {
        return {
          rows: [{
            id: 3,
            trang_thai_gplx: 'TU_CHOI',
            gplx_xac_minh_luc: '2026-01-01T00:00:00.000Z',
            gplx_ly_do_tu_choi: 'GPLX không còn hợp lệ.',
          }],
        };
      }
      if (/INSERT INTO tai_xe_gplx_lich_su/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/3/xac-minh-gplx', {
    method: 'POST',
    body: JSON.stringify({
      trangThai: 'TU_CHOI',
      ghiChu: 'GPLX không còn hợp lệ.',
    }),
  });

  assert.equal(kq.status, 200);
  const updateSql = cacLenh.find((sql) => /UPDATE tai_xe/.test(sql));
  assert.match(updateSql, /trang_thai_gplx = \$1::varchar/);
  assert.match(updateSql, /\$1::text = 'DAT'/);
});

test('POST /tai-xe/:id/xac-minh-gplx chặn xác minh đạt khi thiếu GPLX hợp lệ', async () => {
  let soLanCapNhat = 0;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT \* FROM tai_xe WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return {
          rows: [{
            id: 3,
            so_gplx: 'GPLX1',
            hang_gplx: 'D2',
            ngay_cap_gplx: '2020-01-01',
            han_gplx: null,
          }],
        };
      }
      if (/UPDATE tai_xe/.test(sql)) soLanCapNhat += 1;
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/3/xac-minh-gplx', {
    method: 'POST',
    body: JSON.stringify({ trangThai: 'DAT', ghiChu: 'Đã kiểm tra GPLX gốc.' }),
  });

  assert.equal(kq.status, 409);
  assert.equal(soLanCapNhat, 0);
});

test('DELETE /tai-xe vo hieu hoa tai khoan thay vi xoa cung du lieu lich su', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT nguoi_dung_id FROM tai_xe/.test(sql)) {
        return { rows: [{ nguoi_dung_id: 11 }] };
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/3', { method: 'DELETE' });

  assert.equal(kq.status, 200);
  assert.ok(
    cacLenh.some(({ sql }) =>
      /UPDATE nguoi_dung[\s\S]*dang_hoat_dong = FALSE[\s\S]*auth_version = auth_version \+ CASE/.test(sql),
    ),
  );
  assert.ok(!cacLenh.some(({ sql }) => /DELETE FROM tai_xe|DELETE FROM nguoi_dung/.test(sql)));
});

test('PATCH mo-khoa cap nhat tai khoan theo nguoi_dung.id va chi vai tro nhan su/phu huynh', async () => {
  const cacLenh = [];
  const vaiTro = ['TAI_XE', 'BAO_MAU', 'PHU_HUYNH'];
  const rolesById = new Map([[11, vaiTro[0]], [30, vaiTro[1]], [40, vaiTro[2]]]);
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT nd\.vai_tro, tx\.trang_thai_ho_so/.test(sql)) {
        return {
          rows: [{
            vai_tro: rolesById.get(params[0]),
            trang_thai_ho_so: rolesById.get(params[0]) === 'TAI_XE' ? 'ACTIVE' : null,
          }],
        };
      }
      return {
        rows: [{
          id: params[0],
          email: `${params[0]}@example.com`,
          ho_ten: 'Tài khoản thử nghiệm',
          vai_tro: rolesById.get(params[0]),
          dang_hoat_dong: true,
        }],
      };
    },
  });

  for (const id of [11, 30, 40]) {
    const kq = await goi(`/api/quan-ly/tai-khoan/${id}/mo-khoa`, {
      method: 'PATCH',
    });
    assert.equal(kq.status, 200);
    assert.equal(kq.body.taiKhoan.id, id);
    assert.equal(kq.body.taiKhoan.dang_hoat_dong, true);
    assert.equal(kq.body.thongBao, 'Đã mở khóa tài khoản.');
  }

  assert.deepEqual(
    cacLenh.filter(({ sql }) => /UPDATE nguoi_dung/.test(sql))
      .map(({ params }) => params),
    [[11], [30], [40]],
  );
  assert.ok(cacLenh.every(({ sql }) =>
    /SELECT nd\.vai_tro, tx\.trang_thai_ho_so/.test(sql) ||
      /UPDATE nguoi_dung[\s\S]*dang_hoat_dong = TRUE[\s\S]*vai_tro IN \('TAI_XE', 'BAO_MAU', 'PHU_HUYNH'\)/.test(sql),
  ));
});

test('PATCH mo-khoa tu choi id sai, tai khoan khong ton tai va nguoi khong co quyen', async () => {
  let soLanGoiDb = 0;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async () => {
      soLanGoiDb += 1;
      return { rows: [] };
    },
  });

  const idSai = await goi('/api/quan-ly/tai-khoan/0/mo-khoa', {
    method: 'PATCH',
  });
  const khongTonTai = await goi('/api/quan-ly/tai-khoan/55/mo-khoa', {
    method: 'PATCH',
  });
  const tokenTaiXe = jwt.sign(
    {
      id: 9,
      vaiTro: 'TAI_XE',
      authVersion: 0,
      sid: '11111111-1111-4111-8111-111111111111',
    },
    process.env.JWT_SECRET,
    { expiresIn: '1h' },
  );
  const khongCoQuyen = await goi('/api/quan-ly/tai-khoan/11/mo-khoa', {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${tokenTaiXe}` },
  });

  assert.equal(idSai.status, 400);
  assert.equal(idSai.body.maLoi, 'DU_LIEU_KHONG_HOP_LE');
  assert.equal(khongTonTai.status, 404);
  assert.equal(khongTonTai.body.maLoi, 'KHONG_TIM_THAY_TAI_KHOAN');
  assert.equal(khongCoQuyen.status, 403);
  assert.equal(khongCoQuyen.body.maLoi, 'KHONG_CO_QUYEN');
  assert.equal(soLanGoiDb, 2);
});

test('PATCH mo-khoa chặn tài xế chưa được duyệt ở cả hai endpoint', async () => {
  const statements = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      statements.push(sql);
      if (/SELECT (?:nd\.vai_tro, tx\.trang_thai_ho_so|trang_thai_ho_so FROM tai_xe)/.test(sql)) {
        return {
          rows: [{
            vai_tro: 'TAI_XE',
            trang_thai_ho_so: 'DRAFT',
          }],
        };
      }
      return { rows: [] };
    },
  });

  const byProfile = await goi('/api/quan-ly/tai-xe/3/mo-khoa', {
    method: 'PATCH',
  });
  const byAccount = await goi('/api/quan-ly/tai-khoan/11/mo-khoa', {
    method: 'PATCH',
  });

  assert.equal(byProfile.status, 409);
  assert.equal(byAccount.status, 409);
  assert.equal(statements.filter((sql) => /UPDATE nguoi_dung/.test(sql)).length, 0);
});

test('PATCH mo-khoa theo ID ho so tai xe va bao mau, khong phu thuoc nguoi_dung_id tu client', async () => {
  const daGoi = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      daGoi.push({ sql, params });
      if (/SELECT trang_thai_ho_so FROM tai_xe/.test(sql)) {
        return { rows: [{ trang_thai_ho_so: 'ACTIVE' }] };
      }
      const taiXe = sql.includes('FROM tai_xe');
      return {
        rows: [{
          id: taiXe ? 11 : 30,
          email: taiXe ? 'driver@example.com' : 'caregiver@example.com',
          ho_ten: 'Tài khoản thử nghiệm',
          vai_tro: taiXe ? 'TAI_XE' : 'BAO_MAU',
          dang_hoat_dong: true,
        }],
      };
    },
  });

  for (const [path, profileId, table, role, accountId] of [
    ['/api/quan-ly/tai-xe/3/mo-khoa', 3, 'tai_xe', 'TAI_XE', 11],
    ['/api/quan-ly/bao-mau/5/mo-khoa', 5, 'bao_mau', 'BAO_MAU', 30],
  ]) {
    const kq = await goi(path, { method: 'PATCH' });

    assert.equal(kq.status, 200);
    assert.equal(kq.body.taiKhoan.id, accountId);
    assert.equal(kq.body.taiKhoan.vai_tro, role);
    const update = daGoi.findLast(({ sql }) => /UPDATE nguoi_dung/.test(sql));
    assert.equal(update.params[0], profileId);
    assert.equal(update.params[1], role);
    assert.match(update.sql, new RegExp(`FROM ${table}`));
    assert.match(update.sql, /auth_version = auth_version \+ CASE/);
  }

  let soLanTruyVan = 0;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async () => {
      soLanTruyVan += 1;
      return { rows: [] };
    },
  });
  const idSai = await goi('/api/quan-ly/tai-xe/0/mo-khoa', {
    method: 'PATCH',
  });
  const hoSoKhongTonTai = await goi('/api/quan-ly/bao-mau/99/mo-khoa', {
    method: 'PATCH',
  });

  assert.equal(idSai.status, 400);
  assert.equal(hoSoKhongTonTai.status, 404);
  assert.equal(soLanTruyVan, 1);
});

test('PATCH dat-lai-mat-khau tao mat khau tam, tang auth_version va giu trang thai tai khoan', async () => {
  const lenh = [];
  hienTai.truyVan = async (sql, params) => {
    lenh.push({ sql, params });
    return {
      rows: [{
        id: params[1],
        email: 'locked@example.com',
        vai_tro: 'TAI_XE',
        dang_hoat_dong: false,
        auth_version: 8,
      }],
    };
  };

  const kq = await goi('/api/quan-ly/tai-khoan/11/dat-lai-mat-khau', {
    method: 'PATCH',
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.taiKhoan.id, 11);
  assert.equal(kq.body.taiKhoan.dang_hoat_dong, false);
  assert.match(kq.body.matKhauTam, /^[A-Za-z0-9_-]{24}$/);
  assert.equal(lenh.length, 1);
  assert.equal(lenh[0].params[1], 11);
  assert.equal(await bcrypt.compare(kq.body.matKhauTam, lenh[0].params[0]), true);
  assert.doesNotMatch(lenh[0].sql, /dang_hoat_dong\s*=/);
  assert.match(lenh[0].sql, /auth_version\s*=\s*auth_version\s*\+\s*1/);
  assert.match(lenh[0].sql, /UPDATE phien_dang_nhap/);
  assert.match(lenh[0].sql, /ly_do_thu_hoi = 'ADMIN_DAT_LAI_MAT_KHAU'/);
  assert.match(lenh[0].sql, /INSERT INTO su_kien_bao_mat/);
  assert.ok(!lenh[0].params.includes(kq.body.matKhauTam));
  assert.deepEqual(socketCalls.revokedUserIds, [11]);
});

test('PATCH dat-lai-mat-khau tu choi vai tro quan ly va ID khong hop le', async () => {
  let soLanGoiDb = 0;
  let sqlDatLai;
  hienTai.truyVan = async (sql) => {
    soLanGoiDb += 1;
    sqlDatLai = sql;
    return { rows: [] };
  };

  const idSai = await goi('/api/quan-ly/tai-khoan/0/dat-lai-mat-khau', {
    method: 'PATCH',
  });
  const quanLy = await goi('/api/quan-ly/tai-khoan/1/dat-lai-mat-khau', {
    method: 'PATCH',
  });

  assert.equal(idSai.status, 400);
  assert.equal(idSai.body.maLoi, 'DU_LIEU_KHONG_HOP_LE');
  assert.equal(quanLy.status, 404);
  assert.equal(quanLy.body.maLoi, 'KHONG_TIM_THAY_TAI_KHOAN');
  assert.equal(soLanGoiDb, 1);
  assert.match(sqlDatLai, /vai_tro IN \('TAI_XE', 'BAO_MAU', 'PHU_HUYNH'\)/);
});

test('POST /dang-ky-tuyen tu choi diem dung khong thuoc tuyen truoc khi upsert', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT 1 FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
    method: 'POST',
    body: JSON.stringify({
      hocSinhId: 7,
      tuyenId: 2,
      diemDungId: 99,
      chieu: 'DON_SANG',
    }),
  });

  assert.equal(kq.status, 400);
  assert.match(kq.body.loi, /không thuộc tuyến/);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO dang_ky_tuyen/.test(sql)));
});

test('POST /dang-ky-tuyen upsert sau khi xac nhan diem dung thuoc tuyen', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT 1 FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (/INSERT INTO dang_ky_tuyen/.test(sql)) {
        return {
          rows: [{ hoc_sinh_id: 7, tuyen_id: 2, diem_dung_id: 10, chieu: 'DON_SANG' }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
    method: 'POST',
    body: JSON.stringify({
      hocSinhId: 7,
      tuyenId: 2,
      diemDungId: 10,
      chieu: 'DON_SANG',
    }),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.diem_dung_id, 10);
  assert.deepEqual(cacLenh[0].params, [10, 2]);
  assert.deepEqual(cacLenh[1].params, [7, 2, 10, 'DON_SANG']);
});

test('PATCH /bao-nghi/:id/chap-nhan danh dau ro rang de mo khoa ket thuc chuyen', async () => {
  const rows = taoBangBaoNghiGiaLap([
    {
      id: 5,
      hoc_sinh_id: 7,
      ngay: '2026-12-13',
      da_chap_nhan: false,
      trang_thai: 'PENDING',
    },
  ]);

  const kq = await goi('/api/quan-ly/bao-nghi/5/chap-nhan', { method: 'PATCH' });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.da_chap_nhan, true);
  assert.equal(kq.body.trang_thai, 'APPROVED');
  assert.equal(rows[0].da_chap_nhan, true);
  assert.equal(rows[0].trang_thai, 'APPROVED');
});

function taoBangBaoNghiGiaLap(
  banDau,
  { parents = [], pushDisabled = false } = {},
) {
  const rows = banDau.map((r) => ({ ...r }));
  rows.notifications = [];
  rows.outbox = [];
  const xuLy = async (sql, params = []) => {
    if (/FROM bao_nghi bn/.test(sql) && /FOR UPDATE/.test(sql)) {
      const row = rows.find((r) => String(r.id) === String(params[0]));
      return { rows: row ? [{ ...row }] : [] };
    }
    if (/FROM phu_huynh_hoc_sinh/.test(sql)) return { rows: parents };
    if (/SELECT ho_ten FROM hoc_sinh/.test(sql)) return { rows: [] };
    if (/SELECT 1 FROM thong_bao_cai_dat/.test(sql)) {
      return { rows: pushDisabled ? [{ '?column?': 1 }] : [] };
    }
    if (/INSERT INTO thong_bao \(/.test(sql)) {
      rows.notifications.push({ params });
      return { rows: [{ id: rows.notifications.length }] };
    }
    if (/INSERT INTO thong_bao_outbox/.test(sql)) {
      rows.outbox.push({ params });
      return { rows: [{ id: rows.outbox.length }] };
    }
    if (/UPDATE bao_nghi\s+SET da_chap_nhan = \$1/.test(sql)) {
      const row = rows.find((r) => String(r.id) === String(params[params.length - 1]));
      if (!row) return { rows: [] };
      row.da_chap_nhan = params[0];
      row.duyet_boi = params[params.length - 2];
      if (/trang_thai\s*=\s*\$2/.test(sql)) {
        row.trang_thai = params[1];
      }
      return { rows: [{ ...row }] };
    }
    if (/UPDATE bao_nghi\s+SET da_chap_nhan = TRUE/.test(sql)) {
      const row = rows.find((r) => String(r.id) === String(params[params.length - 1]));
      if (!row) return { rows: [] };
      row.da_chap_nhan = true;
      row.duyet_boi = params[0];
      if (/trang_thai = 'APPROVED'/.test(sql)) row.trang_thai = 'APPROVED';
      return { rows: [{ ...row }] };
    }
    throw new Error(`SQL khong mong doi: ${sql}`);
  };
  hienTai.truyVan = xuLy;
  hienTai.trongGiaoDich = async (callback) => callback({ query: xuLy });
  return rows;
}

test('PATCH /bao-nghi/:id/duyet từ chối lưu REJECTED và không cho chấp nhận lại', async () => {
  const rows = taoBangBaoNghiGiaLap([
    {
      id: 8,
      hoc_sinh_id: 7,
      ngay: '2026-12-20',
      ly_do: 'Ốm',
      da_chap_nhan: false,
      trang_thai: 'PENDING',
    },
  ]);

  const tuChoi = await goi('/api/quan-ly/bao-nghi/8/duyet', {
    method: 'PATCH',
    body: JSON.stringify({ daChapNhan: false }),
  });
  assert.equal(tuChoi.status, 200);
  assert.equal(tuChoi.body.da_chap_nhan, false);
  assert.equal(tuChoi.body.trang_thai, 'REJECTED');
  assert.equal(rows[0].trang_thai, 'REJECTED');

  const chapNhanLai = await goi('/api/quan-ly/bao-nghi/8/duyet', {
    method: 'PATCH',
    body: JSON.stringify({ daChapNhan: true }),
  });
  assert.equal(chapNhanLai.status, 409);
  assert.equal(rows[0].da_chap_nhan, false);
  assert.equal(rows[0].trang_thai, 'REJECTED');
});

test('tắt push báo nghỉ vẫn lưu lịch sử thông báo cho phụ huynh', async () => {
  const rows = taoBangBaoNghiGiaLap(
    [{
      id: 9,
      hoc_sinh_id: 7,
      ngay: '2026-12-20',
      ly_do: 'Ốm',
      da_chap_nhan: false,
      trang_thai: 'PENDING',
    }],
    { parents: [{ phu_huynh_id: 31 }], pushDisabled: true },
  );

  const response = await goi('/api/quan-ly/bao-nghi/9/duyet', {
    method: 'PATCH',
    body: JSON.stringify({ daChapNhan: false }),
  });

  assert.equal(response.status, 200);
  assert.equal(rows.notifications.length, 1);
  assert.equal(rows.notifications[0].params[0], 31);
  assert.equal(rows.outbox.length, 0);
});

test('PATCH /bao-nghi/:id/chap-nhan không thể chấp nhận đơn đã bị từ chối', async () => {
  const rows = taoBangBaoNghiGiaLap([
    {
      id: 8,
      hoc_sinh_id: 7,
      ngay: '2026-12-20',
      ly_do: 'Ốm',
      da_chap_nhan: false,
      trang_thai: 'REJECTED',
    },
  ]);

  const kq = await goi('/api/quan-ly/bao-nghi/8/chap-nhan', { method: 'PATCH' });

  assert.equal(kq.status, 409);
  assert.equal(rows[0].da_chap_nhan, false);
  assert.equal(rows[0].trang_thai, 'REJECTED');
});

// ================= PHÂN CÔNG NHÂN SỰ ĐANG HOẠT ĐỘNG =================

function batMoiTruongDemoTrongTest() {
  const keys = [
    'NODE_ENV',
    'BUSCARE_DEMO_SWITCH_ALLOWED',
    'BUSCARE_DEPLOYMENT_ENV',
    'BUSCARE_DEMO_DATABASE_HOST',
    'DATABASE_URL',
  ];
  const previous = Object.fromEntries(keys.map((key) => [key, process.env[key]]));
  process.env.NODE_ENV = 'development';
  process.env.BUSCARE_DEMO_SWITCH_ALLOWED = 'true';
  process.env.BUSCARE_DEPLOYMENT_ENV = 'demo';
  process.env.BUSCARE_DEMO_DATABASE_HOST = '127.0.0.1';
  process.env.DATABASE_URL = 'postgres://demo@127.0.0.1:5433/buscare_demo';
  return () => {
    for (const [key, value] of Object.entries(previous)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  };
}

test('GET chế độ demo trả trạng thái từ database demo', async () => {
  const restore = batMoiTruongDemoTrongTest();
  hienTai.truyVan = async (sql) => {
    assert.match(sql, /FROM buscare_demo_config/);
    return { rows: [{ che_do_demo: true }] };
  };

  try {
    const result = await goi('/api/quan-ly/demo-mode');
    assert.equal(result.status, 200);
    assert.deepEqual(result.body, { duocPhep: true, cheDoDemo: true });
  } finally {
    restore();
  }
});

test('Admin bật/tắt demo ghi trạng thái và audit trong cùng giao dịch', async () => {
  const restore = batMoiTruongDemoTrongTest();
  const statements = [];
  let enabled = false;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params = []) => {
      statements.push({ sql, params });
      if (/SELECT che_do_demo[\s\S]*FOR UPDATE/.test(sql)) {
        return { rows: [{ che_do_demo: enabled }] };
      }
      if (/UPDATE buscare_demo_config/.test(sql)) {
        enabled = params[0];
        return { rows: [] };
      }
      if (/INSERT INTO buscare_demo_config_audit/.test(sql)) return { rows: [] };
      throw new Error(`SQL không mong đợi: ${sql}`);
    },
  });

  try {
    const result = await goi('/api/quan-ly/demo-mode', {
      method: 'PUT',
      body: JSON.stringify({ cheDoDemo: true }),
    });
    assert.equal(result.status, 200);
    assert.deepEqual(result.body, {
      duocPhep: true,
      cheDoDemo: true,
      daThayDoi: true,
    });
    assert.equal(enabled, true);
    const auditBat = statements.find(({ sql }) =>
      /INSERT INTO buscare_demo_config_audit/.test(sql));
    assert.deepEqual(auditBat.params, [false, true, 1]);

    const disabled = await goi('/api/quan-ly/demo-mode', {
      method: 'PUT',
      body: JSON.stringify({ cheDoDemo: false }),
    });
    assert.equal(disabled.status, 200);
    assert.deepEqual(disabled.body, {
      duocPhep: true,
      cheDoDemo: false,
      daThayDoi: true,
    });
    assert.equal(enabled, false);
    const audits = statements.filter(({ sql }) =>
      /INSERT INTO buscare_demo_config_audit/.test(sql));
    assert.deepEqual(audits[1].params, [true, false, 1]);
  } finally {
    restore();
  }
});

test('công tắc demo bị khóa trên production và không gửi thay đổi tới database', async () => {
  const restore = batMoiTruongDemoTrongTest();
  process.env.NODE_ENV = 'production';
  let writes = 0;
  hienTai.trongGiaoDich = async () => {
    writes += 1;
    throw new Error('Không được mở giao dịch trên production');
  };

  try {
    const status = await goi('/api/quan-ly/demo-mode');
    assert.deepEqual(status.body, { duocPhep: false, cheDoDemo: false });
    const update = await goi('/api/quan-ly/demo-mode', {
      method: 'PUT',
      body: JSON.stringify({ cheDoDemo: true }),
    });
    assert.equal(update.status, 403);
    assert.equal(writes, 0);
  } finally {
    restore();
  }
});

test('API cũ duyệt riêng tài xế trả 410 để client dùng công tắc toàn cục', async () => {
  const result = await goi('/api/quan-ly/tai-xe/3/duyet-demo', {
    method: 'POST',
    body: JSON.stringify({}),
  });
  assert.equal(result.status, 410);
  assert.match(result.body.loi, /công tắc demo toàn cục/);
});

test('GET điều kiện phân công liệt kê trạng thái theo xe và lý do không đạt', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      if (/SELECT tx\.id, nd\.ho_ten, nd\.dang_hoat_dong/.test(sql)) {
        return {
          rows: [
            { id: 7, ho_ten: 'Tài xế đạt', dang_hoat_dong: true },
            { id: 8, ho_ten: 'Tài xế thiếu hồ sơ', dang_hoat_dong: true },
          ],
        };
      }
      if (/AS tai_xe_dang_hoat_dong/.test(sql)) {
        const eligible = Number(params[0]) === 7;
        return {
          rows: [{
            tai_xe_dang_hoat_dong: true,
            ho_ten: eligible ? 'Tài xế đạt' : 'Tài xế thiếu hồ sơ',
            so_gplx: eligible ? 'GPLX-7' : null,
            hang_gplx: eligible ? 'D2' : null,
            han_gplx: eligible ? '2999-12-31' : null,
            trang_thai_gplx: eligible ? 'DAT' : 'CHO_XAC_MINH',
            han_ho_so: '2999-12-31',
            trang_thai_ho_so: eligible ? 'ACTIVE' : 'CHO_DUYET',
            ma_cccd: eligible ? '012345678901' : null,
            han_cccd: eligible ? '2999-12-31' : null,
            ngay_sinh: eligible ? '1990-01-01' : null,
            que_quan: eligible ? 'Hà Nội' : null,
            dia_chi_thuong_tru: eligible ? 'Hà Nội' : null,
            nguoi_lien_he_khan_cap: eligible ? 'Người liên hệ' : null,
            sdt_lien_he_khan_cap: eligible ? '0900000000' : null,
            giay_to_bat_buoc_thieu: [],
            xe_id: 3,
            hang_gplx_yeu_cau: 'D2',
          }],
        };
      }
      throw new Error(`SQL không mong đợi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/dieu-kien-phan-cong?xeId=3');

  assert.equal(kq.status, 200);
  assert.deepEqual(kq.body.map((driver) => driver.du_dieu_kien), [true, false]);
  assert.match(kq.body[1].ly_do.join(' '), /chưa được duyệt và kích hoạt/);
});

test('POST /tuyen tu choi tai xe da bi vo hieu hoa truoc khi tao tuyen', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/FROM tai_xe tx/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen', {
    method: 'POST',
    body: JSON.stringify({ tenTuyen: 'Tuyến mới', xeId: 1, taiXeId: 2 }),
  });

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /không còn hoạt động/);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO tuyen/.test(sql)));
});

test('phân công tắt push vẫn lưu thông báo cho nhân viên', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/tai_xe_nguoi_dung_id/.test(sql)) {
        return { rows: [{ tai_xe_nguoi_dung_id: 10, bao_mau_nguoi_dung_id: null }] };
      }
      if (/AS tai_xe_dang_hoat_dong/.test(sql)) {
        return { rows: [taiXeDatTheoXe({ han_ho_so: '2000-01-01' })] };
      }
      if (/FROM tai_xe tx/.test(sql)) return { rows: [{ '?column?': 1 }] };
      if (/INSERT INTO tuyen/.test(sql)) {
        return { rows: [{ id: 9, ten_tuyen: 'Tuyến mới', tai_xe_id: 2, bao_mau_id: null }] };
      }
      if (/INSERT INTO thong_bao_nhan_vien/.test(sql)) {
        return { rows: [{ id: 44 }] };
      }
      if (/SELECT bat FROM thong_bao_cai_dat/.test(sql)) {
        return { rows: [{ bat: false }] };
      }
      if (/INSERT INTO thong_bao_outbox/.test(sql)) {
        return { rows: [{ id: 55 }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen', {
    method: 'POST',
    body: JSON.stringify({ tenTuyen: 'Tuyến mới', xeId: 1, taiXeId: 2 }),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.bao_mau_id, null);
  assert.ok(!cacLenh.some(({ sql }) => /FROM bao_mau bm/.test(sql)));
  const thongBao = cacLenh.filter(({ sql }) => /INSERT INTO thong_bao_nhan_vien/.test(sql));
  assert.equal(thongBao.length, 1);
  assert.match(thongBao[0].params[5], /^9:1:10:ASSIGNMENT_CREATED$/);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO thong_bao_outbox/.test(sql)));
});

test('PUT /tuyen tu choi bao mau da bi vo hieu hoa truoc khi cap nhat', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT \* FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return {
          rows: [{
            id: 2,
            ten_tuyen: 'Tuyến 2',
            xe_id: 1,
            tai_xe_id: 2,
            bao_mau_id: null,
            phien_ban_phan_cong: 1,
          }],
        };
      }
      if (/FROM tai_xe tx/.test(sql)) return { rows: [{ '?column?': 1 }] };
      if (/FROM bao_mau bm/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2', {
    method: 'PUT',
    body: JSON.stringify({ tenTuyen: 'Tuyến 2', xeId: 1, taiXeId: 2, baoMauId: 3 }),
  });

  assert.equal(kq.status, 409);
  assert.ok(!cacLenh.some(({ sql }) => /UPDATE tuyen SET/.test(sql)));
});

test('POST /tuyen tao mot thong bao cho tai xe va mot cho bao mau', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/tai_xe_nguoi_dung_id/.test(sql)) {
        return { rows: [{ tai_xe_nguoi_dung_id: 10, bao_mau_nguoi_dung_id: 20 }] };
      }
      if (/AS tai_xe_dang_hoat_dong/.test(sql)) {
        return { rows: [taiXeDatTheoXe({ han_ho_so: '2000-01-01' })] };
      }
      if (/FROM tai_xe tx/.test(sql) || /FROM bao_mau bm/.test(sql)) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (/INSERT INTO tuyen/.test(sql)) {
        return {
          rows: [{
            id: 9,
            ten_tuyen: 'Tuyến mới',
            xe_id: 1,
            tai_xe_id: 2,
            bao_mau_id: 3,
          }],
        };
      }
      if (/INSERT INTO thong_bao_nhan_vien/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen', {
    method: 'POST',
    body: JSON.stringify({ tenTuyen: 'Tuyến mới', xeId: 1, taiXeId: 2, baoMauId: 3 }),
  });

  assert.equal(kq.status, 201);
  const thongBao = cacLenh.filter(({ sql }) => /INSERT INTO thong_bao_nhan_vien/.test(sql));
  assert.equal(thongBao.length, 2);
  assert.deepEqual(
    thongBao.map(({ params }) => params[0]).sort((a, b) => a - b),
    [10, 20],
  );
  assert.match(thongBao[0].params[5], /ASSIGNMENT_CREATED$/);
  assert.match(thongBao[1].params[5], /ASSIGNMENT_CREATED$/);
  assert.ok(
    cacLenh.findIndex(({ sql }) => /INSERT INTO tuyen/.test(sql)) <
      cacLenh.findIndex(({ sql }) => /INSERT INTO thong_bao_nhan_vien/.test(sql)),
    'thông báo phải được ghi trong cùng callback giao dịch sau khi tạo tuyến',
  );
});

test('PUT /tuyen voi phan cong khong doi khong bump revision va khong tao thong bao', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT \* FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return {
          rows: [{
            id: 2,
            ten_tuyen: 'Tuyến 2',
            xe_id: 1,
            tai_xe_id: 2,
            bao_mau_id: 3,
            phien_ban_phan_cong: 1,
          }],
        };
      }
      if (/FROM tai_xe tx/.test(sql) || /FROM bao_mau bm/.test(sql)) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (/UPDATE tuyen/.test(sql)) {
        return {
          rows: [{
            id: 2,
            ten_tuyen: 'Tuyến 2 đổi tên',
            xe_id: 1,
            tai_xe_id: 2,
            bao_mau_id: 3,
          }],
        };
      }
      if (/tai_xe_nguoi_dung_id/.test(sql)) {
        return { rows: [{ tai_xe_nguoi_dung_id: 10, bao_mau_nguoi_dung_id: 20 }] };
      }
      if (/INSERT INTO thong_bao_nhan_vien/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2', {
    method: 'PUT',
    body: JSON.stringify({ tenTuyen: 'Tuyến 2 đổi tên', xeId: 1, taiXeId: 2, baoMauId: 3 }),
  });

  assert.equal(kq.status, 200);
  const capNhat = cacLenh.find(({ sql }) => /UPDATE tuyen/.test(sql));
  assert.equal(capNhat.params[4], 1);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO thong_bao_nhan_vien/.test(sql)));
});

test('PUT /tuyen doi phan cong bump revision va tao thong bao cho nguoi moi', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT \* FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return {
          rows: [{
            id: 2,
            ten_tuyen: 'Tuyến 2',
            xe_id: 1,
            tai_xe_id: 2,
            bao_mau_id: 3,
            phien_ban_phan_cong: 1,
          }],
        };
      }
      if (/tai_xe_nguoi_dung_id/.test(sql)) {
        return { rows: [{ tai_xe_nguoi_dung_id: 30, bao_mau_nguoi_dung_id: 40 }] };
      }
      if (/AS tai_xe_dang_hoat_dong/.test(sql)) {
        return { rows: [taiXeDatTheoXe({ han_ho_so: '2000-01-01', xe_id: 2 })] };
      }
      if (/FROM tai_xe tx/.test(sql) || /FROM bao_mau bm/.test(sql)) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (/UPDATE tuyen/.test(sql)) {
        return {
          rows: [{
            id: 2,
            ten_tuyen: 'Tuyến 2',
            xe_id: 2,
            tai_xe_id: 5,
            bao_mau_id: 6,
          }],
        };
      }
      if (/INSERT INTO thong_bao_nhan_vien/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2', {
    method: 'PUT',
    body: JSON.stringify({ tenTuyen: 'Tuyến 2', xeId: 2, taiXeId: 5, baoMauId: 6 }),
  });

  assert.equal(kq.status, 200);
  const capNhat = cacLenh.find(({ sql }) => /UPDATE tuyen/.test(sql));
  assert.equal(capNhat.params[4], 2);
  const thongBao = cacLenh.filter(({ sql }) => /INSERT INTO thong_bao_nhan_vien/.test(sql));
  assert.equal(thongBao.length, 2);
  assert.ok(
    thongBao.every(({ params }) => /^2:2:\d+:ASSIGNMENT_CHANGED$/.test(params[5])),
  );
});

test('POST /chuyen-di tu choi tao chuyen khi tuyen khong co nhan su hoat dong', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return { rows: [{ id: 2 }] };
      }
      if (/FROM tuyen t/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/chuyen-di', {
    method: 'POST',
    body: JSON.stringify({ tuyenId: 2, chieu: 'DON_SANG' }),
  });

  assert.equal(kq.status, 409);
  assert.match(cacLenh[0].sql, /SELECT id FROM tuyen WHERE id = \$1 FOR UPDATE/);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO chuyen_di/.test(sql)));
});

test('POST /dang-ky-tuyen tra 409 khi trigger chan thay doi roster cua chuyen chua ket thuc', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT 1 FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (/INSERT INTO dang_ky_tuyen/.test(sql)) {
        const loi = new Error('Khong the thay doi dang_ky_tuyen');
        loi.code = '23514';
        throw loi;
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
    method: 'POST',
    body: JSON.stringify({
      hocSinhId: 7,
      tuyenId: 2,
      diemDungId: 10,
      chieu: 'DON_SANG',
    }),
  });

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /đang có chuyến chạy/);
});

test('DELETE /dang-ky-tuyen tra 409 khi trigger chan thay doi roster cua chuyen chua ket thuc', async () => {
  hienTai.truyVan = async () => {
    const loi = new Error('Khong the thay doi dang_ky_tuyen');
    loi.code = '23514';
    throw loi;
  };

  const kq = await goi('/api/quan-ly/dang-ky-tuyen/7/2/DON_SANG', {
    method: 'DELETE',
  });

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /đang có chuyến chạy/);
});

test('POST /dang-ky-tuyen van thanh cong khi khong con chuyen chua ket thuc', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT 1 FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (/INSERT INTO dang_ky_tuyen/.test(sql)) {
        return {
          rows: [{ hoc_sinh_id: 7, tuyen_id: 2, diem_dung_id: 10, chieu: 'DON_SANG' }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
    method: 'POST',
    body: JSON.stringify({
      hocSinhId: 7,
      tuyenId: 2,
      diemDungId: 10,
      chieu: 'DON_SANG',
    }),
  });

  assert.equal(kq.status, 201);
});

test('DELETE /dang-ky-tuyen van thanh cong khi khong con chuyen chua ket thuc', async () => {
  hienTai.truyVan = async () => ({ rows: [{ hoc_sinh_id: 7 }] });

  const kq = await goi('/api/quan-ly/dang-ky-tuyen/7/2/DON_SANG', {
    method: 'DELETE',
  });

  assert.equal(kq.status, 200);
});

// ================= TÀI KHOẢN BẢO MẪU =================

test('POST /bao-mau tu choi thieu mat khau truoc khi ghi du lieu', async () => {
  let soLanGiaoDich = 0;
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    throw new Error('khong duoc mo giao dich');
  };

  const kq = await goi('/api/quan-ly/bao-mau', {
    method: 'POST',
    body: JSON.stringify({ email: 'bm@example.com', hoTen: 'Bảo Mẫu' }),
  });

  assert.equal(kq.status, 400);
  assert.equal(soLanGiaoDich, 0);
});

test('POST /bao-mau tao tai khoan, hash mat khau va khong tra hash', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        return {
          rows: [{
            id: 30,
            email: 'bm@example.com',
            ho_ten: 'Bảo Mẫu',
            sdt: '0909',
            dang_hoat_dong: true,
          }],
        };
      }
      if (/INSERT INTO bao_mau/.test(sql)) {
        return { rows: [{ id: 5, nguoi_dung_id: 30 }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/bao-mau', {
    method: 'POST',
    body: JSON.stringify({
      email: 'bm@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Bảo Mẫu',
      sdt: '0909',
    }),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.id, 5);
  assert.equal(kq.body.nguoi_dung_id, 30);
  assert.equal(kq.body.mat_khau_hash, undefined);
  assert.notEqual(cacLenh[0].params[1], 'MatKhauMoi123!');
});

test('POST /bao-mau tra 409 khi email da ton tai', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async () => {
      const loi = new Error('duplicate key');
      loi.code = '23505';
      throw loi;
    },
  });

  const kq = await goi('/api/quan-ly/bao-mau', {
    method: 'POST',
    body: JSON.stringify({
      email: 'bm@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Bảo Mẫu',
    }),
  });

  assert.equal(kq.status, 409);
});

test('PUT /bao-mau cap nhat ho so va khong tra hash', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FROM bao_mau WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return { rows: [{ id: 5, nguoi_dung_id: 30 }] };
      }
      if (/UPDATE nguoi_dung/.test(sql)) {
        return {
          rows: [{
            id: 30,
            email: 'bm@example.com',
            ho_ten: 'Bảo Mẫu Mới',
            sdt: '0911',
            dang_hoat_dong: true,
          }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/bao-mau/5', {
    method: 'PUT',
    body: JSON.stringify({ hoTen: 'Bảo Mẫu Mới', sdt: '0911' }),
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.ho_ten, 'Bảo Mẫu Mới');
  assert.equal(kq.body.mat_khau_hash, undefined);
});

test('DELETE /bao-mau vo hieu hoa tai khoan va khong xoa du lieu', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT nguoi_dung_id FROM bao_mau/.test(sql)) {
        return { rows: [{ nguoi_dung_id: 30 }] };
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/bao-mau/5', { method: 'DELETE' });

  assert.equal(kq.status, 200);
  assert.ok(cacLenh.some(({ sql }) =>
    /UPDATE nguoi_dung[\s\S]*dang_hoat_dong = FALSE[\s\S]*auth_version = auth_version \+ CASE/.test(sql),
  ));
  assert.ok(!cacLenh.some(({ sql }) => /DELETE FROM/.test(sql)));
});

// ================= TÀI KHOẢN PHỤ HUYNH =================

test('GET /phu-huynh tim kiem va tra ve lien ket hoc sinh', async () => {
  let daGoi;
  hienTai.truyVan = async (sql, params) => {
    daGoi = { sql, params };
    return {
      rows: [{
        id: 40,
        email: 'ph@example.com',
        ho_ten: 'Phụ Huynh',
        dang_hoat_dong: true,
        hoc_sinh_ids: [8, 9],
      }],
    };
  };

  const kq = await goi('/api/quan-ly/phu-huynh?q=ph');

  assert.equal(kq.status, 200);
  assert.deepEqual(kq.body[0].hoc_sinh_ids, [8, 9]);
  assert.deepEqual(daGoi.params, ['ph']);
  assert.match(daGoi.sql, /vai_tro = 'PHU_HUYNH'/);
  assert.match(daGoi.sql, /array_agg/);
});

test('POST /phu-huynh tu choi thieu mat khau truoc khi ghi du lieu', async () => {
  let soLanGiaoDich = 0;
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    throw new Error('khong duoc mo giao dich');
  };

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'ph@example.com',
      hoTen: 'Phụ Huynh',
      hocSinhIds: [8],
    }),
  });

  assert.equal(kq.status, 400);
  assert.equal(soLanGiaoDich, 0);
});

test('POST /phu-huynh tu choi hoc sinh khong ton tai ma khong tao tai khoan', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM hoc_sinh WHERE id = ANY/.test(sql)) {
        return { rows: [{ id: 8 }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'ph@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      hocSinhIds: [8, 999],
    }),
  });

  assert.equal(kq.status, 400);
  assert.match(kq.body.loi, /không tồn tại/);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO nguoi_dung/.test(sql)));
});

test('POST /phu-huynh tao tai khoan va lien ket hoc sinh, khong tra hash', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM hoc_sinh WHERE id = ANY/.test(sql)) {
        return { rows: [{ id: 8 }, { id: 9 }] };
      }
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        return {
          rows: [{
            id: 40,
            email: 'ph@example.com',
            ho_ten: 'Phụ Huynh',
            sdt: '0909',
            dang_hoat_dong: true,
          }],
        };
      }
      if (/INSERT INTO phu_huynh_hoc_sinh/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'ph@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      hocSinhIds: [8, 9],
    }),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.id, 40);
  assert.deepEqual(kq.body.hoc_sinh_ids, [8, 9]);
  assert.equal(kq.body.mat_khau_hash, undefined);
  assert.equal(
    cacLenh.filter(({ sql }) => /INSERT INTO phu_huynh_hoc_sinh/.test(sql)).length,
    2,
  );
});

test('POST /phu-huynh tra 409 khi email da ton tai', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT id FROM hoc_sinh WHERE id = ANY/.test(sql)) {
        return { rows: [{ id: 8 }] };
      }
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        throw loi;
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'ph@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      hocSinhIds: [],
    }),
  });

  assert.equal(kq.status, 409);
});

test('POST /phu-huynh bao dung truong bi trung: so dien thoai', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        loi.constraint = 'nguoi_dung_sdt_key';
        throw loi;
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'moi@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      sdt: '0123456789',
      hocSinhIds: [],
    }),
  });

  assert.equal(kq.status, 409);
  assert.equal(kq.body.loi, 'Số điện thoại đã được sử dụng');
});

test('POST /phu-huynh bao dung email khi rang buoc email bi vi pham', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        loi.constraint = 'nguoi_dung_email_key';
        throw loi;
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'phuhuynh@xetruong.vn',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      sdt: '0999999999',
      hocSinhIds: [],
    }),
  });

  assert.equal(kq.status, 409);
  assert.equal(kq.body.loi, 'Email đã được sử dụng');
});

test('POST /phu-huynh tra 409 khi hoc sinh da thuoc phu huynh khac', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT id FROM hoc_sinh WHERE id = ANY/.test(sql)) {
        return { rows: [{ id: 8 }] };
      }
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        return {
          rows: [{
            id: 41,
            email: 'ph2@example.com',
            ho_ten: 'Phụ Huynh 2',
            sdt: null,
            dang_hoat_dong: true,
          }],
        };
      }
      if (/INSERT INTO phu_huynh_hoc_sinh/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        loi.constraint = 'phu_huynh_hoc_sinh_hoc_sinh_id_key';
        throw loi;
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: 'ph2@example.com',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh 2',
      hocSinhIds: [8],
    }),
  });

  assert.equal(kq.status, 409);
  assert.equal(kq.body.loi, 'Học sinh đã được liên kết với tài khoản phụ huynh khác');
});

test('POST /phu-huynh nhận diện email trùng từ unique index không phân biệt hoa thường', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        loi.constraint = 'nguoi_dung_email_ci_key';
        throw loi;
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: '  PHUHUYNH@Example.COM ',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      hocSinhIds: [],
    }),
  });

  assert.equal(kq.status, 409);
  assert.equal(kq.body.loi, 'Email đã được sử dụng');
});

test('POST /phu-huynh chuan hoa email va bo trong so dien thoai', async () => {
  const daGoi = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      daGoi.push({ sql, params });
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        return {
          rows: [
            {
              id: 40,
              email: 'ph@example.com',
              ho_ten: 'Phụ Huynh',
              sdt: null,
              dang_hoat_dong: true,
            },
          ],
        };
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh', {
    method: 'POST',
    body: JSON.stringify({
      email: '  PH@Example.COM ',
      matKhau: 'MatKhauMoi123!',
      hoTen: 'Phụ Huynh',
      sdt: '   ',
      hocSinhIds: [],
    }),
  });

  assert.equal(kq.status, 201);
  assert.equal(daGoi[0].params[0], 'ph@example.com');
  assert.equal(daGoi[0].params[3], null);
});

test('PUT /phu-huynh tu choi id khong phai phu huynh', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT id FROM nguoi_dung/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh/10', {
    method: 'PUT',
    body: JSON.stringify({ hoTen: 'Tên mới', sdt: '0909', hocSinhIds: [8] }),
  });

  assert.equal(kq.status, 404);
});

test('PUT /phu-huynh cap nhat ho so va thay lien ket trong mot giao dich', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM nguoi_dung/.test(sql)) return { rows: [{ id: 40 }] };
      if (/SELECT id FROM hoc_sinh WHERE id = ANY/.test(sql)) return { rows: [{ id: 8 }] };
      if (/UPDATE nguoi_dung/.test(sql)) {
        return {
          rows: [{
            id: 40,
            email: 'ph@example.com',
            ho_ten: 'Tên mới',
            sdt: '0909',
            dang_hoat_dong: true,
          }],
        };
      }
      if (/DELETE FROM phu_huynh_hoc_sinh/.test(sql)) return { rows: [] };
      if (/INSERT INTO phu_huynh_hoc_sinh/.test(sql)) return { rows: [] };
      if (/SELECT hoc_sinh_id FROM phu_huynh_hoc_sinh/.test(sql)) {
        return { rows: [{ hoc_sinh_id: 8 }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh/40', {
    method: 'PUT',
    body: JSON.stringify({ hoTen: 'Tên mới', sdt: '0909', hocSinhIds: [8] }),
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.ho_ten, 'Tên mới');
  assert.deepEqual(kq.body.hoc_sinh_ids, [8]);
  assert.equal(kq.body.mat_khau_hash, undefined);
  assert.ok(cacLenh.some(({ sql }) => /DELETE FROM phu_huynh_hoc_sinh/.test(sql)));
});

test('PUT /phu-huynh tra 409 khi hoc sinh da thuoc phu huynh khac', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT id FROM nguoi_dung/.test(sql)) return { rows: [{ id: 40 }] };
      if (/SELECT id FROM hoc_sinh WHERE id = ANY/.test(sql)) {
        return { rows: [{ id: 8 }] };
      }
      if (/UPDATE nguoi_dung/.test(sql)) {
        return {
          rows: [{
            id: 40,
            email: 'ph@example.com',
            ho_ten: 'Tên mới',
            sdt: '0909',
            dang_hoat_dong: true,
          }],
        };
      }
      if (/DELETE FROM phu_huynh_hoc_sinh/.test(sql)) return { rows: [] };
      if (/INSERT INTO phu_huynh_hoc_sinh/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        loi.constraint = 'phu_huynh_hoc_sinh_hoc_sinh_id_key';
        throw loi;
      }
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh/40', {
    method: 'PUT',
    body: JSON.stringify({ hoTen: 'Tên mới', sdt: '0909', hocSinhIds: [8] }),
  });

  assert.equal(kq.status, 409);
  assert.equal(kq.body.loi, 'Học sinh đã được liên kết với tài khoản phụ huynh khác');
});

test('DELETE /phu-huynh vo hieu hoa va giu lien ket hoc sinh', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM nguoi_dung/.test(sql)) return { rows: [{ id: 40 }] };
      return { rows: [] };
    },
  });

  const kq = await goi('/api/quan-ly/phu-huynh/40', { method: 'DELETE' });

  assert.equal(kq.status, 200);
  assert.ok(cacLenh.some(({ sql }) => /dang_hoat_dong = FALSE/.test(sql)));
  assert.ok(!cacLenh.some(({ sql }) => /DELETE FROM/.test(sql)));
});

// ================= DUYỆT NGHỈ PHÉP NHÂN VIÊN =================

test('GET /nghi-phep loc danh sach don nghi', async () => {
  let daGoi;
  hienTai.truyVan = async (sql, params) => {
    daGoi = { sql, params };
    return { rows: [{ id: 1, trang_thai: 'PENDING', ho_ten: 'Tài Xế' }] };
  };

  const kq = await goi('/api/quan-ly/nghi-phep?trangThai=PENDING&nguoiDungId=10');

  assert.equal(kq.status, 200);
  assert.deepEqual(daGoi.params, ['PENDING', 10]);
  assert.match(daGoi.sql, /FROM don_nghi/);
});

test('PATCH /nghi-phep/:id/duyet duyet don PENDING khi khong co chuyen xung dot', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/FROM don_nghi dn/.test(sql) && /FOR UPDATE OF dn/.test(sql)) {
        return {
          rows: [{
            id: 1,
            nguoi_dung_id: 10,
            tu_ngay: '2027-01-05',
            den_ngay: '2027-01-06',
            trang_thai: 'PENDING',
            vai_tro: 'TAI_XE',
          }],
        };
      }
      if (/FROM chuyen_di cd/.test(sql)) return { rows: [] };
      if (/UPDATE don_nghi/.test(sql)) {
        return {
          rows: [{
            id: 1,
            trang_thai: 'APPROVED',
            nguoi_duyet_id: 1,
            duyet_luc: '2026-12-13T00:00:00.000Z',
          }],
        };
      }
      if (/FROM nguoi_dung\s+WHERE id = ANY/.test(sql)) return { rows: [] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/nghi-phep/1/duyet', {
    method: 'PATCH',
    body: JSON.stringify({ trangThai: 'APPROVED' }),
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.trang_thai, 'APPROVED');
});

test('PATCH /nghi-phep/:id/duyet tu choi duyet khi con chuyen chua hoan thanh', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      cacLenh.push({ sql });
      if (/FROM don_nghi dn/.test(sql) && /FOR UPDATE OF dn/.test(sql)) {
        return {
          rows: [{
            id: 1,
            nguoi_dung_id: 10,
            tu_ngay: '2027-01-05',
            den_ngay: '2027-01-06',
            trang_thai: 'PENDING',
            vai_tro: 'TAI_XE',
          }],
        };
      }
      if (/FROM chuyen_di cd/.test(sql)) return { rows: [{ '?column?': 1 }] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/nghi-phep/1/duyet', {
    method: 'PATCH',
    body: JSON.stringify({ trangThai: 'APPROVED' }),
  });

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /Hãy phân công lại tuyến/);
  assert.ok(!cacLenh.some(({ sql }) => /UPDATE don_nghi/.test(sql)));
});

test('PATCH /nghi-phep/:id/duyet tu choi duyet lai don da quyet dinh', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FROM don_nghi dn/.test(sql)) {
        return { rows: [{ id: 1, trang_thai: 'APPROVED', vai_tro: 'TAI_XE' }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/nghi-phep/1/duyet', {
    method: 'PATCH',
    body: JSON.stringify({ trangThai: 'REJECTED' }),
  });

  assert.equal(kq.status, 409);
});

test('POST /chuyen-di tu choi tao chuyen khi nhan su co nghi phep da duyet', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return { rows: [{ id: 2 }] };
      }
      if (/FROM don_nghi/.test(sql)) return { rows: [{ '?column?': 1 }] };
      if (/FROM tuyen t/.test(sql)) return { rows: [{ '?column?': 1 }] };
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/chuyen-di', {
    method: 'POST',
    body: JSON.stringify({ tuyenId: 2, ngay: '2027-01-05', chieu: 'DON_SANG' }),
  });

  assert.equal(kq.status, 409, JSON.stringify(kq.body));
  assert.match(kq.body.loi, /nghỉ phép/);
  assert.ok(!cacLenh.some(({ sql }) => /INSERT INTO chuyen_di/.test(sql)));
});

test('GET /tuyen/:id/chuyen-di/kiem-tra tra tinh trang san sang va khong ghi du lieu', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (/SELECT t\.id, t\.ten_tuyen/.test(sql)) {
      return {
        rows: [{
          id: 2,
          ten_tuyen: 'Tuyến 02',
          xe_id: 1,
          bien_so: '51A-12345',
          suc_chua: 29,
          tai_xe_id: 3,
          ten_tai_xe: 'Tài xế A',
          tai_xe_hoat_dong: true,
          bao_mau_id: 4,
          ten_bao_mau: 'Bảo mẫu B',
          bao_mau_hoat_dong: true,
          nhan_su_hoat_dong: true,
        }],
      };
    }
    if (/COALESCE\(\$1::date, \(NOW\(\) AT TIME ZONE 'Asia\/Ho_Chi_Minh'\)::date\)::text AS ngay/.test(sql)) {
      return { rows: [{ ngay: '2027-01-05' }] };
    }
    if (/FROM chuyen_di/.test(sql)) return { rows: [] };
    if (/FROM diem_dung/.test(sql)) {
      return { rows: [{ so_diem_dung: 2, so_diem_dung_co_toa_do: 2 }] };
    }
    if (/FROM dang_ky_tuyen/.test(sql)) return { rows: [{ so_hoc_sinh: 3 }] };
    if (/FROM don_nghi/.test(sql)) return { rows: [] };
    throw new Error(`SQL khong mong doi: ${sql}`);
  };

  const kq = await goi(
    '/api/quan-ly/tuyen/2/chuyen-di/kiem-tra?ngay=2027-01-05&chieu=DON_SANG',
  );

  assert.equal(kq.status, 200);
  assert.equal(kq.body.coTheTao, true);
  assert.equal(kq.body.duDieuKienChot, true);
  assert.equal(kq.body.chuyenHienCo, null);
  assert.deepEqual(kq.body.thongTin, {
    tenTuyen: 'Tuyến 02',
    bienSo: '51A-12345',
    sucChua: 29,
    tenTaiXe: 'Tài xế A',
    taiXeHoatDong: true,
    tenBaoMau: 'Bảo mẫu B',
    baoMauHoatDong: true,
    nhanSuHoatDong: true,
    soDiemDung: 2,
    soDiemDungCoToaDo: 2,
    soHocSinh: 3,
    coNhanSuNghiPhep: false,
  });
  assert.ok(!cacLenh.some(({ sql }) => /INSERT|UPDATE|DELETE/i.test(sql)));
});

test('GET /tuyen/:id/chuyen-di/kiem-tra tu choi ngay hoac chieu khong hop le', async () => {
  let soLanGoi = 0;
  hienTai.truyVan = async () => {
    soLanGoi++;
    return { rows: [] };
  };

  for (const query of [
    'ngay=2027-02-30&chieu=DON_SANG',
    'ngay=2027-01-05&chieu=KHONG_HOP_LE',
  ]) {
    const kq = await goi(`/api/quan-ly/tuyen/2/chuyen-di/kiem-tra?${query}`);
    assert.equal(kq.status, 400);
  }
  assert.equal(soLanGoi, 0);
});

test('POST /chuyen-di tu choi ngay hoac chieu khong hop le truoc khi truy van', async () => {
  let soLanGoi = 0;
  hienTai.trongGiaoDich = async (callback) => {
    soLanGoi++;
    return callback({ query: async () => ({ rows: [] }) });
  };

  for (const body of [
    { tuyenId: 2, ngay: '2027-02-30', chieu: 'DON_SANG' },
    { tuyenId: 2, ngay: '2027-01-05', chieu: 'KHONG_HOP_LE' },
  ]) {
    const kq = await goi('/api/quan-ly/chuyen-di', {
      method: 'POST',
      body: JSON.stringify(body),
    });
    assert.equal(kq.status, 400);
  }
  assert.equal(soLanGoi, 0);
});

test('POST /chuyen-di tra 409 kem chuyen hien co khi trung tuyen/ngay/chieu', async () => {
  const chuyen = {
    id: 77,
    tuyen_id: 2,
    ngay: '2027-01-05',
    chieu: 'DON_SANG',
    trang_thai: 'CHUA_CHAY',
  };
  hienTai.truyVan = async (sql) => {
    if (/FROM chuyen_di/.test(sql)) return { rows: [chuyen] };
    return { rows: [] };
  };
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/SELECT id FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return { rows: [{ id: 2 }] };
      }
      if (/FROM don_nghi/.test(sql)) return { rows: [] };
      if (/FROM tuyen t/.test(sql)) return { rows: [{ '?column?': 1 }] };
      if (/INSERT INTO chuyen_di/.test(sql)) {
        const loi = new Error('duplicate key');
        loi.code = '23505';
        throw loi;
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/chuyen-di', {
    method: 'POST',
    body: JSON.stringify({ tuyenId: 2, ngay: '2027-01-05', chieu: 'DON_SANG' }),
  });

  assert.equal(kq.status, 409);
  assert.equal(kq.body.maLoi, 'CHUYEN_DA_TON_TAI');
  assert.deepEqual(kq.body.chuyen, chuyen);
});

test('POST diem dung chi gui placeId tra cuu Goong va luu toa do/dia chi', async () => {
  const layChiTietGoc = goongMaps.layChiTietDiaDiem;
  const cacLenh = [];
  let placeIdDaTraCuu = null;
  try {
    goongMaps.layChiTietDiaDiem = async (placeId) => {
      placeIdDaTraCuu = placeId;
      return {
        placeId,
        diaChi: '1 Đường Ví Dụ, Quận 1, TP.HCM',
        viDo: 10.7769,
        kinhDo: 106.7009,
      };
    };
    hienTai.trongGiaoDich = async (callback) => callback({
      query: async (sql, params) => {
        cacLenh.push({ sql, params });
        if (/FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
        if (/SELECT id FROM diem_dung WHERE tuyen_id/.test(sql)) return { rows: [] };
        if (/INSERT INTO diem_dung/.test(sql)) {
          return {
            rows: [{
              id: 12,
              tuyen_id: 2,
              thu_tu: 4,
              ten: 'Điểm Goong',
              vi_do: 10.7769,
              kinh_do: 106.7009,
              gio_du_kien: null,
              google_place_id: null,
              goong_place_id: 'goong-place-1',
              dia_chi: '1 Đường Ví Dụ, Quận 1, TP.HCM',
            }],
          };
        }
        throw new Error(`SQL khong mong doi: ${sql}`);
      },
    });

    const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', {
      method: 'POST',
      body: JSON.stringify({
        thuTu: 4,
        ten: 'Điểm Goong',
        placeId: 'goong-place-1',
      }),
    });

    assert.equal(kq.status, 201);
    assert.equal(placeIdDaTraCuu, 'goong-place-1');
    assert.equal(kq.body.goong_place_id, 'goong-place-1');
    assert.equal(kq.body.vi_do, 10.7769);
    assert.equal(kq.body.kinh_do, 106.7009);
    assert.equal(kq.body.dia_chi, '1 Đường Ví Dụ, Quận 1, TP.HCM');
    const lenhChen = cacLenh.find(({ sql }) => /INSERT INTO diem_dung/.test(sql));
    assert.deepEqual(
      lenhChen.params,
      [2, 4, 'Điểm Goong', 10.7769, 106.7009, null, null, null, 'goong-place-1', '1 Đường Ví Dụ, Quận 1, TP.HCM'],
    );
  } finally {
    goongMaps.layChiTietDiaDiem = layChiTietGoc;
  }
});

test('GET diem dung chi tra cuu Goong cho dong co goong_place_id va khong co toa do', async () => {
  const layChiTietGoc = goongMaps.layChiTietDiaDiem;
  const daTraCuu = [];
  try {
    goongMaps.layChiTietDiaDiem = async (placeId) => {
      daTraCuu.push(placeId);
      return {
        placeId,
        diaChi: 'Cổng trường, Quận 10',
        viDo: 10.7725,
        kinhDo: 106.698,
      };
    };
    hienTai.truyVan = async () => ({
      rows: [
        { id: 1, tuyen_id: 2, ten: 'Điểm cũ', vi_do: 10.5, kinh_do: 106.7, google_place_id: null, goong_place_id: null, dia_chi: null },
        { id: 2, tuyen_id: 2, ten: 'Điểm Goong', vi_do: null, kinh_do: null, google_place_id: null, goong_place_id: 'goong-place-2', dia_chi: null },
        { id: 3, tuyen_id: 2, ten: 'Điểm Google cũ', vi_do: null, kinh_do: null, google_place_id: 'legacy-google', goong_place_id: null, dia_chi: null },
      ],
    });

    const kq = await goi('/api/quan-ly/tuyen/2/diem-dung');

    assert.equal(kq.status, 200);
    assert.deepEqual(daTraCuu, ['goong-place-2']);
    assert.equal(kq.body[0].vi_do, 10.5);
    assert.equal(kq.body[1].vi_do, 10.7725);
    assert.equal(kq.body[1].kinh_do, 106.698);
    assert.equal(kq.body[1].dia_chi, 'Cổng trường, Quận 10');
    assert.equal(kq.body[2].vi_do, null);
  } finally {
    goongMaps.layChiTietDiaDiem = layChiTietGoc;
  }
});

test('POST diem dung nhan placeId cung toa do/dia chi va khong goi lai Goong', async () => {
  const layChiTietGoc = goongMaps.layChiTietDiaDiem;
  let daGoiGoong = false;
  try {
    goongMaps.layChiTietDiaDiem = async () => {
      daGoiGoong = true;
      throw new Error('khong duoc goi Goong');
    };
    hienTai.trongGiaoDich = async (callback) => callback({
      query: async (sql) => {
        if (/FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
        if (/SELECT id FROM diem_dung WHERE tuyen_id/.test(sql)) return { rows: [] };
        if (/INSERT INTO diem_dung/.test(sql)) {
          return {
            rows: [{
              id: 13,
              tuyen_id: 2,
              thu_tu: 4,
              ten: 'Điểm Goong',
              vi_do: 10.7769,
              kinh_do: 106.7009,
              gio_du_kien: null,
              goong_place_id: 'goong-place-3',
              dia_chi: '1 Đường Ví Dụ, Quận 1',
            }],
          };
        }
        throw new Error(`SQL khong mong doi: ${sql}`);
      },
    });
    const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', {
      method: 'POST',
      body: JSON.stringify({
        thuTu: 4,
        ten: 'Điểm Goong',
        viDo: 10.7769,
        kinhDo: 106.7009,
        placeId: 'goong-place-3',
        diaChi: '1 Đường Ví Dụ, Quận 1',
      }),
    });
    assert.equal(kq.status, 201);
    assert.equal(daGoiGoong, false);
    assert.equal(kq.body.goong_place_id, 'goong-place-3');
    assert.equal(kq.body.dia_chi, '1 Đường Ví Dụ, Quận 1');
  } finally {
    goongMaps.layChiTietDiaDiem = layChiTietGoc;
  }
});

test('POST diem dung tu choi placeId khong hop le truoc khi ghi DB', async () => {
  let daGiaoDich = false;
  hienTai.trongGiaoDich = async () => {
    daGiaoDich = true;
    throw new Error('khong duoc mo giao dich');
  };
  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', {
    method: 'POST',
    body: JSON.stringify({
      thuTu: 4,
      ten: 'Điểm Không Hợp Lệ',
      viDo: 10.7769,
      kinhDo: 106.7009,
      placeId: 'co khoang trang',
    }),
  });
  assert.equal(kq.status, 400);
  assert.equal(daGiaoDich, false);
});

test('POST chot chuyen luu snapshot tuyen, diem dung va phan cong trong cung giao dich', async () => {
  const cacLenh = [];
  const chuyenBanDau = {
    id: 17,
    tuyen_id: 2,
    chieu: 'DON_SANG',
    ngay: '2026-12-20',
    trang_thai: 'CHUA_CHAY',
    chot_luc: null,
  };
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params = []) => {
      cacLenh.push({ sql, params });
      if (/SELECT \* FROM chuyen_di WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return { rows: [chuyenBanDau] };
      }
      if (/SELECT id FROM tuyen WHERE id = \$1 FOR UPDATE/.test(sql)) {
        return { rows: [{ id: 2 }] };
      }
      if (/SELECT t\.id, t\.ten_tuyen/.test(sql)) {
        return {
          rows: [{
            id: 2,
            ten_tuyen: 'Tuyến A',
            xe_id: 4,
            bien_so: '51A-12345',
            tai_xe_id: 5,
            bao_mau_id: 6,
          }],
        };
      }
      if (/SELECT \* FROM diem_dung/.test(sql)) {
        return {
          rows: [{
            id: 8,
            tuyen_id: 2,
            thu_tu: 1,
            ten: 'Cổng trường',
            vi_do: 10.77,
            kinh_do: 106.7,
          }],
        };
      }
      if (/SELECT dk\.hoc_sinh_id, dk\.diem_dung_id/.test(sql)) {
        return {
          rows: [{
            hoc_sinh_id: 9,
            diem_dung_id: 8,
            chieu: 'DON_SANG',
            ho_ten: 'Nguyễn An',
            ten_diem_dung: 'Cổng trường',
          }],
        };
      }
      if (/UPDATE chuyen_di\s+SET chot_luc/.test(sql)) {
        return {
          rows: [{
            ...chuyenBanDau,
            chot_luc: '2026-12-20T01:00:00.000Z',
            chot_boi: params[1],
            cau_hinh_chot: JSON.parse(params[2]),
          }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/chuyen-di/17/chot', { method: 'POST' });

  assert.equal(kq.status, 200, JSON.stringify(kq.body));
  assert.equal(kq.body.chot_boi, 1);
  assert.equal(kq.body.cau_hinh_chot.tuyen.ten_tuyen, 'Tuyến A');
  assert.equal(kq.body.cau_hinh_chot.diemDung[0].id, 8);
  assert.equal(kq.body.cau_hinh_chot.hocSinh[0].hoc_sinh_id, 9);
  assert.ok(cacLenh.some(({ sql }) => /FOR UPDATE/.test(sql)));
  assert.ok(cacLenh.some(({ sql }) => /UPDATE chuyen_di\s+SET chot_luc/.test(sql)));
});

test('quản lý duyệt chế độ tài xế tự vận hành và phát thông báo nhân sự', async () => {
  const statements = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params = []) => {
      statements.push(sql.replace(/\s+/g, ' ').trim());
      if (sql.includes('SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE')) {
        return {
          rows: [{
            id: 7,
            ngay: '2026-12-20',
            trang_thai: 'CHUA_CHAY',
            chot_luc: '2026-12-20T01:00:00.000Z',
            cau_hinh_chot: { tuyen: { tai_xe_id: 3 } },
          }],
        };
      }
      if (sql.includes('FROM tai_xe tx') && sql.includes('dang_hoat_dong = TRUE')) {
        return { rows: [{ '?column?': 1 }] };
      }
      if (sql.includes("trang_thai = 'PENDING'")) return { rows: [] };
      if (sql.includes('INSERT INTO chuyen_di_quyet_dinh_nhan_su')) {
        return {
          rows: [{
            id: 15,
            chuyen_di_id: params[0],
            trang_thai: params[1],
            bao_mau_id: params[2],
            ly_do_quyet_dinh: params[3],
          }],
        };
      }
      if (sql.includes('SELECT tx.nguoi_dung_id AS nguoi_dung_id')) {
        return { rows: [{ nguoi_dung_id: 30 }] };
      }
      if (sql.includes('SELECT id, vai_tro') && sql.includes('FROM nguoi_dung')) {
        return { rows: [{ id: 30, vai_tro: 'TAI_XE' }] };
      }
      if (sql.includes('FROM thong_bao_cai_dat')) return { rows: [] };
      if (sql.includes('INSERT INTO thong_bao_he_thong')) {
        return { rows: [{ id: 21, nguoi_nhan_id: 30 }] };
      }
      if (sql.includes('INSERT INTO thong_bao_outbox')) {
        return { rows: [{ id: 22 }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const response = await goi('/api/quan-ly/chuyen-di/7/xu-ly-nhan-su', {
    method: 'POST',
    body: JSON.stringify({
      mode: 'DRIVER_ONLY',
      lyDo: 'Bảo mẫu báo nghỉ khẩn cấp, đã xác nhận phương án an toàn.',
    }),
  });

  assert.equal(response.status, 200, JSON.stringify(response.body));
  assert.equal(response.body.trang_thai, 'DRIVER_ONLY');
  assert.ok(statements.some((sql) => sql.includes('FOR UPDATE')));
  assert.ok(statements.some((sql) => sql.includes('INSERT INTO thong_bao_he_thong')));
});
