const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const WebSocket = require('ws');

process.env.JWT_SECRET = '[REDACTED_API_KEY]';

const phienGia = { dangHoatDong: true };
const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: async (sql, params) => {
      if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
        return {
          rows: [{
            vai_tro: params[1],
            dang_hoat_dong: phienGia.dangHoatDong,
            auth_version: 0,
          }],
        };
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return { rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] };
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return { rows: [] };
      }
      return { rows: [] };
    },
    pool: { end: async () => {} },
  },
};

const {
  ganKenhGiamSat,
  dongPhienNguoiDung,
  phatCapNhatGps,
} = require('../src/giamSatSocket');
const { taoOutbox } = require('../src/thongBaoHeThong');
const { baoThayDoiHopThu } = require('../src/hopThuRealtime');

let server;
let kenh;

before(async () => {
  server = http.createServer();
  kenh = ganKenhGiamSat(server);
  await new Promise((resolve, reject) => {
    server.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
});

after(async () => {
  await kenh.dong();
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  phienGia.dangHoatDong = true;
});

function token(id, vaiTro) {
  return jwt.sign({
    id,
    vaiTro,
    authVersion: 0,
    sid: '11111111-1111-4111-8111-111111111111',
  }, process.env.JWT_SECRET, {
    expiresIn: '1h',
  });
}

function moSocket(duongDan, tk) {
  return new WebSocket(
    `ws://127.0.0.1:${server.address().port}${duongDan}`,
    { headers: tk ? { Authorization: `Bearer ${tk}` } : {} },
  );
}

function moHopThu(id, vaiTro = 'PHU_HUYNH') {
  return moSocket('/api/thong-bao/ws', token(id, vaiTro));
}

function docTin(socket) {
  return new Promise((resolve, reject) => {
    socket.once('message', (data) => resolve(JSON.parse(data.toString())));
    socket.once('error', reject);
  });
}

function khongCoTin(socket, ms = 150) {
  return new Promise((resolve) => {
    const onMessage = () => {
      clearTimeout(timer);
      resolve(false);
    };
    const timer = setTimeout(() => {
      socket.off('message', onMessage);
      resolve(true);
    }, ms);
    socket.once('message', onMessage);
  });
}

function choMo(socket) {
  return new Promise((resolve, reject) => {
    socket.once('open', () => resolve('open'));
    socket.once('unexpected-response', (_req, res) => {
      res.resume();
      resolve(res.statusCode);
    });
    socket.once('error', reject);
  });
}

async function ketNoi(id, vaiTro) {
  const socket = moHopThu(id, vaiTro);
  const tinDau = docTin(socket);
  await choMo(socket);
  assert.deepEqual(await tinDau, { type: 'connected' });
  return socket;
}

test('kênh hộp thư từ chối khi thiếu token hoặc tài khoản bị vô hiệu hóa', async () => {
  assert.equal(await choMo(moSocket('/api/thong-bao/ws', null)), 401);
  phienGia.dangHoatDong = false;
  assert.equal(await choMo(moHopThu(5)), 401);
});

test('thông báo mới chỉ được phát tới đúng người nhận, không cần chờ vòng thăm dò', async () => {
  const nguoiNhan = await ketNoi(5);
  const nguoiKhac = await ketNoi(6);
  const nhanTin = docTin(nguoiNhan);
  const khac = khongCoTin(nguoiKhac);

  const client = { query: async () => ({ rows: [{ id: 91 }] }) };
  await taoOutbox(client, {
    loaiNguon: 'PHU_HUYNH',
    nguonId: 91,
    nguoiNhanId: 5,
    ungDung: 'CLIENT',
    loaiSuKien: 'STUDENT_DROPPED_OFF',
    tieuDe: 'Con đã xuống xe',
    noiDung: 'Xe đã tới điểm dừng.',
  });

  assert.deepEqual(await nhanTin, { type: 'inbox_changed' });
  assert.equal(await khac, true);
  nguoiNhan.close();
  nguoiKhac.close();
});

test('trong giao dịch chỉ phát sau commit, rollback thì không phát', async () => {
  const socket = await ketNoi(5);
  const sauCommit = [];
  const client = { sauCommit, query: async () => ({ rows: [{ id: 1 }] }) };

  baoThayDoiHopThu(client, [5]);
  assert.equal(sauCommit.length, 1);
  assert.equal(await khongCoTin(socket), true);

  const nhanTin = docTin(socket);
  for (const phat of sauCommit) phat();
  assert.deepEqual(await nhanTin, { type: 'inbox_changed' });
  socket.close();
});

test('kênh hộp thư không nhận GPS của chuyến', async () => {
  const socket = await ketNoi(5, 'QUAN_LY');
  const khongNhan = khongCoTin(socket);
  await phatCapNhatGps({
    chuyen_di_id: 7,
    vi_do: 10.77,
    kinh_do: 106.7,
    thoi_diem: '2026-12-20T01:00:00.000Z',
  });
  assert.equal(await khongNhan, true);
  socket.close();
});

test('thu hồi theo user cũng đóng WebSocket của JWT cũ chưa có sid', async () => {
  const legacyToken = jwt.sign(
    { id: 91, vaiTro: 'PHU_HUYNH', authVersion: 0 },
    process.env.JWT_SECRET,
    { expiresIn: '1h' },
  );
  const legacySocket = moSocket('/api/thong-bao/ws', legacyToken);
  const legacyConnected = docTin(legacySocket);
  await choMo(legacySocket);
  assert.deepEqual(await legacyConnected, { type: 'connected' });

  const userKhac = await ketNoi(92);
  const biDong = new Promise((resolve) => {
    legacySocket.once('close', (code) => resolve(code));
  });
  dongPhienNguoiDung(91);

  assert.equal(await biDong, 4001);
  assert.equal(userKhac.readyState, WebSocket.OPEN);
  userKhac.close();
});
