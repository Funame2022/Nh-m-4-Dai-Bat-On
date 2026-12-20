const CHANNEL_ID = 'buscare_alerts_v1';
const SOUND_NAME = 'buscare_alert';

let messagingInstance = null;

function docCauHinhFirebase(env = process.env) {
  const rawServiceAccount = (env.FIREBASE_SERVICE_ACCOUNT || '').trim();
  let serviceAccount = null;
  if (rawServiceAccount) {
    try {
      serviceAccount = JSON.parse(rawServiceAccount);
    } catch (_) {
      throw new Error('FIREBASE_SERVICE_ACCOUNT khong phai JSON hop le');
    }
  }
  const coApplicationDefault = Boolean(
    env.GOOGLE_APPLICATION_CREDENTIALS &&
    String(env.GOOGLE_APPLICATION_CREDENTIALS).trim(),
  );
  if (!serviceAccount && !coApplicationDefault) return null;
  return {
    projectId: (env.FIREBASE_PROJECT_ID || serviceAccount?.project_id || '').trim() || undefined,
    serviceAccount,
  };
}

function khoiTaoFirebase(env = process.env) {
  if (messagingInstance) return messagingInstance;
  const cfg = docCauHinhFirebase(env);
  if (!cfg) return null;

  // Nạp muộn để test không cần cài hoặc kết nối Firebase.
  const { getApps, initializeApp, cert, applicationDefault } = require('firebase-admin/app');
  const { getMessaging } = require('firebase-admin/messaging');
  if (!getApps().length) {
    const credential = cfg.serviceAccount
      ? cert(cfg.serviceAccount)
      : applicationDefault();
    initializeApp({
      credential,
      ...(cfg.projectId ? { projectId: cfg.projectId } : {}),
    });
  }
  messagingInstance = getMessaging();
  return messagingInstance;
}

function chuanHoaDuLieu(data) {
  const out = {};
  for (const [key, value] of Object.entries(data || {})) {
    if (value === undefined || value === null) continue;
    out[key] = typeof value === 'string' ? value : JSON.stringify(value);
  }
  return out;
}

function taoMessageGui({ fid, loaiDinhDanh = 'FID', payload }) {
  const target = loaiDinhDanh === 'TOKEN' ? { token: fid } : { fid };
  return {
    ...target,
    notification: {
      title: payload?.title ?? 'BusCare',
      body: payload?.body ?? '',
    },
    data: chuanHoaDuLieu(payload?.data),
    android: {
      priority: 'high',
      notification: {
        channel_id: CHANNEL_ID,
        sound: SOUND_NAME,
        priority: 'high',
      },
    },
  };
}

async function guiThongBao({ fid, loaiDinhDanh = 'FID', payload, env = process.env }) {
  const messaging = khoiTaoFirebase(env);
  if (!messaging) {
    const error = new Error('Firebase chua duoc cau hinh');
    error.code = 'FCM_NOT_CONFIGURED';
    throw error;
  }
  return messaging.send(taoMessageGui({ fid, loaiDinhDanh, payload }));
}

function datLaiChoTest() {
  messagingInstance = null;
}

module.exports = {
  CHANNEL_ID,
  SOUND_NAME,
  docCauHinhFirebase,
  khoiTaoFirebase,
  taoMessageGui,
  guiThongBao,
  datLaiChoTest,
};
