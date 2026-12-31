const { Pool } = require('pg');
const path = require('node:path');
const fs = require('node:fs');
const { laMoiTruongDemoDuocPhep } = require('./staffEligibility');

// pg-connection-string sẽ ghi đè config.ssl bằng sslmode trong DATABASE_URL.
// Bỏ các tham số làm yếu TLS khỏi URL để chính sách an toàn của ứng dụng quyết định.
function chuanHoaChuoiKetNoi(chuoiKetNoi, { tatTls = false } = {}) {
  if (!chuoiKetNoi) return chuoiKetNoi;
  let url;
  try {
    url = new URL(chuoiKetNoi);
  } catch (_) {
    throw new Error('DATABASE_URL phai la URL hop le de cau hinh TLS an toan');
  }

  url.searchParams.delete('sslmode');
  url.searchParams.delete('ssl');
  if (tatTls) {
    url.searchParams.delete('sslrootcert');
    url.searchParams.delete('sslcert');
    url.searchParams.delete('sslkey');
  } else {
    for (const key of ['sslrootcert', 'sslcert', 'sslkey']) {
      const value = url.searchParams.get(key);
      if (value && !path.isAbsolute(value)) {
        const candidates = [
          path.resolve(__dirname, '..', value),
          path.resolve(process.cwd(), value),
          path.resolve(process.cwd(), 'backend', value),
          path.resolve(__dirname, '..', '..', 'backend', value),
        ];
        const existing = candidates.find((candidate) => fs.existsSync(candidate));
        url.searchParams.set(key, existing || candidates[0]);
      }
    }
  }
  return url.toString();
}

function taoCauHinhPool(env = process.env) {
  const cheDoSsl = (env.DATABASE_SSL || '').trim().toLowerCase();
  const cauHinh = { max: 5 };
  let tatTls = false;

  if (cheDoSsl === '' || ['verify-full', 'verify', '1', 'true'].includes(cheDoSsl)) {
    // Mặc định an toàn: TLS + xác thực chứng chỉ bằng CA hệ thống.
    cauHinh.ssl = { rejectUnauthorized: true };
  } else if (cheDoSsl === 'disable') {
    if (env.NODE_ENV === 'production') {
      throw new Error('DATABASE_SSL=disable khong duoc phep khi NODE_ENV=production');
    }
    cauHinh.ssl = false;
    tatTls = true;
  } else if (cheDoSsl === 'render-demo') {
    if (!laMoiTruongDemoDuocPhep(env)) {
      throw new Error('DATABASE_SSL=render-demo chi duoc phep tren database demo rieng');
    }
    cauHinh.ssl = { rejectUnauthorized: false };
  } else {
    throw new Error(
      `DATABASE_SSL=${cheDoSsl} khong hop le; chi ho tro verify-full hoac disable (chi local)`,
    );
  }

  if (env.DATABASE_URL) {
    cauHinh.connectionString = chuanHoaChuoiKetNoi(env.DATABASE_URL, { tatTls });
  }
  return cauHinh;
}

const cauHinhPool = taoCauHinhPool();

const pool = new Pool(cauHinhPool);

const truyVan = (sql, params) => pool.query(sql, params);

async function trongGiaoDich(callback) {
  const client = await pool.connect();
  const sauCommit = [];
  client.sauCommit = sauCommit;
  try {
    await client.query('BEGIN');
    const ketQua = await callback(client);
    await client.query('COMMIT');
    for (const viec of sauCommit.splice(0)) {
      try {
        viec();
      } catch (loiSauCommit) {
        console.error('Lỗi sau commit:', loiSauCommit?.message || loiSauCommit);
      }
    }
    return ketQua;
  } catch (e) {
    sauCommit.length = 0;
    await client.query('ROLLBACK');
    throw e;
  } finally {
    delete client.sauCommit;
    client.release();
  }
}

module.exports = { pool, truyVan, trongGiaoDich, taoCauHinhPool };
