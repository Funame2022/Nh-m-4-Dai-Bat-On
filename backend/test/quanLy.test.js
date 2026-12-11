const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const { khoLuuTruBaoMau, khoLuuTruTaiXe } = require('../src/khoLuuTru');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = {
  truyVan: async () => ({ rows: [] }),
  trongGiaoDich: async (callback) => callback({ query: async () => ({ rows: [] }) }),
};

const fakeDb = {
  truyVan: (sql, params) => hienTai.truyVan(sql, params),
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

const quanLyRouter = require('../src/routes/quanLy');
const TOKEN = jwt.sign({ id: 1, vaiTro: 'QUAN_LY' }, process.env.JWT_SECRET, { expiresIn: '1h' });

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
  hienTai.truyVan = async () => ({ rows: [] });
  hienTai.trongGiaoDich = async (callback) => callback({ query: async () => ({ rows: [] }) });
});

test('GET /tai-xe/:id tra hồ sơ chi tiết thay vì route 404', async () => {
  hienTai.truyVan = async (sql, params) => {
    assert.match(sql, /FROM tai_xe tx/);
    assert.deepEqual(params, ['9']);
    return {
      rows: [{
        id: 9,
        nguoi_dung_id: 3,
        email: 'taixe@example.test',
        ho_ten: 'Tài Xế Kiểm Thử',
        sdt: '0900000000',
        so_gplx: '790000000009',
        anh_chan_dung_path: null,
        cccd_truoc_path: null,
        cccd_sau_path: null,
        gplx_truoc_path: null,
        gplx_sau_path: null,
      }],
    };
  };

  const kq = await goi('/api/quan-ly/tai-xe/9');

  assert.equal(kq.status, 200);
  assert.equal(kq.body.id, 9);
  assert.deepEqual(kq.body.tai_lieu_urls, {});
  assert.equal('cccd_truoc_path' in kq.body, false);
});

test('GET /tai-xe/:id báo tài xế không tồn tại khi id không có', async () => {
  hienTai.truyVan = async () => ({ rows: [] });

  const kq = await goi('/api/quan-ly/tai-xe/9');

  assert.equal(kq.status, 404);
  assert.deepEqual(kq.body, { loi: 'Không tìm thấy tài xế.' });
});

test('PUT /tai-xe/:id cap nhat email dang nhap trong cung giao dich', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/UPDATE tai_xe/.test(sql)) {
        return { rows: [{ id: 9, nguoi_dung_id: 3, so_gplx: params[0] }] };
      }
      if (/UPDATE nguoi_dung/.test(sql)) {
        return {
          rows: [{
            email: params[0] ?? 'taixe@example.test',
            ho_ten: params[1],
            sdt: params[2],
          }],
        };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tai-xe/9', {
    method: 'PUT',
    body: JSON.stringify({
      email: '  tai.xe.moi@example.test  ',
      hoTen: 'Tài Xế Kiểm Thử',
      soGplx: '790000000009',
    }),
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.email, 'tai.xe.moi@example.test');
  const capNhatNguoiDung = cacLenh.find(({ sql }) => /UPDATE nguoi_dung/.test(sql));
  assert.match(capNhatNguoiDung.sql, /email = COALESCE\(\$1, email\)/);
  assert.deepEqual(capNhatNguoiDung.params, [
    'tai.xe.moi@example.test',
    'Tài Xế Kiểm Thử',
    null,
    3,
  ]);
});

test('PUT /tai-xe/:id tu choi email khong hop le va trung tai khoan', async () => {
  let soLanMoGiaoDich = 0;
  hienTai.trongGiaoDich = async (callback) => {
    soLanMoGiaoDich += 1;
    return callback({
      query: async (sql) => {
        if (/UPDATE tai_xe/.test(sql)) {
          return { rows: [{ id: 9, nguoi_dung_id: 3 }] };
        }
        const error = new Error('duplicate key value violates unique constraint');
        error.code = '23505';
        error.constraint = 'nguoi_dung_email_key';
        throw error;
      },
    });
  };
  const body = {
    hoTen: 'Tài Xế Kiểm Thử',
    soGplx: '790000000009',
  };

  const sai = await goi('/api/quan-ly/tai-xe/9', {
    method: 'PUT',
    body: JSON.stringify({ ...body, email: 'email-sai' }),
  });
  const trung = await goi('/api/quan-ly/tai-xe/9', {
    method: 'PUT',
    body: JSON.stringify({ ...body, email: 'da.dung@example.test' }),
  });

  assert.equal(sai.status, 400);
  assert.deepEqual(sai.body, { loi: 'Email không hợp lệ.' });
  assert.equal(trung.status, 409);
  assert.deepEqual(trung.body, { loi: 'Email này đã được tài khoản khác sử dụng.' });
  assert.equal(soLanMoGiaoDich, 1);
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

function goiCapNhat(tuyenId = 2, diemDungId = 5, body = BODY_DIEM_DUNG) {
  return goi(`/api/quan-ly/tuyen/${tuyenId}/diem-dung/${diemDungId}`, {
    method: 'PUT',
    body: JSON.stringify(body),
  });
}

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
  assert.equal(kq.body[0].ma_hs, 'HS007');
  assert.equal(kq.body[0].ten_diem_dung, 'Điểm 05');
  assert.equal(kq.body[0].thu_tu_diem_dung, 3);
});

test('POST /dang-ky-tuyen tu choi chieu khong hop le truoc khi goi co so du lieu', async () => {
  let soLanGoiDb = 0;
  hienTai.truyVan = async () => {
    soLanGoiDb += 1;
    return { rows: [] };
  };

  const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
    method: 'POST',
    body: JSON.stringify({
      hocSinhId: 7,
      tuyenId: 2,
      diemDungId: 5,
      chieu: 'SANG',
    }),
  });

  assert.equal(kq.status, 400);
  assert.equal(soLanGoiDb, 0);
});

test('POST /dang-ky-tuyen chap nhan hai gia tri chieu hop le', async () => {
  const cacChieu = [];
  hienTai.truyVan = async (_sql, params) => {
    cacChieu.push(params[3]);
    return {
      rows: [{
        hoc_sinh_id: params[0],
        tuyen_id: params[1],
        diem_dung_id: params[2],
        chieu: params[3],
      }],
    };
  };

  for (const chieu of ['DON_SANG', 'TRA_CHIEU']) {
    const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
      method: 'POST',
      body: JSON.stringify({
        hocSinhId: 7,
        tuyenId: 2,
        diemDungId: 5,
        chieu,
      }),
    });
    assert.equal(kq.status, 201);
    assert.equal(kq.body.chieu, chieu);
  }
  assert.deepEqual(cacChieu, ['DON_SANG', 'TRA_CHIEU']);
});

test('POST /dang-ky-tuyen tuong thich schema cu bang gia tri DON/TRA', async () => {
  const cacChieu = [];
  hienTai.truyVan = async (sql, params) => {
    if (sql.includes('UPDATE dang_ky_tuyen')) return { rows: [] };
    if (sql.includes('INSERT INTO dang_ky_tuyen')) {
      cacChieu.push(params[3]);
      if (params[3] === 'DON_SANG') {
        const loi = new Error(
          'new row for relation "dang_ky_tuyen" violates check constraint "dang_ky_tuyen_chieu_check"',
        );
        loi.code = '23514';
        throw loi;
      }
      return {
        rows: [{
          hoc_sinh_id: params[0],
          tuyen_id: params[1],
          diem_dung_id: params[2],
          chieu: params[3],
        }],
      };
    }
    throw new Error(`SQL khong mong doi: ${sql}`);
  };

  const kq = await goi('/api/quan-ly/dang-ky-tuyen', {
    method: 'POST',
    body: JSON.stringify({
      hocSinhId: 7,
      tuyenId: 2,
      diemDungId: 5,
      chieu: 'DON_SANG',
    }),
  });

  assert.equal(kq.status, 201);
  assert.equal(kq.body.chieu, 'DON');
  assert.deepEqual(cacChieu, ['DON_SANG', 'DON']);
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
  assert.deepEqual(lenhCapNhat.params, [4, 'Cổng phụ', 10.75, 106.68, '07:15', 5, 2]);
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
  assert.deepEqual(lenhChen.params, [2, 4, 'Cổng phụ', 10.75, 106.68, '07:15']);
});

test('POST diem dung tra 409 khi thu tu bi trung', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (/FOR UPDATE/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE tuyen_id = \$1 AND thu_tu = \$2/.test(sql)) {
        return { rows: [{ id: 9 }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung', {
    method: 'POST',
    body: JSON.stringify(BODY_DIEM_DUNG),
  });

  assert.equal(kq.status, 409);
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

test('DELETE diem dung xoa va danh lai thu tu trong cung giao dich', async () => {
  const cacLenh = [];
  const thuTuCapNhat = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/SELECT id FROM tuyen/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [{ id: 5 }] };
      }
      if (/SELECT\s+EXISTS/.test(sql)) {
        return { rows: [{ co_dang_ky: false, co_diem_danh: false }] };
      }
      if (/DELETE FROM diem_dung/.test(sql)) return { rows: [] };
      if (/SELECT id, thu_tu FROM diem_dung/.test(sql)) {
        return { rows: [{ id: 6, thu_tu: 2 }, { id: 7, thu_tu: 3 }] };
      }
      if (/UPDATE diem_dung SET thu_tu/.test(sql)) {
        thuTuCapNhat.push(params);
        return { rows: [] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/5', {
    method: 'DELETE',
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.thongBao, 'Đã xóa điểm dừng.');
  assert.ok(cacLenh.findIndex(({ sql }) => /DELETE FROM diem_dung/.test(sql)) >= 0);
  assert.deepEqual(thuTuCapNhat.map(([thuTu]) => thuTu), [4, 5, 1, 2]);
});

test('DELETE diem dung tu choi diem dang duoc tham chieu', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      cacLenh.push(sql);
      if (/SELECT id FROM tuyen/.test(sql)) return { rows: [{ id: 2 }] };
      if (/SELECT id FROM diem_dung WHERE id = \$1 AND tuyen_id = \$2/.test(sql)) {
        return { rows: [{ id: 5 }] };
      }
      if (/SELECT\s+EXISTS/.test(sql)) {
        return { rows: [{ co_dang_ky: true, co_diem_danh: false }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const kq = await goi('/api/quan-ly/tuyen/2/diem-dung/5', {
    method: 'DELETE',
  });

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /đăng ký hoặc điểm danh/);
  assert.ok(!cacLenh.some((sql) => /DELETE FROM diem_dung/.test(sql)));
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

test('GET bảo mẫu trả các trường hồ sơ riêng', async () => {
  hienTai.truyVan = async (sql) => {
    assert.match(sql, /bm\.chung_chi_so_cuu/);
    assert.match(sql, /bm\.nguoi_lien_he_khan_cap/);
    return { rows: [{ id: 4, email: 'baomau@example.test', trang_thai: 'DANG_HOAT_DONG' }] };
  };

  const ketQua = await goi('/api/quan-ly/bao-mau');

  assert.equal(ketQua.status, 200);
  assert.equal(ketQua.body[0].trang_thai, 'DANG_HOAT_DONG');
});

test('POST bảo mẫu tạo tài khoản BAO_MAU và hồ sơ trong cùng giao dịch', async () => {
  const cacLenh = [];
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      cacLenh.push({ sql, params });
      if (/INSERT INTO nguoi_dung/.test(sql)) {
        assert.match(sql, /'BAO_MAU'/);
        return { rows: [{ id: 41, email: params[0], ho_ten: params[2], sdt: params[3] }] };
      }
      if (/INSERT INTO bao_mau/.test(sql)) {
        return { rows: [{
          id: 8,
          nguoi_dung_id: params[0],
          ngay_vao_lam: params[1],
          trang_thai: params[2],
          chung_chi_so_cuu: params[5],
          ma_cccd: params[7],
        }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });

  const ketQua = await goi('/api/quan-ly/bao-mau', {
    method: 'POST',
    body: JSON.stringify({
      email: 'bao.mau@example.test',
      matKhau: 'matkhau123',
      hoTen: 'Lê Bảo Mẫu',
      ngayVaoLam: '2025-08-01',
      chungChiSoCuu: 'Sơ cứu cơ bản',
      maCccd: '079123456789',
      ngayCapCccd: '2024-01-02',
      hanCccd: '2034-01-02',
    }),
  });

  assert.equal(ketQua.status, 201);
  assert.equal(ketQua.body.vai_tro, undefined);
  assert.equal(ketQua.body.email, 'bao.mau@example.test');
  assert.equal(ketQua.body.ma_cccd, '079123456789');
  assert.equal(cacLenh.length, 2);
  assert.match(cacLenh[1].sql, /INSERT INTO bao_mau/);
  assert.deepEqual(cacLenh[1].params.slice(7), [
    '079123456789',
    '2024-01-02',
    '2034-01-02',
  ]);
});

test('PUT bảo mẫu cập nhật email và chuyển trạng thái, email trùng bị từ chối', async () => {
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql, params) => {
      if (/UPDATE bao_mau/.test(sql)) {
        return { rows: [{
          id: 8,
          nguoi_dung_id: 41,
          trang_thai: params[1],
          chung_chi_so_cuu: params[4],
          ma_cccd: params[6],
        }] };
      }
      if (/UPDATE nguoi_dung/.test(sql)) {
        if (params[0] === 'da.dung@example.test') {
          const error = new Error('duplicate email');
          error.code = '23505';
          error.constraint = 'nguoi_dung_email_key';
          throw error;
        }
        return { rows: [{ email: params[0], ho_ten: params[1], sdt: params[2] }] };
      }
      throw new Error(`SQL khong mong doi: ${sql}`);
    },
  });
  const body = {
    email: 'bao.mau.moi@example.test',
    hoTen: 'Lê Bảo Mẫu',
    trangThai: 'NGUNG_HOAT_DONG',
    maCccd: '079123456789',
  };

  const sua = await goi('/api/quan-ly/bao-mau/8', {
    method: 'PUT',
    body: JSON.stringify(body),
  });
  const trung = await goi('/api/quan-ly/bao-mau/8', {
    method: 'PUT',
    body: JSON.stringify({ ...body, email: 'da.dung@example.test' }),
  });

  assert.equal(sua.status, 200);
  assert.equal(sua.body.email, body.email);
  assert.equal(sua.body.trang_thai, 'NGUNG_HOAT_DONG');
  assert.equal(sua.body.ma_cccd, '079123456789');
  assert.equal(trung.status, 409);
});

test('POST bảo mẫu từ chối CCCD sai định dạng trước khi ghi dữ liệu', async () => {
  let soLanGiaoDich = 0;
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    throw new Error('không được ghi khi CCCD sai');
  };

  const ketQua = await goi('/api/quan-ly/bao-mau', {
    method: 'POST',
    body: JSON.stringify({
      email: 'bao.mau@example.test',
      matKhau: 'matkhau123',
      hoTen: 'Lê Bảo Mẫu',
      maCccd: '12345',
    }),
  });

  assert.equal(ketQua.status, 400);
  assert.match(ketQua.body.loi, /CCCD/);
  assert.equal(soLanGiaoDich, 0);
});

test('GET danh sách bảo mẫu chỉ trả ảnh đại diện ký, không lộ CCCD hoặc path', async () => {
  const taoUrlCu = khoLuuTruBaoMau.taoUrlKy;
  let sqlDanhSach = '';
  khoLuuTruBaoMau.taoUrlKy = async () => 'https://private.test/avatar-signed';
  hienTai.truyVan = async (sql) => {
    sqlDanhSach = sql;
    return {
      rows: [{
        id: 8,
        nguoi_dung_id: 41,
        ho_ten: 'Lê Bảo Mẫu',
        email: 'bao.mau@example.test',
        trang_thai: 'DANG_HOAT_DONG',
        anh_chan_dung_path: 'bao-mau/8/anh_chan_dung/secret.jpg',
        so_anh_ho_so: 3,
      }],
    };
  };

  try {
    const ketQua = await goi('/api/quan-ly/bao-mau');
    assert.equal(ketQua.status, 200);
    assert.equal(ketQua.body[0].tai_lieu_urls.anh_chan_dung, 'https://private.test/avatar-signed');
    assert.equal(ketQua.body[0].so_anh_ho_so, 3);
    assert.equal(Object.hasOwn(ketQua.body[0], 'anh_chan_dung_path'), false);
    assert.equal(Object.hasOwn(ketQua.body[0], 'ma_cccd'), false);
    assert.doesNotMatch(sqlDanhSach, /bm\.ma_cccd|bm\.ngay_cap_cccd|bm\.han_cccd/);
  } finally {
    khoLuuTruBaoMau.taoUrlKy = taoUrlCu;
  }
});

test('GET chi tiết bảo mẫu trả CCCD và URL ảnh ký nhưng không trả path', async () => {
  const taoUrlCu = khoLuuTruBaoMau.taoUrlKy;
  khoLuuTruBaoMau.taoUrlKy = async (path) => `https://private.test/${path}`;
  hienTai.truyVan = async () => ({
    rows: [{
      id: 8,
      nguoi_dung_id: 41,
      ho_ten: 'Lê Bảo Mẫu',
      email: 'bao.mau@example.test',
      ma_cccd: '079123456789',
      ngay_cap_cccd: '2024-01-02',
      han_cccd: '2034-01-02',
      anh_chan_dung_path: 'bao-mau/8/anh_chan_dung/avatar.jpg',
      cccd_truoc_path: 'bao-mau/8/cccd_truoc/front.jpg',
      cccd_sau_path: null,
      chung_chi_so_cuu_path: null,
    }],
  });

  try {
    const ketQua = await goi('/api/quan-ly/bao-mau/8');
    assert.equal(ketQua.status, 200);
    assert.equal(ketQua.body.ma_cccd, '079123456789');
    assert.deepEqual(ketQua.body.tai_lieu_urls, {
      anh_chan_dung: 'https://private.test/bao-mau/8/anh_chan_dung/avatar.jpg',
      cccd_truoc: 'https://private.test/bao-mau/8/cccd_truoc/front.jpg',
    });
    assert.equal(Object.hasOwn(ketQua.body, 'cccd_truoc_path'), false);
  } finally {
    khoLuuTruBaoMau.taoUrlKy = taoUrlCu;
  }
});

test('POST ảnh hồ sơ bảo mẫu lưu path và không lộ đường dẫn trả về', async () => {
  const taiLenCu = khoLuuTruBaoMau.taiLenBaoMau;
  const taoUrlCu = khoLuuTruBaoMau.taoUrlKy;
  const xoaCu = khoLuuTruBaoMau.xoa;
  const duLieuTaiLen = [];
  const cacLenh = [];
  khoLuuTruBaoMau.taiLenBaoMau = async (input) => {
    duLieuTaiLen.push(input);
    return 'bao-mau/8/cccd_truoc/new.jpg';
  };
  khoLuuTruBaoMau.taoUrlKy = async () => 'https://private.test/signed';
  khoLuuTruBaoMau.xoa = async () => {};
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (sql.includes('SELECT cccd_truoc_path')) return { rows: [{ path: null }] };
    return { rows: [{ id: 8 }] };
  };

  try {
    const response = await fetch(
      `${baseUrl}/api/quan-ly/bao-mau/8/tai-lieu/cccd_truoc`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${TOKEN}`,
          'Content-Type': 'image/jpeg',
        },
        body: Buffer.from([0xff, 0xd8, 0xff, 1]),
      },
    );
    const body = await response.json();
    assert.equal(response.status, 200);
    assert.deepEqual(body, { url: 'https://private.test/signed' });
    assert.equal(duLieuTaiLen[0].baoMauId, '8');
    assert.equal(duLieuTaiLen[0].loai, 'cccd_truoc');
    assert.equal(cacLenh[1].params[0], 'bao-mau/8/cccd_truoc/new.jpg');
  } finally {
    khoLuuTruBaoMau.taiLenBaoMau = taiLenCu;
    khoLuuTruBaoMau.taoUrlKy = taoUrlCu;
    khoLuuTruBaoMau.xoa = xoaCu;
  }
});

test('không thể tạo phân công mới cho bảo mẫu ngừng hoạt động', async () => {
  let daChenTuyen = false;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (sql.includes('SELECT trang_thai FROM tai_xe')) {
        return { rows: [{ trang_thai: 'DANG_HOAT_DONG' }] };
      }
      if (sql.includes('SELECT trang_thai FROM bao_mau')) {
        return { rows: [{ trang_thai: 'NGUNG_HOAT_DONG' }] };
      }
      if (sql.includes('INSERT INTO tuyen')) daChenTuyen = true;
      return { rows: [] };
    },
  });

  const ketQua = await goi('/api/quan-ly/tuyen', {
    method: 'POST',
    body: JSON.stringify({
      tenTuyen: 'Tuyến mới',
      xeId: 1,
      taiXeId: 5,
      baoMauId: 8,
    }),
  });

  assert.equal(ketQua.status, 400);
  assert.match(ketQua.body.loi, /bảo mẫu đã ngừng hoạt động/);
  assert.equal(daChenTuyen, false);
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
  ['GET', '/api/quan-ly/tai-xe/1'],
  ['GET', '/api/quan-ly/tai-xe/1/tai-lieu/cccd_truoc'],
  ['POST', '/api/quan-ly/tai-xe/1/tai-lieu/cccd_truoc'],
  ['DELETE', '/api/quan-ly/tai-xe/1/tai-lieu/cccd_truoc'],
  ['POST', '/api/quan-ly/tai-xe'],
  ['PUT', '/api/quan-ly/tai-xe/1'],
  ['DELETE', '/api/quan-ly/tai-xe/1'],
];
const DS_ROUTE_CRUD_BAO_MAU = [
  ['GET', '/api/quan-ly/bao-mau'],
  ['GET', '/api/quan-ly/bao-mau/1'],
  ['GET', '/api/quan-ly/bao-mau/1/tai-lieu/cccd_truoc'],
  ['POST', '/api/quan-ly/bao-mau/1/tai-lieu/cccd_truoc'],
  ['DELETE', '/api/quan-ly/bao-mau/1/tai-lieu/cccd_truoc'],
  ['POST', '/api/quan-ly/bao-mau'],
  ['PUT', '/api/quan-ly/bao-mau/1'],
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
      { id: 1, vaiTro },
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
    for (const [method, duongDan] of DS_ROUTE_CRUD_BAO_MAU) {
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

test('POST tài xế từ chối thông tin CCCD sai trước khi ghi dữ liệu', async () => {
  let soLanGiaoDich = 0;
  hienTai.trongGiaoDich = async () => {
    soLanGiaoDich += 1;
    return { rows: [] };
  };

  const kq = await goi('/api/quan-ly/tai-xe', {
    method: 'POST',
    body: JSON.stringify({
      email: 'driver@example.test',
      matKhau: 'secret1',
      hoTen: 'Tài xế thử',
      soGplx: '123456',
      maCccd: '1234',
    }),
  });

  assert.equal(kq.status, 400);
  assert.match(kq.body.loi, /CCCD/);
  assert.equal(soLanGiaoDich, 0);
});

test('không gắn tài xế ngừng hoạt động vào tuyến mới nhưng vẫn giữ phân công cũ', async () => {
  let daChenTuyen = false;
  let daKiemTraTaiXe = false;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (sql.includes('SELECT trang_thai FROM tai_xe')) {
        daKiemTraTaiXe = true;
        return { rows: [{ trang_thai: 'NGUNG_HOAT_DONG' }] };
      }
      if (sql.includes('INSERT INTO tuyen')) {
        daChenTuyen = true;
        return { rows: [{ id: 8 }] };
      }
      return { rows: [] };
    },
  });

  const tao = await goi('/api/quan-ly/tuyen', {
    method: 'POST',
    body: JSON.stringify({ tenTuyen: 'Tuyến mới', xeId: 1, taiXeId: 5 }),
  });
  assert.equal(tao.status, 400);
  assert.match(tao.body.loi, /ngừng hoạt động/);
  assert.equal(daKiemTraTaiXe, true);
  assert.equal(daChenTuyen, false);

  let daCapNhatTuyen = false;
  hienTai.trongGiaoDich = async (callback) => callback({
    query: async (sql) => {
      if (sql.includes('SELECT tai_xe_id, bao_mau_id FROM tuyen')) {
        return { rows: [{ tai_xe_id: 5, bao_mau_id: null }] };
      }
      if (sql.includes('SELECT trang_thai FROM tai_xe')) {
        return { rows: [{ trang_thai: 'NGUNG_HOAT_DONG' }] };
      }
      if (sql.startsWith('UPDATE tuyen')) {
        daCapNhatTuyen = true;
        return { rows: [{ id: 2, tai_xe_id: 5 }] };
      }
      throw new Error(`Unexpected SQL: ${sql}`);
    },
  });
  const doiTaiXe = await goi('/api/quan-ly/tuyen/2', {
    method: 'PUT',
    body: JSON.stringify({ tenTuyen: 'Tuyến cũ', xeId: 1, taiXeId: 6 }),
  });
  assert.equal(doiTaiXe.status, 400);
  assert.equal(daCapNhatTuyen, false);

  const sua = await goi('/api/quan-ly/tuyen/2', {
    method: 'PUT',
    body: JSON.stringify({ tenTuyen: 'Tuyến cũ', xeId: 1, taiXeId: 5 }),
  });
  assert.equal(sua.status, 200);
  assert.equal(sua.body.tai_xe_id, 5);
});

test('GET hồ sơ tài xế chỉ trả URL ký hạn ngắn, không lộ đường dẫn object', async () => {
  const taoUrlCu = khoLuuTruTaiXe.taoUrlKy;
  khoLuuTruTaiXe.taoUrlKy = async (path) => `https://private.test/${path}`;
  hienTai.truyVan = async () => ({
    rows: [{
      id: 9,
      nguoi_dung_id: 3,
      email: 'driver@example.test',
      ho_ten: 'Tài xế thử',
      sdt: '0900000000',
      so_gplx: '123456',
      han_gplx: null,
      trang_thai: 'DANG_HOAT_DONG',
      anh_chan_dung_path: 'tai-xe/9/anh_chan_dung/secret.jpg',
      cccd_truoc_path: null,
      cccd_sau_path: null,
      gplx_truoc_path: null,
      gplx_sau_path: null,
    }],
  });
  try {
    const kq = await goi('/api/quan-ly/tai-xe/9');
    assert.equal(kq.status, 200);
    assert.equal(kq.body.tai_lieu_urls.anh_chan_dung, 'https://private.test/tai-xe/9/anh_chan_dung/secret.jpg');
    assert.equal(Object.hasOwn(kq.body, 'anh_chan_dung_path'), false);
  } finally {
    khoLuuTruTaiXe.taoUrlKy = taoUrlCu;
  }
});

test('GET danh sách không trả số CCCD hoặc đường dẫn lưu trữ nội bộ', async () => {
  const taoUrlCu = khoLuuTruTaiXe.taoUrlKy;
  let sqlDanhSach = '';
  khoLuuTruTaiXe.taoUrlKy = async () => 'https://files.test/signed-photo';
  hienTai.truyVan = async (sql) => {
    sqlDanhSach = sql;
    return {
      rows: [{
        id: 9,
        nguoi_dung_id: 3,
        email: 'driver@example.test',
        ho_ten: 'Tài xế thử',
        so_gplx: '123456',
        trang_thai: 'DANG_HOAT_DONG',
        co_cccd: true,
        so_anh_ho_so: 2,
        anh_chan_dung_path: 'tai-xe/9/anh_chan_dung/private.jpg',
      }],
    };
  };
  try {
    const kq = await goi('/api/quan-ly/tai-xe');
    assert.equal(kq.status, 200);
    assert.equal(kq.body[0].co_cccd, true);
    assert.equal(kq.body[0].so_anh_ho_so, 2);
    assert.equal(Object.hasOwn(kq.body[0], 'anh_chan_dung_path'), false);
    assert.equal(JSON.stringify(kq.body).includes('ma_cccd'), false);
    assert.equal(JSON.stringify(kq.body).includes('private.jpg'), false);
    assert.equal(sqlDanhSach.includes('tx.ma_cccd,'), false);
  } finally {
    khoLuuTruTaiXe.taoUrlKy = taoUrlCu;
  }
});

test('POST ảnh CCCD lưu object rồi ghi đúng path vào hồ sơ', async () => {
  const taiLenCu = khoLuuTruTaiXe.taiLen;
  const taoUrlCu = khoLuuTruTaiXe.taoUrlKy;
  const xoaCu = khoLuuTruTaiXe.xoa;
  const lenDaNhan = [];
  const cacLenh = [];
  khoLuuTruTaiXe.taiLen = async (input) => {
    lenDaNhan.push(input);
    return 'tai-xe/9/cccd_truoc/new.jpg';
  };
  khoLuuTruTaiXe.taoUrlKy = async () => 'https://files.test/signed';
  khoLuuTruTaiXe.xoa = async () => {};
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (sql.includes('SELECT cccd_truoc_path')) return { rows: [{ path: null }] };
    return { rows: [] };
  };

  try {
    const response = await fetch(`${baseUrl}/api/quan-ly/tai-xe/9/tai-lieu/cccd_truoc`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${TOKEN}`,
        'Content-Type': 'image/jpeg',
      },
      body: Buffer.from([0xff, 0xd8, 0xff, 1]),
    });
    const body = await response.json();

    assert.equal(response.status, 200);
    assert.equal(body.url, 'https://files.test/signed');
    assert.equal(lenDaNhan.length, 1);
    assert.equal(lenDaNhan[0].mimeType, 'image/jpeg');
    assert.deepEqual([...lenDaNhan[0].noiDung], [0xff, 0xd8, 0xff, 1]);
    assert.equal(cacLenh[1].params[0], 'tai-xe/9/cccd_truoc/new.jpg');
  } finally {
    khoLuuTruTaiXe.taiLen = taiLenCu;
    khoLuuTruTaiXe.taoUrlKy = taoUrlCu;
    khoLuuTruTaiXe.xoa = xoaCu;
  }
});

test('POST tài liệu từ chối dữ liệu không khớp MIME trước khi gọi kho hoặc DB', async () => {
  let soLanGoiDb = 0;
  let soLanTaiLen = 0;
  const taiLenCu = khoLuuTruTaiXe.taiLen;
  khoLuuTruTaiXe.taiLen = async () => {
    soLanTaiLen += 1;
    return 'should-not-upload';
  };
  hienTai.truyVan = async () => {
    soLanGoiDb += 1;
    return { rows: [] };
  };
  try {
    const response = await fetch(`${baseUrl}/api/quan-ly/tai-xe/9/tai-lieu/cccd_truoc`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${TOKEN}`,
        'Content-Type': 'image/png',
      },
      body: Buffer.from('not an image'),
    });
    assert.equal(response.status, 400);
    assert.equal(soLanGoiDb, 0);
    assert.equal(soLanTaiLen, 0);
  } finally {
    khoLuuTruTaiXe.taiLen = taiLenCu;
  }
});

test('POST ảnh xóa object mới khi cập nhật metadata DB thất bại', async () => {
  const taiLenCu = khoLuuTruTaiXe.taiLen;
  const taoUrlCu = khoLuuTruTaiXe.taoUrlKy;
  const xoaCu = khoLuuTruTaiXe.xoa;
  const cacPathDaXoa = [];
  khoLuuTruTaiXe.taiLen = async () => 'tai-xe/9/cccd_truoc/new.jpg';
  khoLuuTruTaiXe.taoUrlKy = async () => 'https://files.test/signed';
  khoLuuTruTaiXe.xoa = async (path) => cacPathDaXoa.push(path);
  hienTai.truyVan = async (sql) => {
    if (sql.includes('SELECT cccd_truoc_path')) return { rows: [{ path: null }] };
    throw new Error('database write failed');
  };

  try {
    const response = await fetch(`${baseUrl}/api/quan-ly/tai-xe/9/tai-lieu/cccd_truoc`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${TOKEN}`,
        'Content-Type': 'image/jpeg',
      },
      body: Buffer.from([0xff, 0xd8, 0xff, 1]),
    });
    assert.equal(response.status, 500);
    assert.deepEqual(cacPathDaXoa, ['tai-xe/9/cccd_truoc/new.jpg']);
  } finally {
    khoLuuTruTaiXe.taiLen = taiLenCu;
    khoLuuTruTaiXe.taoUrlKy = taoUrlCu;
    khoLuuTruTaiXe.xoa = xoaCu;
  }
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
