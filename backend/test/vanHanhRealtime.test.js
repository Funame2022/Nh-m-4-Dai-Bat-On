const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const WebSocket = require('ws');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = { truyVan: async () => ({ rows: [] }) };
const phienGia = {
  coTaiKhoan: true,
  dangHoatDong: true,
  authVersion: 0,
  vaiTro: null,
  loi: null,
};
let phuHuynhDaXuongXe = false;
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: (sql, params) => {
      if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
        if (phienGia.loi) return Promise.reject(phienGia.loi);
        if (!phienGia.coTaiKhoan) return Promise.resolve({ rows: [] });
        return Promise.resolve({
          rows: [{
            vai_tro: phienGia.vaiTro || params[1],
            dang_hoat_dong: phienGia.dangHoatDong,
            auth_version: phienGia.authVersion,
          }],
        });
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return Promise.resolve({ rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] });
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return Promise.resolve({ rows: [] });
      }
      return hienTai.truyVan(sql, params);
    },
    pool: { end: async () => {} },
  },
};

const vanHanhRouter = require('../src/routes/vanHanh');
const { ganKenhGiamSat } = require('../src/giamSatSocket');

let server;
let kenh;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/van-hanh', vanHanhRouter);
  server = http.createServer(app);
  kenh = ganKenhGiamSat(server);
  await new Promise((resolve, reject) => {
    server.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await kenh.dong();
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  phuHuynhDaXuongXe = false;
  phienGia.coTaiKhoan = true;
  phienGia.dangHoatDong = true;
  phienGia.authVersion = 0;
  phienGia.vaiTro = null;
  phienGia.loi = null;
  hienTai.truyVan = async () => ({
    rows: [{
      id: 41,
      chuyen_di_id: 7,
      vi_do: 10.7725,
      kinh_do: 106.698,
      thoi_diem: '2026-11-17T10:20:00.000Z',
    }],
  });
});

function taoToken(vaiTro = 'QUAN_LY') {
  return jwt.sign(
    {
      id: 1,
      vaiTro,
      authVersion: 0,
      sid: '11111111-1111-4111-8111-111111111111',
    },
    process.env.JWT_SECRET,
    { expiresIn: '1h' },
  );
}

function moSocket(token = taoToken()) {
  return new WebSocket(
    `ws://127.0.0.1:${server.address().port}/api/quan-ly/giam-sat/ws`,
    { headers: token ? { Authorization: `Bearer ${token}` } : {} },
  );
}

function taoTokenPhuHuynh(id = 3) {
  return jwt.sign(
    {
      id,
      vaiTro: 'PHU_HUYNH',
      authVersion: 0,
      sid: '11111111-1111-4111-8111-111111111111',
    },
    process.env.JWT_SECRET,
    { expiresIn: '1h' },
  );
}

function moSocketPhuHuynh(hocSinhId, token = taoTokenPhuHuynh()) {
  return new WebSocket(
    `ws://127.0.0.1:${server.address().port}/api/phu-huynh/theo-doi/ws?hocSinhId=${hocSinhId}`,
    { headers: token ? { Authorization: `Bearer ${token}` } : {} },
  );
}

function choKetQuaKetNoi(socket) {
  return new Promise((resolve, reject) => {
    socket.once('unexpected-response', (_request, response) => {
      response.resume();
      socket.terminate();
      resolve(response.statusCode);
    });
    socket.once('open', () => resolve('open'));
    socket.once('error', (error) => {
      if (!socket.listenerCount('unexpected-response')) resolve(error.message);
    });
  });
}

function docTin(socket) {
  return new Promise((resolve, reject) => {
    socket.once('message', (data) => resolve(JSON.parse(data.toString())));
    socket.once('error', reject);
  });
}

function doiDenKhongCoTin(socket, ms = 100) {
  return new Promise((resolve, reject) => {
    const onMessage = () => {
      clearTimeout(timer);
      resolve(false);
    };
    const timer = setTimeout(() => {
      socket.off('message', onMessage);
      resolve(true);
    }, ms);
    socket.once('message', onMessage);
    socket.once('error', reject);
  });
}

async function postGps(chuyenId, viDo = 10.7725, kinhDo = 106.698) {
  return fetch(`${baseUrl}/api/van-hanh/chuyen/${chuyenId}/vi-tri`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${taoToken()}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ viDo, kinhDo }),
  });
}

test('WebSocket yêu cầu token hợp lệ và vai trò QUAN_LY', async () => {
  for (const token of [null, taoToken('TAI_XE')]) {
    const socket = moSocket(token);
    await new Promise((resolve, reject) => {
      socket.once('open', () => reject(new Error('Kết nối không được phép')));
      socket.once('error', resolve);
      socket.once('unexpected-response', resolve);
    });
  }
});

test('WebSocket quản lý bị từ chối khi tài khoản đã vô hiệu hóa hoặc đổi vai trò', async () => {
  phienGia.dangHoatDong = false;
  assert.equal(await choKetQuaKetNoi(moSocket()), 401);

  phienGia.dangHoatDong = true;
  phienGia.vaiTro = 'TAI_XE';
  assert.equal(await choKetQuaKetNoi(moSocket()), 401);
});

test('WebSocket phụ huynh bị từ chối khi tài khoản đã vô hiệu hóa hoặc đổi vai trò', async () => {
  phienGia.dangHoatDong = false;
  assert.equal(await choKetQuaKetNoi(moSocketPhuHuynh(9)), 401);

  phienGia.dangHoatDong = true;
  phienGia.vaiTro = 'QUAN_LY';
  assert.equal(await choKetQuaKetNoi(moSocketPhuHuynh(9)), 401);
});

test('WebSocket trả 503 khi không thể kiểm tra trạng thái tài khoản', async () => {
  phienGia.loi = new Error('mat ket noi');
  assert.equal(await choKetQuaKetNoi(moSocket()), 503);
});

test('WebSocket vẫn cho tài khoản đang hoạt động kết nối', async () => {
  const socket = moSocket();
  const tinKetNoi = docTin(socket);
  assert.equal(await choKetQuaKetNoi(socket), 'open');
  assert.deepEqual(await tinKetNoi, { type: 'connected' });
  socket.close();
});

test('WebSocket từ chối token cũ sau khi auth_version tăng', async () => {
  phienGia.authVersion = 1;
  assert.equal(await choKetQuaKetNoi(moSocket()), 401);
});

test('GPS mới được phát tới phiên QUAN_LY sau khi API lưu thành công', async () => {
  const socket = moSocket();
  const tinKetNoi = docTin(socket);
  await new Promise((resolve, reject) => {
    socket.once('open', resolve);
    socket.once('error', reject);
  });
  assert.deepEqual(await tinKetNoi, { type: 'connected' });

  const tinGps = docTin(socket);
  const response = await fetch(`${baseUrl}/api/van-hanh/chuyen/7/vi-tri`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${taoToken()}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ viDo: 10.7725, kinhDo: 106.698 }),
  });

  assert.equal(response.status, 201);
  assert.deepEqual(await tinGps, {
    type: 'gps_updated',
    data: {
      chuyen_di_id: 7,
      vi_do: 10.7725,
      kinh_do: 106.698,
      thoi_diem: '2026-11-17T10:20:00.000Z',
    },
  });
  socket.close();
});

test('API GPS từ chối tọa độ ngoài phạm vi trước khi truy vấn hoặc phát', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql) => {
    cacLenh.push(sql);
    return { rows: [] };
  };

  for (const [viDo, kinhDo] of [[90.1, 10], [-90.1, 10], [10, 180.1], [10, -180.1], [null, 10]]) {
    const response = await postGps(7, viDo, kinhDo);
    assert.equal(response.status, 400);
  }
  assert.equal(cacLenh.length, 0);
});

test('API GPS lưu độ chính xác và thời điểm đo khi được cung cấp', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    return {
      rows: [{
        id: 42,
        chuyen_di_id: 7,
        vi_do: 10.7725,
        kinh_do: 106.698,
        do_chinh_xac: 8.5,
        thoi_diem_do: '2026-11-17T10:19:55.000Z',
        thoi_diem: '2026-11-17T10:20:00.000Z',
      }],
    };
  };

  const response = await fetch(`${baseUrl}/api/van-hanh/chuyen/7/vi-tri`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${taoToken()}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      viDo: 10.7725,
      kinhDo: 106.698,
      doChinhXac: 8.5,
      thoiDiemDo: '2026-11-17T10:19:55.000Z',
    }),
  });

  assert.equal(response.status, 201);
  const insert = cacLenh.find(({ sql }) => /INSERT INTO vi_tri_xe/.test(sql));
  assert.ok(insert);
  assert.match(insert.sql, /do_chinh_xac/);
  assert.match(insert.sql, /thoi_diem_do/);
  assert.deepEqual(insert.params.slice(3), [8.5, '2026-11-17T10:19:55.000Z']);
});

test('API GPS từ chối độ chính xác hoặc thời điểm đo không hợp lệ', async () => {
  let soLanTruyVan = 0;
  hienTai.truyVan = async () => {
    soLanTruyVan += 1;
    return { rows: [] };
  };

  for (const body of [
    { viDo: 10.7725, kinhDo: 106.698, doChinhXac: -1 },
    { viDo: 10.7725, kinhDo: 106.698, doChinhXac: 100001 },
    { viDo: 10.7725, kinhDo: 106.698, thoiDiemDo: 'khong-phai-ngay' },
    { viDo: 10.7725, kinhDo: 106.698, thoiDiemDo: '2999-01-01T00:00:00.000Z' },
  ]) {
    const response = await fetch(`${baseUrl}/api/van-hanh/chuyen/7/vi-tri`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${taoToken()}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
    });
    assert.equal(response.status, 400);
  }
  assert.equal(soLanTruyVan, 0);
});

test('API GPS không nhận tọa độ cho chuyến chưa chạy và không ghi vị trí', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql) => {
    cacLenh.push(sql);
    return { rows: [] };
  };

  const response = await postGps(7);

  assert.equal(response.status, 409);
  assert.equal(cacLenh.length, 1);
  assert.match(cacLenh[0], /trang_thai = 'DANG_CHAY'/);
});

test('WebSocket từ chối phụ huynh chưa liên kết học sinh', async () => {
  hienTai.truyVan = async () => ({ rows: [] });
  const socket = moSocketPhuHuynh(9);
  const status = await new Promise((resolve, reject) => {
    socket.once('unexpected-response', (_request, response) => {
      resolve(response.statusCode);
    });
    socket.once('open', () => reject(new Error('Phụ huynh không liên kết được kết nối')));
    socket.once('error', (error) => {
      if (!socket.listenerCount('unexpected-response')) resolve(error.message);
    });
  });
  assert.equal(status, 401);
});

test('Phụ huynh liên kết chỉ nhận GPS của chuyến đã đăng ký cho học sinh', async () => {
  hienTai.truyVan = async (sql) => {
    if (/FROM phu_huynh_hoc_sinh/.test(sql)) {
      return { rows: [{ chuyen_di_id: 7 }] };
    }
    if (/SELECT DISTINCT phhs\.phu_huynh_id/.test(sql)) {
      return { rows: [{ phu_huynh_id: 3, hoc_sinh_id: 9 }] };
    }
    return {
      rows: [{
        id: 41,
        chuyen_di_id: 7,
        vi_do: 10.7725,
        kinh_do: 106.698,
        thoi_diem: '2026-11-17T10:20:00.000Z',
      }],
    };
  };

  const socket = moSocketPhuHuynh(9);
  assert.deepEqual(await docTin(socket), { type: 'connected' });
  const gpsMessage = docTin(socket);
  const response = await postGps(7);

  assert.equal(response.status, 201);
  assert.deepEqual(await gpsMessage, {
    type: 'gps_updated',
    data: {
      chuyen_di_id: 7,
      vi_do: 10.7725,
      kinh_do: 106.698,
      thoi_diem: '2026-11-17T10:20:00.000Z',
    },
  });
  socket.close();
});

test('Phụ huynh không nhận vị trí chuyến ngoài phạm vi đăng ký', async () => {
  hienTai.truyVan = async (sql) => {
    if (/FROM phu_huynh_hoc_sinh/.test(sql)) {
      return { rows: [{ chuyen_di_id: 7 }] };
    }
    if (/SELECT DISTINCT phhs\.phu_huynh_id/.test(sql)) {
      return { rows: [{ phu_huynh_id: 3, hoc_sinh_id: 9 }] };
    }
    return {
      rows: [{
        id: 42,
        chuyen_di_id: 8,
        vi_do: 10.7725,
        kinh_do: 106.698,
        thoi_diem: '2026-11-17T10:20:00.000Z',
      }],
    };
  };

  const socket = moSocketPhuHuynh(9);
  assert.deepEqual(await docTin(socket), { type: 'connected' });
  const noGps = doiDenKhongCoTin(socket);
  const response = await postGps(8);

  assert.equal(response.status, 201);
  assert.equal(await noGps, true);
  socket.close();
});

test('Phụ huynh không nhận GPS tiếp sau khi học sinh đã xuống xe', async () => {
  hienTai.truyVan = async (sql) => {
    if (/SELECT id FROM chuyen_di/.test(sql)) {
      return { rows: [{ id: 7 }] };
    }
    if (/INSERT INTO vi_tri_xe/.test(sql)) {
      return {
        rows: [{
          chuyen_di_id: 7,
          vi_do: 10.7725,
          kinh_do: 106.698,
          thoi_diem: '2026-11-17T10:20:00.000Z',
        }],
      };
    }
    if (/FROM phu_huynh_hoc_sinh/.test(sql)) {
      return { rows: [{ chuyen_di_id: 7 }] };
    }
    if (/SELECT DISTINCT phhs\.phu_huynh_id/.test(sql)) {
      return {
        rows: phuHuynhDaXuongXe && /su_kien = 'XUONG_XE'/.test(sql)
          ? []
          : [{ phu_huynh_id: 3, hoc_sinh_id: 9 }],
      };
    }
    return { rows: [] };
  };
  phuHuynhDaXuongXe = true;

  const socket = moSocketPhuHuynh(9);
  assert.deepEqual(await docTin(socket), { type: 'connected' });
  const noGps = doiDenKhongCoTin(socket);
  const response = await postGps(7);

  assert.equal(response.status, 201);
  assert.equal(await noGps, true);
  socket.close();
});
