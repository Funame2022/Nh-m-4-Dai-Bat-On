const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const state = {};
const dbPath = require.resolve('../src/db');
require.cache[dbPath] = {
  id: dbPath,
  filename: dbPath,
  loaded: true,
  exports: {
    truyVan: (sql, params = []) => query(sql, params),
    trongGiaoDich: async (callback) => callback({
      sauCommit: [],
      query,
    }),
  },
};

function query(sql, params = []) {
  if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
    return Promise.resolve({
      rows: [{ vai_tro: 'PHU_HUYNH', dang_hoat_dong: true, auth_version: 0 }],
    });
  }
  if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
    return Promise.resolve({ rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] });
  }
  if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
    return Promise.resolve({ rows: [] });
  }
  if (/FROM phu_huynh_hoc_sinh/.test(sql)) {
    return Promise.resolve({ rows: state.linked ? [{ '?column?': 1 }] : [] });
  }
  if (/FROM ghi_chu_phu_huynh gc/.test(sql)) {
    return Promise.resolve({
      rows: state.notes
        .filter((note) =>
          note.phu_huynh_id === params[0] &&
          note.hoc_sinh_id === Number(params[1]) &&
          note.xoa_luc == null)
        .map((note) => ({
          id: note.id,
          ma_yeu_cau: note.ma_yeu_cau,
          hoc_sinh_id: note.hoc_sinh_id,
          noi_dung: note.noi_dung,
          tao_luc: note.tao_luc,
          nguoi_nhan: 'Bảo mẫu B',
          ten_tuyen: 'Tuyến 1',
        })),
    });
  }
  if (/FROM ghi_chu_phu_huynh/.test(sql) && /ma_yeu_cau/.test(sql)) {
    return Promise.resolve({
      rows: state.notes
        .filter((note) =>
          note.phu_huynh_id === params[0] && note.ma_yeu_cau === params[1])
        .map((note) => ({ ...note })),
    });
  }
  if (/FROM dang_ky_tuyen dk/.test(sql)) {
    return Promise.resolve({ rows: state.assignment ? [state.assignment] : [] });
  }
  if (/INSERT INTO ghi_chu_phu_huynh/.test(sql)) {
    const [parentId, childId, recipientId, routeId, requestId, content] = params;
    const existing = state.notes.find(
      (note) => note.phu_huynh_id === parentId && note.ma_yeu_cau === requestId,
    );
    if (existing) return Promise.resolve({ rows: [] });
    const note = {
      id: state.notes.length + 1,
      phu_huynh_id: parentId,
      hoc_sinh_id: childId,
      nguoi_nhan_id: recipientId,
      tuyen_id: routeId,
      ma_yeu_cau: requestId,
      noi_dung: content,
      tao_luc: '2026-12-20T06:00:00.000Z',
      xoa_luc: null,
    };
    state.notes.push(note);
    return Promise.resolve({ rows: [{ ...note }] });
  }
  if (/SELECT ho_ten FROM nguoi_dung WHERE id/.test(sql)) {
    return Promise.resolve({ rows: [{ ho_ten: 'Phụ huynh A' }] });
  }
  if (/INSERT INTO thong_bao_nhan_vien/.test(sql)) {
    const [, , , , key] = params;
    if (state.staffNotifications.some((row) => row.key === key)) {
      return Promise.resolve({ rows: [] });
    }
    const row = { id: state.staffNotifications.length + 1, key, params };
    state.staffNotifications.push(row);
    return Promise.resolve({ rows: [{ id: row.id }] });
  }
  if (/SELECT bat FROM thong_bao_cai_dat/.test(sql)) {
    return Promise.resolve({
      rows: state.pushEnabled ? [] : [{ bat: false }],
    });
  }
  if (/INSERT INTO thong_bao_outbox/.test(sql)) {
    state.outbox.push({ params });
    return Promise.resolve({ rows: [{ id: state.outbox.length }] });
  }
  if (/UPDATE ghi_chu_phu_huynh SET xoa_luc/.test(sql)) {
    const note = state.notes.find(
      (item) =>
        item.id === Number(params[0]) &&
        item.phu_huynh_id === params[1] &&
        item.xoa_luc == null,
    );
    if (!note) return Promise.resolve({ rows: [] });
    note.xoa_luc = '2026-12-20T07:00:00.000Z';
    return Promise.resolve({ rows: [{ id: note.id }] });
  }
  return Promise.resolve({ rows: [] });
}

const router = require('../src/routes/phuHuynh');
let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/phu-huynh', router);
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
  state.linked = true;
  state.assignment = { tuyen_id: 4, nguoi_nhan_id: 21, ho_ten: 'Học sinh A' };
  state.notes = [];
  state.staffNotifications = [];
  state.outbox = [];
  state.pushEnabled = true;
});

async function call(path, { method = 'GET', body } = {}) {
  const headers = {
    Authorization: `Bearer ${jwt.sign(
      {
        id: 10,
        vaiTro: 'PHU_HUYNH',
        authVersion: 0,
        sid: '11111111-1111-4111-8111-111111111111',
      },
      process.env.JWT_SECRET,
    )}`,
  };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}

test('ghi chú được lưu idempotent và gửi thông báo cho bảo mẫu', async () => {
  const body = { hocSinhId: 7, maYeuCau: 'request-1', noiDung: 'Đón ở cổng phụ' };
  const created = await call('/api/phu-huynh/ghi-chu', {
    method: 'POST',
    body,
  });
  const retried = await call('/api/phu-huynh/ghi-chu', {
    method: 'POST',
    body,
  });

  assert.equal(created.status, 201);
  assert.equal(retried.status, 200);
  assert.equal(state.notes.length, 1);
  assert.equal(state.staffNotifications.length, 1);
  assert.equal(state.outbox.length, 1);
  assert.equal(state.outbox[0].params[2], 21);
});

test('tắt push vẫn giữ ghi chú và thông báo lịch sử cho bảo mẫu', async () => {
  state.pushEnabled = false;
  const response = await call('/api/phu-huynh/ghi-chu', {
    method: 'POST',
    body: { hocSinhId: 7, maYeuCau: 'request-2', noiDung: 'Nhắc bé uống nước' },
  });

  assert.equal(response.status, 201);
  assert.equal(state.notes.length, 1);
  assert.equal(state.staffNotifications.length, 1);
  assert.equal(state.outbox.length, 0);
});

test('ghi chú cần liên kết phụ huynh, học sinh và bảo mẫu đang được phân công', async () => {
  state.linked = false;
  const forbidden = await call('/api/phu-huynh/ghi-chu', {
    method: 'POST',
    body: { hocSinhId: 7, maYeuCau: 'request-3', noiDung: 'Ghi chú' },
  });
  assert.equal(forbidden.status, 403);

  state.linked = true;
  state.assignment = null;
  const unassigned = await call('/api/phu-huynh/ghi-chu', {
    method: 'POST',
    body: { hocSinhId: 7, maYeuCau: 'request-4', noiDung: 'Ghi chú' },
  });
  assert.equal(unassigned.status, 409);
  assert.equal(state.notes.length, 0);
});

test('phụ huynh chỉ đọc và xóa ghi chú của mình', async () => {
  state.notes.push({
    id: 1,
    phu_huynh_id: 10,
    hoc_sinh_id: 7,
    ma_yeu_cau: 'request-5',
    noi_dung: 'Đón ở cổng phụ',
    tao_luc: '2026-12-20T06:00:00.000Z',
    xoa_luc: null,
  });
  const listed = await call('/api/phu-huynh/ghi-chu?hocSinhId=7');
  assert.equal(listed.status, 200);
  assert.equal(listed.body.length, 1);

  const deleted = await call('/api/phu-huynh/ghi-chu/1', { method: 'DELETE' });
  assert.equal(deleted.status, 200);
  const afterDelete = await call('/api/phu-huynh/ghi-chu?hocSinhId=7');
  assert.equal(afterDelete.body.length, 0);
});
