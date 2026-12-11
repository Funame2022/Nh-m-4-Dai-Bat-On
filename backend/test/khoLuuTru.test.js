const { test } = require('node:test');
const assert = require('node:assert/strict');
const { KhoLuuTruTaiXe } = require('../src/khoLuuTru');

function phanHoi(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

test('tạo bucket private cùng giới hạn MIME và dung lượng', async () => {
  const calls = [];
  const kho = new KhoLuuTruTaiXe({
    url: 'https://project.supabase.co/',
    serviceRoleKey: 'server-only',
    fetchImpl: async (url, options) => {
      calls.push({ url, options });
      return phanHoi({ name: 'ho-so-tai-xe', public: false }, 200);
    },
  });

  await kho.damBaoBucketRiengTu();

  assert.equal(calls[0].url, 'https://project.supabase.co/storage/v1/bucket');
  assert.equal(calls[0].options.method, 'POST');
  assert.equal(calls[0].options.headers.apikey, 'server-only');
  assert.deepEqual(JSON.parse(calls[0].options.body), {
    name: 'ho-so-tai-xe',
    public: false,
    file_size_limit: 5 * 1024 * 1024,
    allowed_mime_types: ['image/jpeg', 'image/png', 'image/webp'],
  });
});

test('không chấp nhận bucket đã tồn tại ở chế độ public', async () => {
  let lanGoi = 0;
  const kho = new KhoLuuTruTaiXe({
    url: 'https://project.supabase.co',
    serviceRoleKey: 'server-only',
    fetchImpl: async () => {
      lanGoi += 1;
      return lanGoi === 1
        ? phanHoi({ message: 'exists' }, 409)
        : phanHoi({ public: true });
    },
  });

  await assert.rejects(kho.damBaoBucketRiengTu(), {
    statusCode: 503,
    message: 'Bucket hồ sơ tài xế hiện không ở chế độ riêng tư.',
  });
});

test('tải ảnh, cấp URL ký ngắn hạn và xóa qua API riêng tư', async () => {
  const calls = [];
  const kho = new KhoLuuTruTaiXe({
    url: 'https://project.supabase.co',
    serviceRoleKey: 'server-only',
    fetchImpl: async (url, options) => {
      calls.push({ url, options });
      if (/\/object\/sign\/ho-so-tai-xe\/tai-xe\/7\/anh_chan_dung\/[0-9a-f-]+\.jpg$/.test(url)) {
        return phanHoi({ signedURL: '/object/sign/ho-so-tai-xe/photo?token=short' });
      }
      return phanHoi({});
    },
  });
  const path = await kho.taiLen({
    taiXeId: 7,
    loai: 'anh_chan_dung',
    noiDung: Buffer.from([0xff, 0xd8, 0xff, 0x01]),
    mimeType: 'image/jpeg',
  });
  const url = await kho.taoUrlKy(path);
  await kho.xoa(path);

  assert.match(path, /^tai-xe\/7\/anh_chan_dung\/[0-9a-f-]+\.jpg$/);
  assert.equal(url, 'https://project.supabase.co/storage/v1/object/sign/ho-so-tai-xe/photo?token=short');
  assert.equal(calls[0].options.headers['x-upsert'], 'false');
  assert.deepEqual(JSON.parse(calls[1].options.body), { expiresIn: 300 });
  assert.deepEqual(JSON.parse(calls[2].options.body), { prefixes: [path] });
  assert.ok(calls.every(({ options }) => options.headers.Authorization === 'Bearer server-only'));
});

test('kho bảo mẫu dùng bucket và tiền tố lưu trữ riêng', async () => {
  const calls = [];
  const kho = new KhoLuuTruTaiXe({
    url: 'https://project.supabase.co',
    serviceRoleKey: 'server-only',
    bucket: 'ho-so-bao-mau',
    pathPrefix: 'bao-mau',
    tenHoSo: 'bảo mẫu',
    fetchImpl: async (url, options) => {
      calls.push({ url, options });
      return phanHoi({ signedURL: '/object/sign/ho-so-bao-mau/photo?token=short' });
    },
  });

  const path = await kho.taiLenBaoMau({
    baoMauId: 8,
    loai: 'cccd_truoc',
    noiDung: Buffer.from([0xff, 0xd8, 0xff, 1]),
    mimeType: 'image/jpeg',
  });
  const url = await kho.taoUrlKy(path);

  assert.match(path, /^bao-mau\/8\/cccd_truoc\/[0-9a-f-]+\.jpg$/);
  assert.match(calls[0].url, /\/object\/ho-so-bao-mau\/bao-mau\/8\/cccd_truoc\//);
  assert.equal(url, 'https://project.supabase.co/storage/v1/object/sign/ho-so-bao-mau/photo?token=short');
  assert.ok(calls.every(({ options }) => options.headers.apikey === 'server-only'));
});

test('chưa cấu hình service role thì không tải tệp', async () => {
  const kho = new KhoLuuTruTaiXe({
    url: '',
    serviceRoleKey: '',
    fetchImpl: async () => phanHoi({}),
  });

  await assert.rejects(kho.taiLen({
    taiXeId: 7,
    loai: 'cccd_truoc',
    noiDung: Buffer.from([0xff, 0xd8, 0xff]),
    mimeType: 'image/jpeg',
  }), {
    statusCode: 503,
    message: 'Kho lưu trữ hồ sơ tài xế chưa được cấu hình trên máy chủ.',
  });
});
