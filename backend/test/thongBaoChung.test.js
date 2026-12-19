const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const { taoOutboxWorker, tinhThoiGianCho, laLoiVinhVien } = require('../src/outboxWorker');
const { taoMessageGui, docCauHinhFirebase } = require('../src/firebaseMessaging');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = { truyVan: async () => ({ rows: [], rowCount: 0 }) };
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

const router = require('../src/routes/thongBaoChung');
let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/thong-bao', router);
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
  hienTai.truyVan = async () => ({ rows: [], rowCount: 0 });
});

function token(id, vaiTro) {
  return jwt.sign({ id, vaiTro }, process.env.JWT_SECRET, { expiresIn: '1h' });
}

async function goi(duongDan, { method = 'GET', id = 10, vaiTro = 'PHU_HUYNH', body } = {}) {
  const headers = { Authorization: `Bearer ${token(id, vaiTro)}` };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(baseUrl + duongDan, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, body: await res.json().catch(() => null) };
}

test('phụ huynh chỉ nhận hộp thư của chính mình và đánh dấu đã đọc', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (/SELECT id, nguoi_nhan_id/.test(sql)) {
      return { rows: [{ id: 1, nguoi_nhan_id: 10, tieu_de: 'Tin' }] };
    }
    if (/COUNT\(\*\)::INTEGER/.test(sql)) return { rows: [{ so_chua_doc: 1 }] };
    if (/UPDATE thong_bao_he_thong/.test(sql)) return { rows: [{ id: 1 }] };
    return { rows: [] };
  };
  const hopThu = await goi('/api/thong-bao');
  assert.equal(hopThu.status, 200);
  assert.equal(hopThu.body.unreadCount, 1);
  assert.deepEqual(cacLenh[0].params, [10]);
  const doc = await goi('/api/thong-bao/1/doc', { method: 'PATCH' });
  assert.equal(doc.status, 200);
  assert.deepEqual(cacLenh.at(-1).params, ['1', 10]);
});

test('đăng ký thiết bị theo ứng dụng và từ chối vai trò không khớp ứng dụng', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    return { rows: [{ id: 1 }], rowCount: 1 };
  };
  const kq = await goi('/api/thong-bao/thiet-bi', {
    method: 'POST',
    body: { fid: 'fid-123', ungDung: 'CLIENT', nenTang: 'ANDROID' },
  });
  assert.equal(kq.status, 200);
  assert.deepEqual(cacLenh[0].params, [10, 'fid-123', 'CLIENT', 'ANDROID', 'FID']);

  const tuChoi = await goi('/api/thong-bao/thiet-bi', {
    method: 'POST',
    vaiTro: 'PHU_HUYNH',
    body: { fid: 'fid-123', ungDung: 'ADMIN' },
  });
  assert.equal(tuChoi.status, 400);
});

test('cài đặt sự kiện chỉ nhận loại thuộc vai trò', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    if (/SELECT loai_su_kien, bat FROM thong_bao_cai_dat/.test(sql)) {
      return { rows: [{ loai_su_kien: 'ABSENCE_APPROVED', bat: false }] };
    }
    return { rows: [], rowCount: 0 };
  };
  const hopLe = await goi('/api/thong-bao/cai-dat', {
    method: 'PUT',
    body: { preferences: { ABSENCE_APPROVED: false } },
  });
  assert.equal(hopLe.status, 200);
  assert.deepEqual(hopLe.body.preferences, {
    TRIP_STARTED: true,
    STUDENT_BOARDED: true,
    STUDENT_DROPPED_OFF: true,
    TRIP_COMPLETED: true,
    TRIP_DELAYED: true,
    GPS_STALE: true,
    ABSENCE_APPROVED: false,
    ABSENCE_REJECTED: true,
  });
  assert.ok(cacLenh.some(({ sql }) => /INSERT INTO thong_bao_cai_dat/.test(sql)));

  const khongHopLe = await goi('/api/thong-bao/cai-dat', {
    method: 'PUT',
    body: { preferences: { LEAVE_APPROVED: false } },
  });
  assert.equal(khongHopLe.status, 400);
});

test('cài đặt cho phép phụ huynh nhận cảnh báo trễ và quản lý nhận cảnh báo GPS', async () => {
  const cacLenh = [];
  hienTai.truyVan = async (sql, params) => {
    cacLenh.push({ sql, params });
    return { rows: [], rowCount: 0 };
  };

  const tre = await goi('/api/thong-bao/cai-dat', {
    method: 'PUT',
    vaiTro: 'PHU_HUYNH',
    body: { preferences: { TRIP_DELAYED: false, GPS_STALE: false } },
  });
  const gps = await goi('/api/thong-bao/cai-dat', {
    method: 'PUT',
    vaiTro: 'QUAN_LY',
    body: { preferences: { GPS_STALE: false } },
  });
  const saiVaiTro = await goi('/api/thong-bao/cai-dat', {
    method: 'PUT',
    vaiTro: 'PHU_HUYNH',
    body: { preferences: { ABSENCE_REPORT_CREATED: false } },
  });

  assert.equal(tre.status, 200);
  assert.equal(gps.status, 200);
  assert.equal(saiVaiTro.status, 400);
  assert.ok(cacLenh.some(({ params }) => params?.[1] === 'TRIP_DELAYED'));
  assert.ok(cacLenh.some(({ params }) => params?.[1] === 'GPS_STALE'));
});

test('payload FCM dùng FID, kênh âm thanh BusCare và dữ liệu dạng chuỗi', () => {
  const message = taoMessageGui({
    fid: 'fid-abc',
    loaiDinhDanh: 'FID',
    payload: {
      title: 'Xe bắt đầu chạy',
      body: 'Chuyến sáng đã khởi hành.',
      data: { manHinh: 'hocSinh', hocSinhId: 7, chiTiet: { a: 1 } },
    },
  });
  assert.equal(message.fid, 'fid-abc');
  assert.equal(message.token, undefined);
  assert.equal(message.notification.title, 'Xe bắt đầu chạy');
  assert.equal(message.android.priority, 'high');
  assert.equal(message.android.notification.channel_id, 'buscare_alerts_v1');
  assert.equal(message.android.notification.sound, 'buscare_alert');
  assert.equal(message.data.hocSinhId, '7');
  assert.equal(message.data.chiTiet, '{"a":1}');
});

test('cấu hình Firebase chỉ bật khi có service account hoặc ADC', () => {
  assert.equal(docCauHinhFirebase({}), null);
  const cfg = docCauHinhFirebase({
    FIREBASE_SERVICE_ACCOUNT: JSON.stringify({ project_id: 'buscare-demo' }),
  });
  assert.equal(cfg.projectId, 'buscare-demo');
  assert.ok(cfg.serviceAccount);
});

test('thời gian chờ và phân loại lỗi FID', () => {
  assert.equal(tinhThoiGianCho(1), 60);
  assert.equal(tinhThoiGianCho(2), 120);
  assert.equal(tinhThoiGianCho(10), 3600);
  assert.equal(laLoiVinhVien({ code: 'messaging/registration-token-not-registered' }), true);
  assert.equal(laLoiVinhVien({ code: 'messaging/internal-error' }), false);
});

test('outbox fanout tới thiết bị, gửi thành công và chốt trạng thái SENT', async () => {
  const cacLenh = [];
  const daGui = [];
  const pool = {
    query: async (sql, params = []) => {
      cacLenh.push({ sql, params });
      if (/RETURNING o\.id, o\.nguoi_nhan_id, o\.ung_dung/.test(sql)) {
        return { rows: [{ id: 1, nguoi_nhan_id: 10, ung_dung: 'CLIENT' }] };
      }
      if (/INSERT INTO thong_bao_gui/.test(sql)) return { rows: [] };
      if (/RETURNING g\.id, g\.so_lan_thu/.test(sql)) {
        return {
          rows: [{
            id: 5,
            so_lan_thu: 0,
            fid: 'fid-123',
            loai_dinh_danh: 'FID',
            payload: { title: 'Tin', body: 'Nội dung', data: { loaiSuKien: 'TRIP_STARTED' } },
          }],
        };
      }
      if (/UPDATE thong_bao_gui/.test(sql) || /UPDATE thong_bao_outbox/.test(sql)) {
        return { rows: [], rowCount: 1 };
      }
      return { rows: [] };
    },
  };
  const worker = taoOutboxWorker({
    pool,
    gui: async (item) => { daGui.push(item); return 'ok'; },
  });
  assert.equal(await worker.pollOnce(), true);
  assert.equal(daGui.length, 1);
  assert.equal(daGui[0].fid, 'fid-123');
  assert.ok(cacLenh.some(({ sql, params }) =>
    /SET trang_thai = 'SENT', gui_luc = NOW\(\)/.test(sql) && params[0] === 5));
  assert.ok(cacLenh.some(({ sql }) => /g\.trang_thai = 'SENT'/.test(sql)));
});

test('lỗi FID vĩnh viễn đánh dấu FAILED và vô hiệu hóa thiết bị; lỗi tạm thời lên lịch thử lại', async () => {
  const cacLenh = [];
  const pool = {
    query: async (sql, params = []) => {
      cacLenh.push({ sql, params });
      if (/RETURNING o\.id, o\.nguoi_nhan_id, o\.ung_dung/.test(sql)) return { rows: [] };
      if (/RETURNING g\.id, g\.so_lan_thu/.test(sql)) {
        return {
          rows: [
            { id: 1, so_lan_thu: 0, fid: 'fid-chet', loai_dinh_danh: 'FID', payload: {} },
            { id: 2, so_lan_thu: 0, fid: 'fid-tam', loai_dinh_danh: 'FID', payload: {} },
          ],
        };
      }
      return { rows: [] };
    },
  };
  const worker = taoOutboxWorker({
    pool,
    gui: async ({ fid }) => {
      const err = new Error('loi');
      err.code = fid === 'fid-chet'
        ? 'messaging/registration-token-not-registered'
        : 'messaging/internal-error';
      throw err;
    },
  });
  await worker.pollOnce();
  assert.ok(cacLenh.some(({ sql, params }) =>
    /SET trang_thai = 'FAILED'/.test(sql) && params[0] === 1));
  assert.ok(cacLenh.some(({ sql, params }) =>
    /SET dang_hoat_dong = FALSE/.test(sql) && params[0] === 'fid-chet'));
  assert.ok(cacLenh.some(({ sql, params }) =>
    /SET trang_thai = 'PENDING'/.test(sql) && params[0] === 2));
});
