const { randomUUID } = require('node:crypto');
const { createHash } = require('node:crypto');

const BUCKET = 'staff-credentials';
const MAX_FILE_BYTES = 10 * 1024 * 1024;
const MAX_PDF_FILE_BYTES = 20 * 1024 * 1024;

function cauHinhStorage() {
  const baseUrl = (
    process.env.SUPABASE_URL ||
    process.env.SUPABASE_PROJECT_URL ||
    ''
  ).trim().replace(/\/$/, '');
  const serviceRoleKey = (
    process.env.SUPABASE_SERVICE_ROLE_KEY ||
    process.env.SUPABASE_KEY ||
    ''
  ).trim();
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

async function taiLenObject(objectKey, bytes, contentType) {
  const { baseUrl, serviceRoleKey, ready } = cauHinhStorage();
  if (!ready) {
    const loi = new Error('Chưa cấu hình Supabase Storage riêng tư.');
    loi.maStorage = 'STORAGE_NOT_CONFIGURED';
    loi.trangThai = 503;
    throw loi;
  }
  const response = await fetch(
    `${baseUrl}/storage/v1/object/${BUCKET}/${objectKey}`,
    {
      method: 'POST',
      headers: {
        apikey: serviceRoleKey,
        Authorization: `Bearer ${serviceRoleKey}`,
        'Content-Type': contentType,
        'x-upsert': 'false',
      },
      body: bytes,
    },
  );
  if (!response.ok) {
    const text = await response.text().catch(() => '');
    const loi = new Error(text || 'Không thể tải tài liệu lên kho riêng tư.');
    loi.trangThai = 502;
    loi.maStorage = 'STORAGE_REQUEST_FAILED';
    throw loi;
  }
  return response.json().catch(() => ({}));
}

async function taoSignedViewUrl(objectKey, expiresIn = 900) {
  const { baseUrl } = cauHinhStorage();
  const response = await storageRequest(
    'POST',
    `/storage/v1/object/sign/${BUCKET}/${objectKey}`,
    { expiresIn },
  );
  const rawSignedUrl = response.signedURL || response.signedUrl;
  if (typeof rawSignedUrl !== 'string' || rawSignedUrl.trim() === '') {
    return response;
  }
  const value = rawSignedUrl.trim();
  if (/^https?:\/\//i.test(value)) {
    response.signedURL = value;
    return response;
  }
  const path = value.startsWith('/') ? value : `/${value}`;
  const absolutePath = path.startsWith('/storage/v1/')
    ? path
    : path.startsWith('/object/sign/')
      ? `/storage/v1${path}`
      : `/storage/v1${path}`;
  response.signedURL = `${baseUrl}${absolutePath}`;
  return response;
}

async function xoaObject(objectKey) {
  return storageRequest(
    'DELETE',
    `/storage/v1/object/${BUCKET}/${objectKey}`,
  );
}

function gioiHanFile(contentType) {
  if (contentType === 'application/pdf') return MAX_PDF_FILE_BYTES;
  if (['image/jpeg', 'image/png', 'image/heic'].includes(contentType)) {
    return MAX_FILE_BYTES;
  }
  return 0;
}

function hopLeContentType(contentType) {
  return gioiHanFile(contentType) > 0;
}

function contentTypeThucTe(bytes) {
  if (
    bytes.length >= 3 &&
    bytes[0] === 0xff &&
    bytes[1] === 0xd8 &&
    bytes[2] === 0xff
  ) {
    return 'image/jpeg';
  }
  if (
    bytes.length >= 8 &&
    bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
  ) {
    return 'image/png';
  }
  if (bytes.length >= 12 && bytes.toString('ascii', 4, 8) === 'ftyp') {
    const brand = bytes.toString('ascii', 8, 12);
    if (['heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'].includes(brand)) {
      return 'image/heic';
    }
  }
  if (bytes.length >= 5 && bytes.toString('ascii', 0, 5) === '%PDF-') {
    return 'application/pdf';
  }
  return null;
}

async function docObject(objectKey) {
  const { baseUrl, serviceRoleKey, ready } = cauHinhStorage();
  if (!ready) {
    const loi = new Error('Chưa cấu hình Supabase Storage riêng tư.');
    loi.maStorage = 'STORAGE_NOT_CONFIGURED';
    loi.trangThai = 503;
    throw loi;
  }
  const response = await fetch(
    `${baseUrl}/storage/v1/object/${BUCKET}/${objectKey}`,
    {
      headers: {
        apikey: serviceRoleKey,
        Authorization: `Bearer ${serviceRoleKey}`,
      },
    },
  );
  if (!response.ok) {
    const loi = new Error('Không thể xác minh file trong kho tài liệu riêng tư.');
    loi.trangThai = response.status === 404 ? 400 : 502;
    loi.maStorage = response.status === 404
      ? 'STORAGE_OBJECT_NOT_FOUND'
      : 'STORAGE_REQUEST_FAILED';
    throw loi;
  }
  const bytes = Buffer.from(await response.arrayBuffer());
  return { bytes, contentType: contentTypeThucTe(bytes) };
}

async function xacMinhObject(objectKey, expectedContentType, expectedSize) {
  const { bytes, contentType } = await docObject(objectKey);
  const limit = gioiHanFile(expectedContentType);
  if (
    limit === 0 ||
    bytes.length === 0 ||
    bytes.length > limit ||
    bytes.length !== expectedSize ||
    contentType !== expectedContentType
  ) {
    const loi = new Error('Nội dung hoặc dung lượng file tải lên không khớp khai báo.');
    loi.trangThai = 400;
    loi.maStorage = 'STORAGE_OBJECT_INVALID';
    throw loi;
  }
  return {
    kichThuoc: bytes.length,
    sha256: createHash('sha256').update(bytes).digest('hex'),
  };
}

async function taiObjectDaXacMinh(
  objectKey,
  expectedContentType,
  expectedSize,
  expectedSha256,
) {
  const { bytes, contentType } = await docObject(objectKey);
  if (
    contentType !== expectedContentType ||
    bytes.length !== expectedSize ||
    bytes.length > gioiHanFile(expectedContentType) ||
    createHash('sha256').update(bytes).digest('hex') !== expectedSha256
  ) {
    const loi = new Error('File gốc không còn khớp phiên bản đã xác minh.');
    loi.maStorage = 'STORAGE_OBJECT_INVALID';
    loi.trangThai = 409;
    throw loi;
  }
  return bytes;
}

module.exports = {
  BUCKET,
  MAX_FILE_BYTES,
  MAX_PDF_FILE_BYTES,
  cauHinhStorage,
  taoObjectKey,
  taoSignedUploadUrl,
  taiLenObject,
  taoSignedViewUrl,
  xoaObject,
  gioiHanFile,
  contentTypeThucTe,
  xacMinhObject,
  taiObjectDaXacMinh,
  hopLeContentType,
};
