const { test } = require('node:test');
const assert = require('node:assert/strict');
const { apDungMigrations } = require('../src/migrations');

test('chạy mỗi migration một lần và giải phóng khóa khi chạy lặp', async () => {
  const daApDung = new Set();
  const cacSqlMigration = [];
  const cacKhoa = [];
  const migrationChieu = [];
  const migrationChuyen = [];
  const migrationTuyChon = [];
  const client = {
    async query(sql, params = []) {
      if (sql.includes('pg_advisory_lock')) cacKhoa.push(`lock:${params[0]}`);
      if (sql.includes('pg_advisory_unlock')) cacKhoa.push(`unlock:${params[0]}`);
      if (sql.includes('SELECT 1 FROM schema_migrations')) {
        return { rows: daApDung.has(params[0]) ? [{ '?column?': 1 }] : [] };
      }
      if (sql.startsWith('CREATE TABLE IF NOT EXISTS thong_bao_cai_dat')) {
        cacSqlMigration.push(sql);
      }
      if (sql.includes('dang_ky_tuyen_chieu_check')) migrationChieu.push(sql);
      if (sql.includes('chuyen_di_tuyen_id_ngay_chieu_key')) migrationChuyen.push(sql);
      if (sql.includes('ALTER COLUMN gio_du_kien DROP NOT NULL')) migrationTuyChon.push(sql);
      if (sql.includes('INSERT INTO schema_migrations')) daApDung.add(params[0]);
      return { rows: [] };
    },
    release() {},
  };
  const pool = { connect: async () => client };

  await apDungMigrations(pool);
  await apDungMigrations(pool);

  assert.equal(cacSqlMigration.length, 1);
  assert.equal(migrationChieu.length, 1);
  assert.match(migrationChieu[0], /CHECK\s*\(chieu IN \('DON_SANG', 'TRA_CHIEU'\)\)/);
  assert.match(migrationChieu[0], /UPDATE dang_ky_tuyen[\s\S]*WHEN 'DON' THEN 'DON_SANG'/);
  assert.match(migrationChieu[0], /UPDATE chuyen_di[\s\S]*WHEN 'TRA' THEN 'TRA_CHIEU'/);
  assert.equal(migrationChuyen.length, 1);
  assert.match(migrationChuyen[0], /GROUP BY tuyen_id, ngay, chieu[\s\S]*HAVING count\(\*\) > 1/);
  assert.match(migrationChuyen[0], /UNIQUE \(tuyen_id, ngay, chieu\)/);
  assert.equal(migrationTuyChon.length, 1);
  assert.match(migrationTuyChon[0], /ALTER TABLE nguoi_dung ALTER COLUMN sdt DROP NOT NULL/);
  assert.match(migrationTuyChon[0], /ALTER TABLE xe ALTER COLUMN suc_chua SET DEFAULT 29/);
  assert.match(migrationTuyChon[0], /ALTER COLUMN quan_he SET DEFAULT 'PHU_HUYNH'/);
  assert.equal(daApDung.size, 4);
  assert.equal(cacKhoa.length, 4);
  assert.equal(cacKhoa[0], 'lock:731082145');
  assert.equal(cacKhoa[3], 'unlock:731082145');
});
