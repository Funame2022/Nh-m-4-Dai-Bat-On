const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { X509Certificate } = require('node:crypto');

const pgPath = require.resolve('pg');
const dbPath = require.resolve('../src/db');
const pgCacheGoc = require.cache[pgPath];
const Client = require('pg/lib/client');

const CAC_BIEN = [
  'DATABASE_URL',
  'DATABASE_SSL',
  'NODE_ENV',
  'PGSSLMODE',
  'BUSCARE_DEMO_SWITCH_ALLOWED',
  'BUSCARE_DEPLOYMENT_ENV',
  'BUSCARE_DEMO_DATABASE_HOST',
];
const moiTruongGoc = {};
for (const ten of CAC_BIEN) moiTruongGoc[ten] = process.env[ten];

let poolConfig;
let soLanTaoPool = 0;

function datLaiMoiTruong() {
  for (const ten of CAC_BIEN) {
    if (moiTruongGoc[ten] === undefined) delete process.env[ten];
    else process.env[ten] = moiTruongGoc[ten];
  }
}

function taiDbVoiMoiTruong(env) {
  datLaiMoiTruong();
  for (const [ten, giaTri] of Object.entries(env)) {
    if (giaTri === undefined) delete process.env[ten];
    else process.env[ten] = giaTri;
  }

  poolConfig = undefined;
  soLanTaoPool = 0;

  class FakePool {
    constructor(config) {
      soLanTaoPool += 1;
      poolConfig = config;
    }
    query() {}
    connect() {}
    end() {}
  }

  require.cache[pgPath] = {
    id: pgPath,
    filename: pgPath,
    loaded: true,
    exports: { Pool: FakePool },
  };
  delete require.cache[dbPath];
  return require('../src/db');
}

afterEach(() => {
  datLaiMoiTruong();
  if (pgCacheGoc) require.cache[pgPath] = pgCacheGoc;
  else delete require.cache[pgPath];
  delete require.cache[dbPath];
});

const URL_KHONG_SSL =
  'postgres://demo:demo@db.example.com:5432/app';

test('gói backend có CA Supabase tại đường dẫn tương đối dùng trên Render', () => {
  const certPath = path.join(__dirname, '../prod-ca-2021.crt');
  const cert = new X509Certificate(fs.readFileSync(certPath));

  assert.equal(cert.ca, true);
});

test('mặc định dùng TLS và bắt buộc xác thực chứng chỉ', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'development',
    DATABASE_URL: URL_KHONG_SSL,
  });

  assert.equal(soLanTaoPool, 1);
  assert.deepEqual(poolConfig.ssl, { rejectUnauthorized: true });
  assert.doesNotMatch(poolConfig.connectionString, /sslmode/);
});

test('sslmode yếu trong URL bị bỏ để không ghi đè TLS an toàn', () => {
  for (const mode of ['require', 'no-verify']) {
    taiDbVoiMoiTruong({
      NODE_ENV: 'development',
      DATABASE_URL: `${URL_KHONG_SSL}?sslmode=${mode}`,
    });

    assert.deepEqual(poolConfig.ssl, { rejectUnauthorized: true });
    assert.doesNotMatch(poolConfig.connectionString, /sslmode/);
  }
});

test('pg thực tế không còn ghi đè ssl sau khi bỏ sslmode khỏi URL', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'development',
    DATABASE_URL: `${URL_KHONG_SSL}?sslmode=no-verify`,
  });

  const client = new Client({
    connectionString: poolConfig.connectionString,
    ssl: poolConfig.ssl,
  });

  assert.deepEqual(client.connectionParameters.ssl, {
    rejectUnauthorized: true,
  });
});

test('giữ cấu hình CA của nhà cung cấp khi URL có sslrootcert', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'development',
    DATABASE_URL: `${URL_KHONG_SSL}?sslmode=require&sslrootcert=/tmp/provider-ca.pem`,
  });

  assert.deepEqual(poolConfig.ssl, { rejectUnauthorized: true });
  assert.match(poolConfig.connectionString, /sslrootcert=/);
  assert.doesNotMatch(poolConfig.connectionString, /sslmode/);
});

test('sslrootcert tương đối được chuẩn hóa theo thư mục backend', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'production',
    DATABASE_URL: `${URL_KHONG_SSL}?sslrootcert=./prod-ca-2021.crt`,
  });

  const url = new URL(poolConfig.connectionString);
  assert.equal(
    url.searchParams.get('sslrootcert'),
    path.resolve(__dirname, '../prod-ca-2021.crt'),
  );
});

test('DATABASE_SSL=disable chỉ được dùng ngoài production', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'development',
    DATABASE_SSL: 'disable',
    DATABASE_URL: `${URL_KHONG_SSL}?sslmode=require&sslrootcert=/tmp/provider-ca.pem`,
  });

  assert.equal(poolConfig.ssl, false);
  assert.doesNotMatch(poolConfig.connectionString, /sslmode|sslrootcert/);
});

test('từ chối DATABASE_SSL=disable khi NODE_ENV=production', () => {
  assert.throws(
    () => taiDbVoiMoiTruong({
      NODE_ENV: 'production',
      DATABASE_SSL: 'disable',
      DATABASE_URL: URL_KHONG_SSL,
    }),
    /NODE_ENV=production/,
  );
  assert.equal(soLanTaoPool, 0);
});

test('giá trị DATABASE_SSL lạ bị từ chối và không tạo pool', () => {
  for (const giaTri of ['require', 'no-verify', 'insecure', 'bogus']) {
    assert.throws(
      () => taiDbVoiMoiTruong({
        NODE_ENV: 'development',
        DATABASE_SSL: giaTri,
        DATABASE_URL: URL_KHONG_SSL,
      }),
      /khong hop le/,
    );
    assert.equal(soLanTaoPool, 0);
  }
});

test('DATABASE_SSL=verify-full vẫn bật xác thực chứng chỉ', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'production',
    DATABASE_SSL: 'verify-full',
    DATABASE_URL: URL_KHONG_SSL,
  });

  assert.deepEqual(poolConfig.ssl, { rejectUnauthorized: true });
});

test('DATABASE_SSL=render-demo chi bo qua verify CA tren database demo rieng', () => {
  taiDbVoiMoiTruong({
    NODE_ENV: 'demo',
    DATABASE_SSL: 'render-demo',
    DATABASE_URL: 'postgres://demo:demo@internal-db.example.com:5432/buscare_demo',
    BUSCARE_DEMO_SWITCH_ALLOWED: 'true',
    BUSCARE_DEPLOYMENT_ENV: 'demo',
    BUSCARE_DEMO_DATABASE_HOST: 'internal-db.example.com',
  });

  assert.deepEqual(poolConfig.ssl, { rejectUnauthorized: false });
});

test('DATABASE_SSL=render-demo bi tu choi neu khong khop deployment va database demo', () => {
  assert.throws(
    () => taiDbVoiMoiTruong({
      NODE_ENV: 'production',
      DATABASE_SSL: 'render-demo',
      DATABASE_URL: URL_KHONG_SSL,
      BUSCARE_DEMO_SWITCH_ALLOWED: 'true',
      BUSCARE_DEPLOYMENT_ENV: 'demo',
      BUSCARE_DEMO_DATABASE_HOST: 'db.example.com',
    }),
    /chi duoc phep tren database demo rieng/,
  );
  assert.equal(soLanTaoPool, 0);
});
