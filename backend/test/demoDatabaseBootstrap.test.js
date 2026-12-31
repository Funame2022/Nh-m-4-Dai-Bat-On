const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { boQuyenSupabaseKhongCo } = require('../src/demoDatabaseBootstrap');

test('boQuyenSupabaseKhongCo chi loai bo cac lenh phu thuoc role Supabase', () => {
  const sql = `
    CREATE TABLE demo_table (id INT);
    REVOKE ALL PRIVILEGES ON TABLE demo_table FROM anon, authenticated;
    ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
      REVOKE ALL ON TABLES FROM anon, authenticated;
    SELECT 1;
  `;

  const filtered = boQuyenSupabaseKhongCo(sql);

  assert.match(filtered, /CREATE TABLE demo_table/);
  assert.match(filtered, /SELECT 1/);
  assert.doesNotMatch(filtered, /anon|authenticated|ALTER DEFAULT PRIVILEGES/i);
});

test('schema demo tuong thich voi PostgreSQL doc lap va van giu cac bang nghiep vu', () => {
  const schema = fs.readFileSync(
    path.resolve(__dirname, '../schema.sql'),
    'utf8',
  );
  const filtered = boQuyenSupabaseKhongCo(schema);

  assert.match(filtered, /CREATE TABLE IF NOT EXISTS nguoi_dung/i);
  assert.match(filtered, /CREATE TABLE IF NOT EXISTS buscare_demo_config/i);
  assert.match(filtered, /CREATE TABLE IF NOT EXISTS diem_danh/i);
  assert.doesNotMatch(filtered, /\b(?:anon|authenticated)\b/i);
  assert.doesNotMatch(filtered, /ALTER DEFAULT PRIVILEGES/i);
});
