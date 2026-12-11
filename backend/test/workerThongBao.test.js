const { test } = require('node:test');
const assert = require('node:assert/strict');
const { generateKeyPairSync } = require('node:crypto');
const { taoWorkerThongBao } = require('../src/workerThongBao');

function taoTaiKhoan() {
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  return JSON.stringify({
    client_email: 'fcm-test@example.test',
    private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
    project_id: 'test-project',
  });
}

const job = {
  id: 9,
  thong_bao_id: 41,
  nguoi_nhan_id: 7,
  loai_su_kien: 'STUDENT_BOARDED',
  loai_doi_tuong: 'HOC_SINH',
  doi_tuong_id: 12,
  muc_do: 'THUONG',
  so_lan_thu: 0,
  push_title: 'Có cập nhật điểm danh',
  push_body: 'Trạng thái điểm danh trên chuyến xe đã được cập nhật.',
};

test('worker gửi push payload tối thiểu, cập nhật outbox và không lộ nội dung học sinh', async () => {
  const sqlDaChay = [];
  const payloadDaGui = [];
  const fetchImpl = async (url, options) => {
    if (url === 'https://oauth2.googleapis.com/token') {
      return Response.json({ access_token: 'access-test', expires_in: 3600 });
    }
    payloadDaGui.push(JSON.parse(options.body));
    return Response.json({ name: 'projects/test-project/messages/message-1' });
  };
  const query = async (sql, params = []) => {
    sqlDaChay.push({ sql, params });
    if (/SELECT fcm_token FROM thong_bao_thiet_bi/.test(sql)) {
      return { rows: [{ fcm_token: 'device-token-for-test-123456789' }] };
    }
    return { rows: [], rowCount: 1 };
  };
  const transaction = (callback) => callback({
    async query(sql, params = []) {
      sqlDaChay.push({ sql, params });
      if (/SELECT ob\.id/.test(sql)) return { rows: [job] };
      return { rows: [], rowCount: 1 };
    },
  });
  const worker = taoWorkerThongBao({
    query,
    transaction,
    serviceAccountJson: taoTaiKhoan(),
    fetchImpl,
  });

  assert.equal(worker.daCauHinh, true);
  await worker.xuLyMotLuot();

  assert.equal(payloadDaGui.length, 1);
  assert.equal(
    payloadDaGui[0].message.notification.body,
    'Trạng thái điểm danh trên chuyến xe đã được cập nhật.',
  );
  assert.deepEqual(payloadDaGui[0].message.data, {
    notificationId: '41',
    targetType: 'HOC_SINH',
    targetId: '12',
  });
  assert.equal(payloadDaGui[0].message.notification.body.includes('An Nguyễn'), false);
  assert.ok(sqlDaChay.some(({ sql }) => /SET trang_thai = 'DA_GUI'/.test(sql)));
});

test('worker giữ job để retry lỗi tạm thời bằng backoff và không chạy khi chưa cấu hình FCM', async () => {
  const sqlDaChay = [];
  const query = async (sql, params = []) => {
    sqlDaChay.push({ sql, params });
    if (/SELECT fcm_token FROM thong_bao_thiet_bi/.test(sql)) {
      return { rows: [{ fcm_token: 'device-token-for-test-123456789' }] };
    }
    return { rows: [], rowCount: 1 };
  };
  const transaction = (callback) => callback({
    async query(sql) {
      if (/SELECT ob\.id/.test(sql)) return { rows: [job] };
      return { rows: [], rowCount: 1 };
    },
  });
  const worker = taoWorkerThongBao({
    query,
    transaction,
    serviceAccountJson: taoTaiKhoan(),
    now: () => 100000,
    random: () => 0.5,
    fetchImpl: async (url) => url === 'https://oauth2.googleapis.com/token'
      ? Response.json({ access_token: 'access-test', expires_in: 3600 })
      : Response.json({ error: { status: 'UNAVAILABLE' } }, { status: 503 }),
  });

  await worker.xuLyMotLuot();
  const retry = sqlDaChay.find(({ sql }) => /SET trang_thai = \$2/.test(sql));
  assert.ok(retry);
  assert.equal(retry.params[1], 'CHO_GUI');
  assert.equal(retry.params[2], 1);
  assert.ok(retry.params[3] > 0);

  let queryCalls = 0;
  const disabled = taoWorkerThongBao({
    query: async () => { queryCalls += 1; },
    transaction,
    serviceAccountJson: '',
  });
  await disabled.xuLyMotLuot();
  assert.equal(disabled.daCauHinh, false);
  assert.equal(queryCalls, 0);
});
