const { test } = require('node:test');
const assert = require('node:assert/strict');

const {
  MAX_FILE_BYTES,
  cauHinhStorage,
  taoObjectKey,
  hopLeContentType,
} = require('../src/staffCredentialStorage');

test('storage private chỉ nhận định dạng tài liệu nhạy cảm được phép', () => {
  assert.equal(hopLeContentType('image/jpeg'), true);
  assert.equal(hopLeContentType('image/png'), true);
  assert.equal(hopLeContentType('image/heic'), true);
  assert.equal(hopLeContentType('application/pdf'), true);
  assert.equal(hopLeContentType('text/html'), false);
  assert.equal(hopLeContentType('application/x-msdownload'), false);
  assert.equal(MAX_FILE_BYTES, 10 * 1024 * 1024);
});

test('object key không chứa số CCCD/GPLX hoặc tên file gốc', () => {
  const key = taoObjectKey(12, 'GPLX_TREN', 'jpg');
  assert.match(key, /^staff-documents\/12\/GPLX_TREN\//);
  assert.match(key, /\.jpg$/);
  assert.doesNotMatch(key, /123456|gplx-original/i);
});

test('storage không coi đã cấu hình khi thiếu Supabase URL hoặc service role key', () => {
  const oldUrl = process.env.SUPABASE_URL;
  const oldKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;
  assert.equal(cauHinhStorage().ready, false);
  if (oldUrl !== undefined) process.env.SUPABASE_URL = oldUrl;
  if (oldKey !== undefined) process.env.SUPABASE_SERVICE_ROLE_KEY = oldKey;
});
