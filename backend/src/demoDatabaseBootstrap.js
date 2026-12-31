const fs = require('node:fs/promises');
const path = require('node:path');
const { pool } = require('./db');
const { laMoiTruongDemoDuocPhep } = require('./staffEligibility');

function boQuyenSupabaseKhongCo(sql) {
  return sql
    .replace(/ALTER\s+DEFAULT\s+PRIVILEGES\b[\s\S]*?;/gi, '')
    .replace(/REVOKE\b[\s\S]*?FROM\s+(?:PUBLIC\s*,\s*)?anon\s*,\s*authenticated\s*;/gi, '');
}

async function khoiTaoDatabaseDemo() {
  if (!laMoiTruongDemoDuocPhep()) return false;
  if (String(process.env.BUSCARE_DEMO_BOOTSTRAP || '').toLowerCase() !== 'true') {
    return false;
  }
  if (String(process.env.ENABLE_DEMO_SEED || '').toLowerCase() !== 'true') {
    throw new Error('Database demo mới cần ENABLE_DEMO_SEED=true để khởi tạo lần đầu.');
  }
  if (!process.env.DEMO_SEED_PASSWORD) {
    throw new Error('Thiếu DEMO_SEED_PASSWORD để tạo tài khoản demo ban đầu.');
  }

  const client = await pool.connect();
  let daKhoa = false;
  let canNapDuLieuMau = false;
  try {
    await client.query('SELECT pg_advisory_lock($1)', [731082146]);
    daKhoa = true;
    const state = await client.query(`
      SELECT to_regclass('public.nguoi_dung') AS users,
        to_regclass('public.schema_migrations') AS migrations
    `);
    if (state.rows[0].users) {
      if (!state.rows[0].migrations) {
        throw new Error('Database demo có schema nhưng thiếu schema_migrations; không thể khởi tạo an toàn.');
      }
      const admin = await client.query(`
        SELECT 1 FROM nguoi_dung
        WHERE lower(btrim(email)) = 'admin@xetruong.vn'
        LIMIT 1
      `);
      canNapDuLieuMau = admin.rows.length === 0;
    } else {
      if (state.rows[0].migrations) {
        throw new Error('Database demo có migration nhưng thiếu schema cơ sở; không thể khởi tạo an toàn.');
      }
      const schemaPath = path.resolve(__dirname, '../schema.sql');
      const schemaSql = boQuyenSupabaseKhongCo(await fs.readFile(schemaPath, 'utf8'));
      if (/\b(?:anon|authenticated)\b/i.test(schemaSql)) {
        throw new Error('Schema demo vẫn chứa quyền Supabase không tương thích với PostgreSQL độc lập.');
      }

      const migrationDirectory = path.resolve(__dirname, '../migrations');
      const migrationNames = (await fs.readdir(migrationDirectory))
        .filter((name) => /^\d+_[a-z0-9_]+\.sql$/.test(name))
        .sort();

      await client.query('BEGIN');
      await client.query(schemaSql);
      await client.query(`
        CREATE TABLE schema_migrations (
          name TEXT PRIMARY KEY,
          applied_at TIMESTAMP NOT NULL DEFAULT NOW()
        )
      `);
      for (const name of migrationNames) {
        await client.query(
          'INSERT INTO schema_migrations (name) VALUES ($1)',
          [name],
        );
      }
      await client.query('COMMIT');
      canNapDuLieuMau = true;
    }
    if (canNapDuLieuMau) {
      const { napDuLieuMau } = require('./seed');
      await napDuLieuMau(process.env.DEMO_SEED_PASSWORD);
    }
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (_) {
      // The connection may not be inside a transaction.
    }
    throw error;
  } finally {
    if (daKhoa) {
      await client.query('SELECT pg_advisory_unlock($1)', [731082146]);
    }
    client.release();
  }

  return true;
}

module.exports = { boQuyenSupabaseKhongCo, khoiTaoDatabaseDemo };
