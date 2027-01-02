const { test } = require('node:test');
const assert = require('node:assert/strict');

const {
  MAX_FILE_BYTES,
  MAX_PDF_FILE_BYTES,
  cauHinhStorage,
  taoObjectKey,
  contentTypeThucTe,
  gioiHanFile,
  hopLeContentType,
  xacMinhObject,
  taiLenObject,
  taoSignedViewUrl,
} = require('../src/staffCredentialStorage');

test('storage private chỉ nhận định dạng tài liệu nhạy cảm được phép', () => {
  assert.equal(hopLeContentType('image/jpeg'), true);
  assert.equal(hopLeContentType('image/png'), true);
  assert.equal(hopLeContentType('image/heic'), true);
  assert.equal(hopLeContentType('application/pdf'), true);
  assert.equal(hopLeContentType('text/html'), false);
  assert.equal(hopLeContentType('application/x-msdownload'), false);
  assert.equal(MAX_FILE_BYTES, 10 * 1024 * 1024);
  assert.equal(MAX_PDF_FILE_BYTES, 20 * 1024 * 1024);
  assert.equal(gioiHanFile('image/jpeg'), 10 * 1024 * 1024);
  assert.equal(gioiHanFile('application/pdf'), 20 * 1024 * 1024);
});

test('signed view URL chuyển đường dẫn tương đối sang Supabase Storage', async () => {
  const oldUrl = process.env.SUPABASE_URL;
  const oldKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  const oldFetch = global.fetch;
  process.env.SUPABASE_URL = 'https://storage.example.test';
  process.env.SUPABASE_SERVICE_ROLE_KEY = 'test-service-role';
  global.fetch = async () => new Response(
    JSON.stringify({
      signedURL:
        '/object/sign/staff-credentials/staff-documents/13/ANH_CHAN_DUNG/test.png?token=abc',
    }),
    {
      status: 200,
      headers: { 'content-type': 'application/json' },
    },
  );
  try {
    const result = await taoSignedViewUrl(
      'staff-documents/13/ANH_CHAN_DUNG/test.png',
    );
    assert.equal(
      result.signedURL,
      'https://storage.example.test/storage/v1/object/sign/staff-credentials/staff-documents/13/ANH_CHAN_DUNG/test.png?token=abc',
    );
  } finally {
    global.fetch = oldFetch;
    if (oldUrl === undefined) delete process.env.SUPABASE_URL;
    else process.env.SUPABASE_URL = oldUrl;
    if (oldKey === undefined) delete process.env.SUPABASE_SERVICE_ROLE_KEY;
    else process.env.SUPABASE_SERVICE_ROLE_KEY = oldKey;
  }
});

test('nhận diện chữ ký file thay vì tin MIME do client khai báo', async () => {
  const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0x00]);
  const oldFetch = global.fetch;
  const oldUrl = process.env.SUPABASE_URL;
  const oldKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  process.env.SUPABASE_URL = 'https://storage.example.test';
  process.env.SUPABASE_SERVICE_ROLE_KEY = 'test-key';
  global.fetch = async () => new Response(jpeg, { status: 200 });
  try {
    assert.equal(contentTypeThucTe(jpeg), 'image/jpeg');
    const metadata = await xacMinhObject(
      'staff-documents/12/GPLX_TREN/test.jpg',
      'image/jpeg',
      jpeg.length,
    );
    assert.equal(metadata.kichThuoc, jpeg.length);
    assert.match(metadata.sha256, /^[0-9a-f]{64}$/);
    await assert.rejects(
      xacMinhObject(
        'staff-documents/12/GPLX_TREN/test.jpg',
        'application/pdf',
        jpeg.length,
      ),
      { maStorage: 'STORAGE_OBJECT_INVALID' },
    );
  } finally {
    global.fetch = oldFetch;
    if (oldUrl === undefined) delete process.env.SUPABASE_URL;
    else process.env.SUPABASE_URL = oldUrl;
    if (oldKey === undefined) delete process.env.SUPABASE_SERVICE_ROLE_KEY;
    else process.env.SUPABASE_SERVICE_ROLE_KEY = oldKey;
  }
});

test('upload object dùng service role và nội dung file cho bucket private', async () => {
  const oldUrl = process.env.SUPABASE_URL;
  const oldKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  const oldFetch = global.fetch;
  let uploadRequest;
  process.env.SUPABASE_URL = 'https://storage.example.test';
  process.env.SUPABASE_SERVICE_ROLE_KEY = 'test-service-role';
  global.fetch = async (url, options) => {
    uploadRequest = { url, options };
    return new Response('{}', {
      status: 200,
      headers: { 'content-type': 'application/json' },
    });
  };
  try {
    const bytes = Buffer.from([0xff, 0xd8, 0xff, 0x00]);
    await taiLenObject(
      'staff-documents/12/GPLX_TREN/test.jpg',
      bytes,
      'image/jpeg',
    );
    assert.equal(
      uploadRequest.url,
      'https://storage.example.test/storage/v1/object/staff-credentials/staff-documents/12/GPLX_TREN/test.jpg',
    );
    assert.equal(uploadRequest.options.method, 'POST');
    assert.equal(uploadRequest.options.headers.apikey, 'test-service-role');
    assert.equal(
      uploadRequest.options.headers.Authorization,
      'Bearer test-service-role',
    );
    assert.equal(uploadRequest.options.headers['Content-Type'], 'image/jpeg');
    assert.equal(uploadRequest.options.headers['x-upsert'], 'false');
    assert.deepEqual(uploadRequest.options.body, bytes);
  } finally {
    global.fetch = oldFetch;
    if (oldUrl === undefined) delete process.env.SUPABASE_URL;
    else process.env.SUPABASE_URL = oldUrl;
    if (oldKey === undefined) delete process.env.SUPABASE_SERVICE_ROLE_KEY;
    else process.env.SUPABASE_SERVICE_ROLE_KEY = oldKey;
  }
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
  const oldProjectUrl = process.env.SUPABASE_PROJECT_URL;
  const oldSupabaseKey = process.env.SUPABASE_KEY;
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;
  delete process.env.SUPABASE_PROJECT_URL;
  delete process.env.SUPABASE_KEY;
  assert.equal(cauHinhStorage().ready, false);
  if (oldUrl !== undefined) process.env.SUPABASE_URL = oldUrl;
  if (oldKey !== undefined) process.env.SUPABASE_SERVICE_ROLE_KEY = oldKey;
  if (oldProjectUrl !== undefined) process.env.SUPABASE_PROJECT_URL = oldProjectUrl;
  if (oldSupabaseKey !== undefined) process.env.SUPABASE_KEY = oldSupabaseKey;
});

test('storage chấp nhận biến môi trường thay thế đã dùng trên một số nền tảng', () => {
  const oldProjectUrl = process.env.SUPABASE_PROJECT_URL;
  const oldSupabaseKey = process.env.SUPABASE_KEY;
  const oldUrl = process.env.SUPABASE_URL;
  const oldKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;
  process.env.SUPABASE_PROJECT_URL = 'https://storage.example.test/';
  process.env.SUPABASE_KEY = 'test-key';
  assert.deepEqual(cauHinhStorage(), {
    baseUrl: 'https://storage.example.test',
    serviceRoleKey: 'test-key',
    ready: true,
  });
  if (oldProjectUrl !== undefined) process.env.SUPABASE_PROJECT_URL = oldProjectUrl;
  else delete process.env.SUPABASE_PROJECT_URL;
  if (oldSupabaseKey !== undefined) process.env.SUPABASE_KEY = oldSupabaseKey;
  else delete process.env.SUPABASE_KEY;
  if (oldUrl !== undefined) process.env.SUPABASE_URL = oldUrl;
  if (oldKey !== undefined) process.env.SUPABASE_SERVICE_ROLE_KEY = oldKey;
});
