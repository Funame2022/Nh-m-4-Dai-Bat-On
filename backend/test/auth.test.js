const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const bcrypt = require('bcryptjs');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = { truyVan: async () => ({ rows: [] }) };
const SESSION_ID = '11111111-1111-4111-8111-111111111111';
const gioiHanDangNhapGia = { soLanThatBai: 0, biChanDen: null };
const xacThucGia = {
  coTaiKhoan: true,
  dangHoatDong: true,
  authVersion: 0,
  vaiTro: null,
  loi: null,
};
const fakeDb = {
  truyVan: (sql, params) => {
    if (/SELECT MAX\(bi_chan_den\)/.test(sql)) {
      return Promise.resolve({ rows: [{ bi_chan_den: gioiHanDangNhapGia.biChanDen }] });
    }
    if (/INSERT INTO gioi_han_dang_nhap/.test(sql)) {
      gioiHanDangNhapGia.soLanThatBai += 1;
      if (gioiHanDangNhapGia.soLanThatBai >= 5) {
        gioiHanDangNhapGia.biChanDen = new Date(Date.now() + 15 * 60 * 1000);
      }
      return Promise.resolve({ rows: [] });
    }
    if (/DELETE FROM gioi_han_dang_nhap/.test(sql)) {
      gioiHanDangNhapGia.soLanThatBai = 0;
      gioiHanDangNhapGia.biChanDen = null;
      return Promise.resolve({ rows: [] });
    }
    if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
      return Promise.resolve({
        rows: [{
          id: params[0],
          thu_hoi_luc: null,
          het_han_luc: new Date(Date.now() + 60 * 60 * 1000),
          lan_hoat_dong_luc: new Date(),
        }],
      });
    }
    if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
      return Promise.resolve({ rows: [] });
    }
    if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
      if (xacThucGia.loi) return Promise.reject(xacThucGia.loi);
      if (
        !xacThucGia.coTaiKhoan ||
        !xacThucGia.dangHoatDong ||
        (xacThucGia.vaiTro && xacThucGia.vaiTro !== params[1])
      ) {
        return Promise.resolve({ rows: [] });
      }
      return Promise.resolve({
        rows: [{
          vai_tro: xacThucGia.vaiTro || params[1],
          dang_hoat_dong: xacThucGia.dangHoatDong,
          auth_version: xacThucGia.authVersion,
        }],
      });
    }
    return hienTai.truyVan(sql, params);
  },
};
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: fakeDb,
};

const socketCalls = { revokedSessionIds: [], revokedUserIds: [] };
const giamSatSocket = require('../src/giamSatSocket');
giamSatSocket.dongCacPhien = (sessionIds) =>
  socketCalls.revokedSessionIds.push(...sessionIds);
giamSatSocket.dongPhienNguoiDung = (userId) =>
  socketCalls.revokedUserIds.push(Number(userId));

const authRouter = require('../src/routes/auth');
const TOKEN = jwt.sign({
  id: 4,
  vaiTro: 'QUAN_LY',
  authVersion: 0,
  sid: SESSION_ID,
}, process.env.JWT_SECRET);
const matKhauCu = 'MatKhauCu123!';
let hashCu;
let server;
let baseUrl;

before(async () => {
  hashCu = await bcrypt.hash(matKhauCu, 4);
  const app = express();
  app.use(express.json());
  app.use('/api/auth', authRouter);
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
  socketCalls.revokedSessionIds.length = 0;
  socketCalls.revokedUserIds.length = 0;
  gioiHanDangNhapGia.soLanThatBai = 0;
  gioiHanDangNhapGia.biChanDen = null;
  hienTai.truyVan = async () => ({ rows: [] });
  xacThucGia.coTaiKhoan = true;
  xacThucGia.dangHoatDong = true;
  xacThucGia.authVersion = 0;
  xacThucGia.vaiTro = null;
  xacThucGia.loi = null;
});

async function goi(duongDan, body) {
  const response = await fetch(baseUrl + duongDan, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${TOKEN}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}

test('PATCH /toi giới hạn tên và không gọi dữ liệu với input sai', async () => {
  let soLanGoiDb = 0;
  hienTai.truyVan = async () => {
    soLanGoiDb += 1;
    return { rows: [] };
  };

  for (const hoTen of ['', ' '.repeat(3), 'x'.repeat(121)]) {
    const ketQua = await goi('/api/auth/toi', { hoTen });
    assert.equal(ketQua.status, 400);
  }
  assert.equal(soLanGoiDb, 0);
});

test('PATCH /toi lưu tên đã chuẩn hóa và chỉ trả thông tin hồ sơ', async () => {
  let truyVanGoi;
  hienTai.truyVan = async (sql, params) => {
    truyVanGoi = { sql, params };
    return {
      rows: [{ id: 4, email: 'admin@example.com', ho_ten: 'Quản trị viên', vai_tro: 'QUAN_LY' }],
    };
  };

  const ketQua = await goi('/api/auth/toi', { hoTen: '  Quản trị viên  ' });

  assert.equal(ketQua.status, 200);
  assert.deepEqual(truyVanGoi.params, ['Quản trị viên', 4]);
  assert.match(truyVanGoi.sql, /UPDATE nguoi_dung SET ho_ten/);
  assert.equal(ketQua.body.ho_ten, 'Quản trị viên');
  assert.equal(ketQua.body.mat_khau_hash, undefined);
});

test('PATCH /mat-khau từ chối mật khẩu hiện tại sai', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql) => {
    cacLenh.push(sql);
    return { rows: [{ mat_khau_hash: hashCu }] };
  };

  const ketQua = await goi('/api/auth/mat-khau', {
    matKhauHienTai: 'khong-dung',
    matKhauMoi: 'MatKhauMoi123!',
  });

  assert.equal(ketQua.status, 400);
  assert.match(ketQua.body.loi, /không đúng/);
  assert.equal(cacLenh.length, 1);
});

test('PATCH /mat-khau kiểm tra mật khẩu mới và chỉ lưu hash sau khi xác minh', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (/SELECT mat_khau_hash/.test(sql)) {
      return { rows: [{ mat_khau_hash: hashCu }] };
    }
    if (/WITH doi_mat_khau AS/.test(sql)) {
      return {
        rows: [{
          nguoi_dung_id: 4,
          phien_ids: [SESSION_ID, '22222222-2222-4222-8222-222222222222'],
        }],
      };
    }
    return { rows: [] };
  };

  const inputSai = await goi('/api/auth/mat-khau', {
    matKhauHienTai: matKhauCu,
    matKhauMoi: 'ngan',
  });
  assert.equal(inputSai.status, 400);
  assert.equal(cacLenh.length, 0);

  const ketQua = await goi('/api/auth/mat-khau', {
    matKhauHienTai: matKhauCu,
    matKhauMoi: 'MatKhauMoi123!',
  });

  assert.equal(ketQua.status, 200);
  assert.equal(cacLenh.length, 2);
  assert.match(cacLenh[1].sql, /UPDATE nguoi_dung\s+SET mat_khau_hash/);
  assert.equal(cacLenh[1].params[1], 4);
  assert.notEqual(cacLenh[1].params[0], 'MatKhauMoi123!');
  assert.equal(await bcrypt.compare('MatKhauMoi123!', cacLenh[1].params[0]), true);
  assert.match(cacLenh[1].sql, /auth_version = auth_version \+ 1/);
  assert.match(cacLenh[1].sql, /UPDATE phien_dang_nhap/);
  assert.deepEqual(socketCalls.revokedSessionIds, [
    SESSION_ID,
    '22222222-2222-4222-8222-222222222222',
  ]);
  assert.deepEqual(socketCalls.revokedUserIds, [4]);
  assert.equal(ketQua.body.canDangNhapLai, true);
});

test('đăng nhập không tiết lộ tài khoản có tồn tại khi sai mật khẩu', async () => {
  let truyVanGoiTaiKhoan;
  hienTai.truyVan = async (sql, params) => {
    if (/SELECT \* FROM nguoi_dung/.test(sql)) {
      truyVanGoiTaiKhoan = { sql, params };
    }
    return { rows: [] };
  };

  const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'da-vo-hieu@example.com', matKhau: 'MatKhau123!' }),
  });

  assert.equal(response.status, 401);
  const body = await response.json();
  assert.equal(body.maLoi, 'SAI_THONG_TIN_DANG_NHAP');
  assert.equal(body.loi, 'Email hoặc mật khẩu không đúng.');
  assert.equal(truyVanGoiTaiKhoan.params[0], 'da-vo-hieu@example.com');
  assert.doesNotMatch(truyVanGoiTaiKhoan.sql, /dang_hoat_dong/);
});

test('đăng nhập thành công tạo phiên mới và JWT chỉ mang sid, không lộ metadata nhạy cảm', async () => {
  let paramsTaoPhien;
  hienTai.truyVan = async (sql, params) => {
    if (/SELECT \* FROM nguoi_dung/.test(sql)) {
      return {
        rows: [{
          id: 12,
          email: 'admin@example.com',
          mat_khau_hash: hashCu,
          ho_ten: 'Admin',
          vai_tro: 'QUAN_LY',
          auth_version: 3,
          dang_hoat_dong: true,
        }],
      };
    }
    if (/WITH phien AS/.test(sql)) paramsTaoPhien = params;
    return { rows: [] };
  };

  const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: 'admin@example.com',
      matKhau: matKhauCu,
      ungDung: 'ADMIN',
      nenTang: 'android',
    }),
  });
  const body = await response.json();
  const claims = jwt.decode(body.token);

  assert.equal(response.status, 200);
  assert.match(claims.sid, /^[0-9a-f-]{36}$/i);
  assert.equal(claims.authVersion, 3);
  assert.equal(paramsTaoPhien[0], claims.sid);
  assert.equal(paramsTaoPhien[1], 12);
  assert.equal(paramsTaoPhien[2], 3);
  assert.equal(paramsTaoPhien[3], 'ADMIN');
  assert.equal(paramsTaoPhien[4], 'android');
  assert.equal(paramsTaoPhien[5], null);
  assert.equal(paramsTaoPhien[6], null);
  assert.match(paramsTaoPhien[7], /^[0-9a-f]{64}$/);
  assert.equal(paramsTaoPhien.includes('admin@example.com'), false);
  assert.equal(paramsTaoPhien.includes(matKhauCu), false);
});

test('đăng nhập bị giới hạn sau năm lần sai và trả Retry-After', async () => {
  hienTai.truyVan = async () => ({ rows: [] });
  async function dangNhap() {
    const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: 'limited@example.com',
        matKhau: 'sai-mat-khau',
        ungDung: 'CLIENT',
      }),
    });
    return response;
  }

  for (let attempt = 0; attempt < 5; attempt += 1) {
    assert.equal((await dangNhap()).status, 401);
  }
  const limited = await dangNhap();
  assert.equal(limited.status, 429);
  assert.equal((await limited.json()).maLoi, 'DANG_NHAP_BI_GIOI_HAN');
  assert.ok(Number(limited.headers.get('retry-after')) > 0);
});

test('đăng nhập chuẩn hóa email trước khi truy vấn', async () => {
  let thamSo;
  hienTai.truyVan = async (sql, params) => {
    if (/SELECT \* FROM nguoi_dung/.test(sql)) thamSo = params;
    return { rows: [] };
  };

  const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: '  Admin@Example.COM ',
      matKhau: 'sai-mat-khau',
    }),
  });

  assert.equal(response.status, 401);
  assert.deepEqual(thamSo, ['admin@example.com']);
});

test('đăng nhập tìm được email legacy có chữ hoa và khoảng trắng', async () => {
  let sqlTruyVan;
  hienTai.truyVan = async (sql, [email]) => {
    if (/SELECT \* FROM nguoi_dung/.test(sql)) sqlTruyVan = sql;
    if (!/lower\(btrim\(email\)\)\s*=\s*\$1/.test(sql) || email !== 'admin@example.com') {
      return { rows: [] };
    }
    return {
      rows: [{
        id: 12,
        email: '  Admin@Example.COM  ',
        mat_khau_hash: hashCu,
        ho_ten: 'Quản trị viên',
        sdt: null,
        vai_tro: 'QUAN_LY',
        dang_hoat_dong: true,
      }],
    };
  };

  const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: '  Admin@Example.COM ',
      matKhau: matKhauCu,
    }),
  });

  assert.equal(response.status, 200);
  assert.match(sqlTruyVan, /lower\(btrim\(email\)\)\s*=\s*\$1/);
});

test('đăng nhập tài khoản bị khóa chỉ báo khóa sau khi mật khẩu đúng', async () => {
  hienTai.truyVan = async (_sql, [email]) => ({
    rows: email === 'missing@example.com'
      ? []
      : [{
          id: 7,
          email,
          mat_khau_hash: hashCu,
          ho_ten: 'Nhân viên khóa',
          sdt: '',
          vai_tro: 'TAI_XE',
          dang_hoat_dong: false,
        }],
  });

  async function dangNhap(email, matKhau) {
    const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, matKhau, ungDung: 'CLIENT' }),
    });
    return { status: response.status, body: await response.json() };
  }

  const khoa = await dangNhap('locked@example.com', matKhauCu);
  const saiMatKhau = await dangNhap('locked@example.com', 'sai-mat-khau');
  const khongTonTai = await dangNhap('missing@example.com', 'sai-mat-khau');

  assert.equal(khoa.status, 403);
  assert.equal(khoa.body.maLoi, 'TAI_KHOAN_BI_KHOA');
  assert.match(khoa.body.loi, /đã bị khóa/);
  assert.equal(saiMatKhau.status, 401);
  assert.equal(saiMatKhau.body.maLoi, 'SAI_THONG_TIN_DANG_NHAP');
  assert.deepEqual(saiMatKhau.body, khongTonTai.body);
});

test('ứng dụng Admin nhận quản lý và nhân viên nhưng không nhận phụ huynh', async () => {
  const rolesByEmail = {
    'manager@example.com': 'QUAN_LY',
    'driver@example.com': 'TAI_XE',
    'caregiver@example.com': 'BAO_MAU',
    'parent@example.com': 'PHU_HUYNH',
  };
  hienTai.truyVan = async (_sql, [email]) => ({
    rows: rolesByEmail[email]
      ? [{
          id: 12,
          email,
          mat_khau_hash: hashCu,
          ho_ten: email,
          vai_tro: rolesByEmail[email],
          dang_hoat_dong: true,
        }]
      : [],
  });

  async function dangNhap(email, ungDung) {
    const response = await fetch(`${baseUrl}/api/auth/dang-nhap`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, matKhau: matKhauCu, ungDung }),
    });
    return { status: response.status, body: await response.json() };
  }

  for (const email of [
    'manager@example.com',
    'driver@example.com',
    'caregiver@example.com',
  ]) {
    assert.equal((await dangNhap(email, 'ADMIN')).status, 200);
  }
  const parentInAdmin = await dangNhap('parent@example.com', 'ADMIN');
  assert.equal(parentInAdmin.status, 403);
  assert.equal(parentInAdmin.body.maLoi, 'SAI_UNG_DUNG');
  assert.equal((await dangNhap('driver@example.com', 'CLIENT')).status, 200);
  assert.equal((await dangNhap('manager@example.com', 'CLIENT')).status, 403);
});

test('đăng nhập cấp thời hạn JWT theo vai trò', async () => {
  const cu = {
    parent: process.env.JWT_PARENT_EXPIRES,
    staff: process.env.JWT_STAFF_EXPIRES,
    admin: process.env.JWT_ADMIN_EXPIRES,
  };
  process.env.JWT_PARENT_EXPIRES = '7d';
  process.env.JWT_STAFF_EXPIRES = '12h';
  process.env.JWT_ADMIN_EXPIRES = '7d';

  try {
    const cases = [
      ['PHU_HUYNH', 7 * 24 * 3600],
      ['TAI_XE', 12 * 3600],
      ['BAO_MAU', 12 * 3600],
      ['QUAN_LY', 7 * 24 * 3600],
    ];
    for (const [vaiTro, seconds] of cases) {
      hienTai.truyVan = async () => ({
        rows: [{
          id: 1,
          email: 'test@example.com',
          mat_khau_hash: hashCu,
          ho_ten: 'Người dùng kiểm thử',
          sdt: '',
          vai_tro: vaiTro,
          dang_hoat_dong: true,
        }],
      });
      const response = await fetch(baseUrl + '/api/auth/dang-nhap', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: 'test@example.com', matKhau: matKhauCu }),
      });
      assert.equal(response.status, 200);
      const body = await response.json();
      const decoded = jwt.decode(body.token);
      assert.equal(decoded.vaiTro, vaiTro);
      assert.equal(decoded.exp - decoded.iat, seconds);
    }
  } finally {
    for (const [key, value] of Object.entries({
      JWT_PARENT_EXPIRES: cu.parent,
      JWT_STAFF_EXPIRES: cu.staff,
      JWT_ADMIN_EXPIRES: cu.admin,
    })) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});

async function layToi() {
  const response = await fetch(baseUrl + '/api/auth/toi', {
    headers: { Authorization: `Bearer ${TOKEN}` },
  });
  return { status: response.status, body: await response.json().catch(() => null) };
}

test('token còn hạn của tài khoản đã vô hiệu hóa bị từ chối 401', async () => {
  let soLanTruyVanNghiepVu = 0;
  hienTai.truyVan = async () => {
    soLanTruyVanNghiepVu += 1;
    return { rows: [] };
  };
  xacThucGia.dangHoatDong = false;

  const kq = await layToi();

  assert.equal(kq.status, 401);
  assert.equal(soLanTruyVanNghiepVu, 0);
});

test('token còn hạn của tài khoản đang hoạt động vẫn được chấp nhận', async () => {
  hienTai.truyVan = async () => ({
    rows: [{ id: 4, email: 'admin@example.com', ho_ten: 'Quản trị viên', vai_tro: 'QUAN_LY' }],
  });

  const kq = await layToi();

  assert.equal(kq.status, 200);
  assert.equal(kq.body.id, 4);
});

test('JWT legacy không có sid vẫn dùng được qua auth_version hiện có', async () => {
  const statements = [];
  hienTai.truyVan = async (sql) => {
    statements.push(sql);
    return { rows: [] };
  };
  const legacyToken = jwt.sign(
    { id: 4, vaiTro: 'QUAN_LY', authVersion: 0 },
    process.env.JWT_SECRET,
  );
  const legacyResponse = await fetch(baseUrl + '/api/auth/toi', {
    headers: { Authorization: `Bearer ${legacyToken}` },
  });
  assert.equal(legacyResponse.status, 200);
  assert.equal(
    statements.some((sql) => /phien_dang_nhap/.test(sql)),
    false,
    'middleware không được truy vấn bảng phiên trên mỗi request',
  );
});

test('lịch sử phiên chỉ truy vấn user hiện tại và giới hạn phân trang', async () => {
  let truyVanGoi;
  hienTai.truyVan = async (sql, params) => {
    if (/SELECT s\.id::text, s\.ung_dung/.test(sql)) {
      truyVanGoi = { sql, params };
      return {
        rows: [
          { id: SESSION_ID, hien_tai: true },
          { id: '22222222-2222-4222-8222-222222222222', hien_tai: false },
        ],
      };
    }
    return { rows: [] };
  };

  const response = await fetch(
    `${baseUrl}/api/auth/phien-dang-nhap?page=1&limit=1`,
    { headers: { Authorization: `Bearer ${TOKEN}` } },
  );
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(truyVanGoi.params[0], 4);
  assert.equal(truyVanGoi.params[1], SESSION_ID);
  assert.equal(truyVanGoi.params[2], 2);
  assert.equal(truyVanGoi.params[3], 0);
  assert.match(truyVanGoi.sql, /WHERE s\.nguoi_dung_id = \$1/);
  assert.equal(body.items.length, 1);
  assert.equal(body.hasMore, true);
});

test('thu hồi một phiên chỉ cập nhật phiên thuộc tài khoản hiện tại', async () => {
  let revokeSql;
  let revokeParams;
  hienTai.truyVan = async (sql, params) => {
    if (/WITH thu_hoi AS/.test(sql)) {
      revokeSql = sql;
      revokeParams = params;
      return { rows: [{ id: SESSION_ID }] };
    }
    return { rows: [] };
  };

  const response = await fetch(
    `${baseUrl}/api/auth/phien-dang-nhap/${SESSION_ID}`,
    {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${TOKEN}` },
    },
  );

  assert.equal(response.status, 200);
  assert.deepEqual(revokeParams, [SESSION_ID, 4]);
  assert.match(revokeSql, /nguoi_dung_id = \$2/);
  assert.match(revokeSql, /THU_HOI_TU_XA/);
  assert.deepEqual(socketCalls.revokedSessionIds, [SESSION_ID]);
});

test('lịch sử đăng nhập lọc theo tài khoản và trạng thái', async () => {
  let historyParams;
  hienTai.truyVan = async (sql, params) => {
    if (/FROM su_kien_bao_mat/.test(sql)) {
      historyParams = params;
      return {
        rows: [{ id: 12, trang_thai: 'THAT_BAI', loai: 'DANG_NHAP_THAT_BAI' }],
      };
    }
    return { rows: [] };
  };

  const response = await fetch(
    `${baseUrl}/api/auth/lich-su-dang-nhap?status=THAT_BAI&page=1&limit=20`,
    { headers: { Authorization: `Bearer ${TOKEN}` } },
  );
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.equal(historyParams[0], 4);
  assert.equal(historyParams[1], 'THAT_BAI');
  assert.equal(body.items.length, 1);
});

test('cảnh báo bảo mật chỉ được cập nhật bởi chủ tài khoản', async () => {
  let alertParams;
  hienTai.truyVan = async (sql, params) => {
    if (/UPDATE canh_bao_bao_mat/.test(sql)) {
      alertParams = params;
      return { rows: [{ id: 7, trang_thai: 'DA_XAC_NHAN' }] };
    }
    return { rows: [] };
  };

  const response = await fetch(
    `${baseUrl}/api/auth/canh-bao-bao-mat/7/xac-nhan`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${TOKEN}` },
    },
  );

  assert.equal(response.status, 200);
  assert.deepEqual(alertParams, ['DA_XAC_NHAN', 7, 4]);
});

test('đăng xuất mọi thiết bị tăng auth_version và ghi nhận phiên bị thu hồi', async () => {
  let sqlThuHoi;
  hienTai.truyVan = async (sql, params) => {
    if (/WITH cap_nhat_tai_khoan AS/.test(sql)) {
      sqlThuHoi = { sql, params };
      return {
        rows: [{ id: 4, auth_version: 1, so_phien_thu_hoi: 3 }],
      };
    }
    return { rows: [] };
  };
  const response = await fetch(
    `${baseUrl}/api/auth/dang-xuat-khac`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${TOKEN}` },
    },
  );
  const body = await response.json();

  assert.equal(response.status, 200);
  assert.deepEqual(sqlThuHoi.params, [4]);
  assert.match(sqlThuHoi.sql, /auth_version = auth_version \+ 1/);
  assert.match(sqlThuHoi.sql, /WHERE nguoi_dung_id = \$1 AND thu_hoi_luc IS NULL/);
  assert.equal(body.canDangNhapLai, true);
  assert.equal(body.soPhienThuHoi, 3);
});

test('token cũ mất hiệu lực khi vai trò tài khoản đã thay đổi', async () => {
  xacThucGia.vaiTro = 'PHU_HUYNH';

  const kq = await layToi();

  assert.equal(kq.status, 401);
});

test('token cũ bị từ chối sau khi auth_version tăng do đặt lại mật khẩu', async () => {
  xacThucGia.authVersion = 1;

  const kq = await layToi();

  assert.equal(kq.status, 401);
  assert.equal(kq.body.maLoi, 'PHIEN_KHONG_HOP_LE');
});

test('lỗi cơ sở dữ liệu khi xác minh tài khoản trả 503 thay vì cho qua', async () => {
  xacThucGia.loi = new Error('mat ket noi');

  const kq = await layToi();

  assert.equal(kq.status, 503);
});
