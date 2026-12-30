const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const { taoOutboxWorker, tinhThoiGianCho, laLoiVinhVien } = require('../src/outboxWorker');
const {
  taoMessageGui,
  docCauHinhFirebase,
  khoiTaoFirebase,
  datLaiChoTest,
} = require('../src/firebaseMessaging');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const hienTai = {
  truyVan: async () => ({ rows: [], rowCount: 0 }),
  trongGiaoDich: async (callback) => callback({
    query: (...args) => hienTai.truyVan(...args),
  }),
};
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
    trongGiaoDich: (callback) => hienTai.trongGiaoDich(callback),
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
  hienTai.trongGiaoDich = async (callback) => callback({
    query: (...args) => hienTai.truyVan(...args),
  });
});

function token(id, vaiTro) {
  return jwt.sign({
    id,
    vaiTro,
    authVersion: 0,
    sid: '11111111-1111-4111-8111-111111111111',
  }, process.env.JWT_SECRET, { expiresIn: '1h' });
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
  let soGiaoDich = 0;
  hienTai.trongGiaoDich = async (callback) => {
    soGiaoDich += 1;
    return callback({ query: (...args) => hienTai.truyVan(...args) });
  };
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
    BUS_NEAR_STOP: true,
    STUDENT_BOARDED: true,
    STUDENT_DROPPED_OFF: true,
    TRIP_COMPLETED: true,
    ABSENCE_APPROVED: false,
    ABSENCE_REJECTED: true,
  });
  assert.equal(soGiaoDich, 1);
  assert.ok(cacLenh.some(({ sql }) => /INSERT INTO thong_bao_cai_dat/.test(sql)));

  const khongHopLe = await goi('/api/thong-bao/cai-dat', {
    method: 'PUT',
    body: { preferences: { LEAVE_APPROVED: false } },
  });
  assert.equal(khongHopLe.status, 400);
});

test('báo cáo delivery chỉ cho quản lý và trả thống kê lỗi theo thiết bị', async () => {
  hienTai.truyVan = async (sql) => {
    if (/GROUP BY trang_thai/.test(sql)) {
      return { rows: [{ trang_thai: 'PARTIAL', so_luong: 2 }] };
    }
    if (/FROM thong_bao_outbox o/.test(sql)) {
      return {
        rows: [{
          id: 12,
          trang_thai: 'PARTIAL',
          tong_thiet_bi: 2,
          da_gui: 1,
          that_bai: 1,
          loi_cuoi: 'messaging/internal-error',
        }],
      };
    }
    return { rows: [] };
  };
  const report = await goi('/api/thong-bao/van-hanh', { vaiTro: 'QUAN_LY' });
  assert.equal(report.status, 200);
  assert.equal(report.body.summary[0].trang_thai, 'PARTIAL');
  assert.equal(report.body.failures[0].that_bai, 1);

  const forbidden = await goi('/api/thong-bao/van-hanh', {
    vaiTro: 'PHU_HUYNH',
  });
  assert.equal(forbidden.status, 403);
});

test('đọc thông báo theo mã chỉ trả về mục thuộc đúng tài khoản', async () => {
  hienTai.truyVan = async (sql, params) => {
    if (/FROM thong_bao_he_thong\s+WHERE id = \$1 AND nguoi_nhan_id = \$2/.test(sql)) {
      return {
        rows: params[0] === '12' && params[1] === 10
          ? [{ id: 12, nguoi_nhan_id: 10, tieu_de: 'Thông báo cũ' }]
          : [],
      };
    }
    return { rows: [] };
  };
  const target = await goi('/api/thong-bao/12', { vaiTro: 'QUAN_LY' });
  assert.equal(target.status, 200);
  assert.equal(target.body.tieu_de, 'Thông báo cũ');

  const forbidden = await goi('/api/thong-bao/12', {
    vaiTro: 'QUAN_LY',
    id: 11,
  });
  assert.equal(forbidden.status, 404);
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

test('khởi tạo Firebase Admin với service account theo API firebase-admin mới', async () => {
  const { generateKeyPairSync } = require('node:crypto');
  const { getApp, getApps, deleteApp } = require('firebase-admin/app');
  const { privateKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
    publicKeyEncoding: { type: 'spki', format: 'pem' },
  });
  datLaiChoTest();
  try {
    const messaging = khoiTaoFirebase({
      FIREBASE_SERVICE_ACCOUNT: JSON.stringify({
        project_id: 'buscare-demo',
        client_email: 'firebase-adminsdk@buscare-demo.iam.gserviceaccount.com',
        private_key: privateKey,
      }),
    });
    assert.equal(typeof messaging?.send, 'function');
    assert.equal(getApps().length, 1);
    assert.equal(getApp().options.projectId, 'buscare-demo');
  } finally {
    datLaiChoTest();
    for (const app of getApps()) {
      await deleteApp(app);
    }
  }
});

test('thời gian chờ và phân loại lỗi FID', () => {
  assert.equal(tinhThoiGianCho(1), 60);
  assert.equal(tinhThoiGianCho(2), 120);
  assert.equal(tinhThoiGianCho(10), 3600);
  assert.equal(laLoiVinhVien({ code: 'messaging/registration-token-not-registered' }), true);
  assert.equal(laLoiVinhVien({ code: 'messaging/invalid-argument' }), false);
  assert.equal(laLoiVinhVien({ code: 'INVALID_ARGUMENT' }), false);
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
  const aggregate = cacLenh.find(({ sql }) =>
    /UPDATE thong_bao_outbox o\s+SET trang_thai = CASE/.test(sql));
  assert.match(aggregate.sql, /g\.trang_thai = 'FAILED'[\s\S]*THEN 'PARTIAL'/);
  assert.match(aggregate.sql, /LEFT\(string_agg\(DISTINCT g\.loi_cuoi/);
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
