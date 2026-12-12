const { test } = require('node:test');
const assert = require('node:assert/strict');
const { apDungMigrations } = require('../src/migrations');

test('chạy mỗi migration một lần và giải phóng khóa khi chạy lặp', async () => {
  const daApDung = new Set();
  const cacSqlMigration = [];
  const migrationChieu = [];
  const migrationHoSo = [];
  const migrationBaoMau = [];
  const migrationBaoMauCccd = [];
  const migrationThongBao = [];
  const migrationXoaThongBao = [];
  const cacKhoa = [];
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
      if (sql.includes('ALTER TABLE tai_xe')) migrationHoSo.push(sql);
      if (sql.includes('ALTER TABLE bao_mau')) migrationBaoMau.push(sql);
      if (sql.includes('bao_mau_ma_cccd_check')) migrationBaoMauCccd.push(sql);
      if (sql.includes('thong_bao_outbox')) migrationThongBao.push(sql);
      if (sql.includes('ADD COLUMN IF NOT EXISTS da_xoa_luc')) {
        migrationXoaThongBao.push(sql);
      }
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
  assert.equal(migrationHoSo.length, 1);
  assert.equal(migrationBaoMau.length, 2);
  assert.match(migrationHoSo[0], /ma_cccd/);
  assert.match(migrationHoSo[0], /anh_chan_dung_path/);
  assert.match(migrationHoSo[0], /trang_thai.*DANG_HOAT_DONG/s);
  assert.equal(migrationXoaThongBao.length, 1);
  assert.match(migrationXoaThongBao[0], /ADD COLUMN IF NOT EXISTS da_xoa_luc TIMESTAMP/);
  assert.match(migrationChieu[0], /CHECK\s*\(chieu IN \('DON_SANG', 'TRA_CHIEU'\)\)/);
  assert.match(migrationChieu[0], /UPDATE dang_ky_tuyen[\s\S]*WHEN 'DON' THEN 'DON_SANG'/);
  assert.match(migrationChieu[0], /UPDATE chuyen_di[\s\S]*WHEN 'TRA' THEN 'TRA_CHIEU'/);
  assert.match(migrationChieu[0], /Trung phan cong khi chuan hoa/);
  assert.match(migrationChieu[0], /chuyen_di_chieu_check/);
  assert.match(migrationBaoMau[0], /chung_chi_so_cuu/);
  assert.match(migrationBaoMau[0], /bao_mau_trang_thai_check/);
  assert.equal(migrationBaoMauCccd.length, 1);
  assert.match(migrationBaoMauCccd[0], /anh_chan_dung_path/);
  assert.match(migrationBaoMauCccd[0], /cccd_truoc_path/);
  assert.match(migrationBaoMauCccd[0], /chung_chi_so_cuu_path/);
  assert.match(migrationBaoMauCccd[0], /\[0-9\]\{9\}|\[0-9\]\{12\}/);
  assert.match(migrationBaoMauCccd[0], /ADD COLUMN ma_cccd VARCHAR\(20\)/);
  assert.match(migrationBaoMauCccd[0], /VALIDATE CONSTRAINT bao_mau_ma_cccd_check/);
  assert.equal(migrationThongBao.length, 1);
  assert.match(migrationThongBao[0], /ALTER COLUMN hoc_sinh_id DROP NOT NULL/);
  assert.match(migrationThongBao[0], /CREATE TABLE thong_bao_thiet_bi/);
  assert.match(migrationThongBao[0], /CREATE TABLE thong_bao_outbox/);
  assert.match(migrationThongBao[0], /ROUTE_ASSIGNED/);
  assert.equal(daApDung.size, 7);
  assert.equal(cacKhoa.length, 4);
  assert.equal(cacKhoa[0], 'lock:731082145');
  assert.equal(cacKhoa[3], 'unlock:731082145');
});
