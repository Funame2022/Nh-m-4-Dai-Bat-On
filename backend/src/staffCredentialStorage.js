const { randomUUID } = require('node:crypto');

const BUCKET = 'staff-credentials';
const MAX_FILE_BYTES = 10 * 1024 * 1024;

function cauHinhStorage() {
  const baseUrl = (process.env.SUPABASE_URL || '').trim().replace(/\/$/, '');
  const serviceRoleKey = (process.env.SUPABASE_SERVICE_ROLE_KEY || '').trim();
  return { baseUrl, serviceRoleKey, ready: Boolean(baseUrl && serviceRoleKey) };
}

function taoObjectKey(taiXeId, loaiTaiLieu, ext) {
  const phanMoRong = ext && /^[a-z0-9]{1,10}$/i.test(ext)
    ? `.${ext.toLowerCase()}`
    : '';
  return `staff-documents/${taiXeId}/${loaiTaiLieu}/${randomUUID()}${phanMoRong}`;
}

async function storageRequest(method, path, body) {
  const { baseUrl, serviceRoleKey, ready } = cauHinhStorage();
  if (!ready) {
    const loi = new Error('Chưa cấu hình Supabase Storage riêng tư.');
    loi.maStorage = 'STORAGE_NOT_CONFIGURED';
    loi.trangThai = 503;
    throw loi;
  }
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      apikey: serviceRoleKey,
      Authorization: `Bearer ${serviceRoleKey}`,
      'Content-Type': 'application/json',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (!response.ok) {
    const text = await response.text().catch(() => '');
    const loi = new Error(text || 'Không thể thao tác kho tài liệu riêng tư.');
    loi.trangThai = 502;
    loi.maStorage = 'STORAGE_REQUEST_FAILED';
    throw loi;
  }
  return response.json().catch(() => ({}));
}

async function taoSignedUploadUrl(objectKey) {
  return storageRequest(
    'POST',
    `/storage/v1/object/upload/sign/${BUCKET}/${objectKey}`,
    {},
  );
}

async function taoSignedViewUrl(objectKey, expiresIn = 900) {
  return storageRequest(
    'POST',
    `/storage/v1/object/sign/${BUCKET}/${objectKey}`,
    { expiresIn },
  );
}

async function xoaObject(objectKey) {
  return storageRequest(
    'DELETE',
    `/storage/v1/object/${BUCKET}/${objectKey}`,
  );
}

function hopLeContentType(contentType) {
  return [
    'image/jpeg',
    'image/png',
    'image/heic',
    'application/pdf',
  ].includes(contentType);
}

module.exports = {
  BUCKET,
  MAX_FILE_BYTES,
  cauHinhStorage,
  taoObjectKey,
  taoSignedUploadUrl,
  taoSignedViewUrl,
  xoaObject,
  hopLeContentType,
};
