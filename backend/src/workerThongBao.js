const crypto = require('node:crypto');
const { truyVan, trongGiaoDich } = require('./db');

const URL_OAUTH = 'https://oauth2.googleapis.com/token';
const URL_FCM = 'https://fcm.googleapis.com/v1/projects';
const CHU_KY_MS = 5000;
const THOI_HAN_KHOA_MS = 90000;
const SO_LAN_THU_TOI_DA = 8;

function maHoaBase64Url(value) {
  return Buffer.from(value).toString('base64url');
}

function taoWorkerThongBao({
  query = truyVan,
  transaction = trongGiaoDich,
  serviceAccountJson = process.env.FCM_SERVICE_ACCOUNT_JSON,
  fetchImpl = globalThis.fetch,
  now = Date.now,
  random = Math.random,
} = {}) {
  let thongTinTaiKhoan;
  let accessToken;
  let accessTokenHetHan = 0;
  let interval;
  let dangXuLy = false;

  try {
    thongTinTaiKhoan = serviceAccountJson ? JSON.parse(serviceAccountJson) : null;
  } catch (_) {
    thongTinTaiKhoan = null;
  }

  const daCauHinh = Boolean(
    thongTinTaiKhoan?.client_email &&
    thongTinTaiKhoan?.private_key &&
    thongTinTaiKhoan?.project_id &&
    typeof fetchImpl === 'function',
  );

  async function layAccessToken() {
    if (accessToken && accessTokenHetHan - now() > 60000) return accessToken;
    const iat = Math.floor(now() / 1000);
    const dau = maHoaBase64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
    const than = maHoaBase64Url(JSON.stringify({
      iss: thongTinTaiKhoan.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: URL_OAUTH,
      iat,
      exp: iat + 3600,
    }));
    const signingInput = `${dau}.${than}`;
    const signature = crypto.sign(
      'RSA-SHA256',
      Buffer.from(signingInput),
      thongTinTaiKhoan.private_key,
    ).toString('base64url');
    const assertion = `${signingInput}.${signature}`;
    const response = await fetchImpl(URL_OAUTH, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion,
      }),
      signal: AbortSignal.timeout(10000),
    });
    const json = await response.json().catch(() => ({}));
    if (!response.ok || typeof json.access_token !== 'string') {
      throw Object.assign(new Error('Không lấy được quyền gửi FCM.'), {
        retryable: response.status >= 500 || response.status === 429,
      });
    }
    accessToken = json.access_token;
    accessTokenHetHan = now() + Math.max(60, Number(json.expires_in) || 3600) * 1000;
    return accessToken;
  }

  async function guiMotPush(notification, token) {
    const access = await layAccessToken();
    const response = await fetchImpl(
      `${URL_FCM}/${encodeURIComponent(thongTinTaiKhoan.project_id)}/messages:send`,
      {
        method: 'POST',
        headers: {
          authorization: `Bearer ${access}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token,
            notification: {
              title: notification.push_title,
              body: notification.push_body,
            },
            data: {
              notificationId: String(notification.thong_bao_id),
              targetType: notification.loai_doi_tuong,
              targetId: notification.doi_tuong_id == null
                ? ''
                : String(notification.doi_tuong_id),
            },
            android: {
              priority: notification.muc_do === 'KHAN' ? 'HIGH' : 'NORMAL',
              collapse_key: `tb-${notification.id}`,
            },
            apns: {
              headers: { 'apns-collapse-id': `tb-${notification.id}` },
            },
          },
        }),
        signal: AbortSignal.timeout(10000),
      },
    );
    const json = await response.json().catch(() => ({}));
    const errorStatus = json.error?.details?.find(
      (detail) => detail.errorCode === 'UNREGISTERED',
    );
    if (response.status === 404 || errorStatus) {
      await query(
        'DELETE FROM thong_bao_thiet_bi WHERE fcm_token = $1',
        [token],
      );
      return;
    }
    if (!response.ok) {
      throw Object.assign(new Error('FCM từ chối gửi thông báo.'), {
        retryable: response.status === 429 || response.status >= 500,
      });
    }
  }

  async function nhanCongViec() {
    return transaction(async (client) => {
      const jobs = await client.query(`
        SELECT ob.id, ob.so_lan_thu, tb.id AS thong_bao_id, tb.nguoi_nhan_id,
          tb.loai_su_kien, tb.loai_doi_tuong, tb.doi_tuong_id, tb.muc_do,
          CASE WHEN tb.loai_su_kien IN ('TRIP_STARTED', 'TRIP_COMPLETED')
            THEN 'Có cập nhật chuyến xe'
            WHEN tb.loai_su_kien IN ('STUDENT_BOARDED', 'STUDENT_DROPPED_OFF', 'ATTENDANCE_RECORDED')
            THEN 'Có cập nhật điểm danh'
            WHEN tb.loai_su_kien = 'ROUTE_ASSIGNED'
            THEN 'Có thay đổi phân công'
            WHEN tb.loai_su_kien = 'PROFILE_EXPIRING'
            THEN 'Hồ sơ sắp đến hạn'
            ELSE 'Cần kiểm tra chuyến xe'
          END AS push_title,
          CASE WHEN tb.loai_su_kien = 'ROUTE_ASSIGNED'
            THEN 'Hãy mở ứng dụng để xem tuyến được phân công.'
            WHEN tb.loai_su_kien = 'PROFILE_EXPIRING'
            THEN 'Có hồ sơ nhân sự cần được kiểm tra.'
            WHEN tb.loai_su_kien = 'TRIP_ALERT'
            THEN 'Mở ứng dụng quản lý để xem chi tiết.'
            WHEN tb.loai_su_kien IN ('TRIP_STARTED', 'TRIP_COMPLETED')
            THEN 'Một chuyến xe được phân công vừa có cập nhật.'
            ELSE 'Trạng thái điểm danh trên chuyến xe đã được cập nhật.'
          END AS push_body
        FROM thong_bao_outbox ob
        JOIN thong_bao tb ON tb.id = ob.thong_bao_id
        WHERE ob.trang_thai = 'CHO_GUI'
          AND ob.thu_lai_sau <= NOW()
          AND (ob.khoa_den IS NULL OR ob.khoa_den < NOW())
        ORDER BY ob.id
        LIMIT 20
        FOR UPDATE OF ob SKIP LOCKED
      `);
      if (jobs.rows.length === 0) return [];
      const ids = jobs.rows.map((job) => job.id);
      await client.query(`
        UPDATE thong_bao_outbox SET trang_thai = 'DANG_GUI',
          khoa_den = NOW() + ($2::INTEGER * INTERVAL '1 millisecond')
        WHERE id = ANY($1::BIGINT[])
      `, [ids, THOI_HAN_KHOA_MS]);
      return jobs.rows;
    });
  }

  async function hoanTat(job, error) {
    if (!error) {
      await query(`
        UPDATE thong_bao_outbox SET trang_thai = 'DA_GUI',
          gui_luc = NOW(), khoa_den = NULL, loi_cuoi = NULL
        WHERE id = $1
      `, [job.id]);
      return;
    }
    const soLanThu = Number(job.so_lan_thu ?? 0) + 1;
    const coTheThuLai = error.retryable === true && soLanThu < SO_LAN_THU_TOI_DA;
    const delayMs = Math.min(3600000, 1000 * (2 ** soLanThu)) *
      (0.5 + random());
    await query(`
      UPDATE thong_bao_outbox SET trang_thai = $2,
        so_lan_thu = $3,
        thu_lai_sau = NOW() + ($4::DOUBLE PRECISION * INTERVAL '1 millisecond'),
        khoa_den = NULL,
        loi_cuoi = $5
      WHERE id = $1
    `, [
      job.id,
      coTheThuLai ? 'CHO_GUI' : 'THAT_BAI',
      soLanThu,
      Math.round(delayMs),
      error.message.slice(0, 500),
    ]);
  }

  async function xuLyMotLuot() {
    if (!daCauHinh || dangXuLy) return;
    dangXuLy = true;
    try {
      const jobs = await nhanCongViec();
      for (const job of jobs) {
        try {
          const thietBi = await query(
            'SELECT fcm_token FROM thong_bao_thiet_bi WHERE nguoi_dung_id = $1',
            [job.nguoi_nhan_id],
          );
          for (const device of thietBi.rows) {
            await guiMotPush(job, device.fcm_token);
          }
          await hoanTat(job);
        } catch (error) {
          if (error.name === 'AbortError' || error.name === 'TimeoutError') {
            error.retryable = true;
          }
          await hoanTat(job, error);
        }
      }
    } catch (_) {
      return;
    } finally {
      dangXuLy = false;
    }
  }

  return {
    daCauHinh,
    xuLyMotLuot,
    batDau() {
      if (!daCauHinh || interval) return;
      void xuLyMotLuot();
      interval = setInterval(() => void xuLyMotLuot(), CHU_KY_MS);
      interval.unref?.();
    },
    dung() {
      if (interval) clearInterval(interval);
      interval = null;
    },
  };
}

const workerThongBao = taoWorkerThongBao();

module.exports = { taoWorkerThongBao, workerThongBao };
