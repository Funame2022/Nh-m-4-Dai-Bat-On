const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { apDungMigrations } = require('../src/migrations');

test('chạy mỗi migration một lần và giải phóng khóa khi chạy lặp', async () => {
  const daApDung = new Set();
  const cacSqlMigration = [];
  const cacKhoa = [];
  const migrationChieu = [];
  const migrationChuyen = [];
  const migrationTuyChon = [];
  const migrationAnToan = [];
  const migrationRoster = [];
  const migrationNghiPhep = [];
  const migrationPhanCong = [];
  const migrationPlaceId = [];
  const migrationGoong = [];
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
      if (sql.includes('dang_ky_tuyen_diem_dung_tuyen_fkey')) migrationAnToan.push(sql);
      if (sql.includes('chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc')) migrationRoster.push(sql);
      if (sql.includes('CREATE TABLE IF NOT EXISTS don_nghi')) migrationNghiPhep.push(sql);
      if (sql.includes('CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien')) migrationPhanCong.push(sql);
      if (sql.includes('ADD COLUMN IF NOT EXISTS google_place_id VARCHAR(512)')) migrationPlaceId.push(sql);
      if (sql.includes('ADD COLUMN IF NOT EXISTS goong_place_id VARCHAR(512)')) migrationGoong.push(sql);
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
  assert.equal(migrationAnToan.length, 1);
  assert.match(migrationAnToan[0], /RAISE EXCEPTION[\s\S]*diem_dung_id khong thuoc tuyen_id/);
  assert.match(migrationAnToan[0], /UNIQUE \(id, tuyen_id\)/);
  assert.match(
    migrationAnToan[0],
    /FOREIGN KEY \(diem_dung_id, tuyen_id\)\s*REFERENCES diem_dung \(id, tuyen_id\)/,
  );
  assert.match(migrationAnToan[0], /ADD COLUMN IF NOT EXISTS dang_hoat_dong BOOLEAN NOT NULL DEFAULT TRUE/);
  assert.equal(migrationRoster.length, 2);
  assert.match(migrationRoster[0], /BEFORE INSERT OR UPDATE OR DELETE ON dang_ky_tuyen/);
  assert.match(migrationRoster[0], /ORDER BY id\s+FOR UPDATE/);
  assert.match(migrationRoster[0], /ARRAY\[tuyen_cu, tuyen_moi\]/);
  assert.match(
    migrationRoster[0],
    /trang_thai IN \('CHUA_CHAY', 'DANG_CHAY'\)/,
  );
  assert.match(migrationRoster[0], /RAISE EXCEPTION[\s\S]*Hay ket thuc chuyen truoc/);
  assert.match(migrationRoster[1], /AND trang_thai = 'DANG_CHAY'/);
  assert.equal(migrationNghiPhep.length, 1);
  assert.match(migrationNghiPhep[0], /trang_thai VARCHAR\(20\) NOT NULL DEFAULT 'PENDING'/);
  assert.match(migrationNghiPhep[0], /CHECK \(den_ngay >= tu_ngay\)/);
  assert.match(migrationNghiPhep[0], /nguoi_duyet_id INT REFERENCES nguoi_dung\(id\)/);
  assert.match(migrationNghiPhep[0], /idx_don_nghi_nhan_vien_ngay/);
  assert.equal(migrationPhanCong.length, 1);
  assert.match(migrationPhanCong[0], /ADD COLUMN IF NOT EXISTS phien_ban_phan_cong INT NOT NULL DEFAULT 1/);
  assert.match(migrationPhanCong[0], /CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien/);
  assert.match(migrationPhanCong[0], /loai_su_kien VARCHAR\(30\) NOT NULL/);
  assert.match(migrationPhanCong[0], /'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED'/);
  assert.match(migrationPhanCong[0], /khoa_chong_trung VARCHAR\(200\) NOT NULL UNIQUE/);
  assert.match(migrationPhanCong[0], /idx_thong_bao_nhan_vien_nguoi_nhan/);
  assert.equal(migrationPlaceId.length, 1);
  assert.match(migrationPlaceId[0], /ALTER COLUMN vi_do DROP NOT NULL/);
  assert.match(migrationPlaceId[0], /ALTER COLUMN kinh_do DROP NOT NULL/);
  assert.match(migrationPlaceId[0], /ADD COLUMN IF NOT EXISTS google_place_id VARCHAR\(512\)/);
  assert.match(migrationPlaceId[0], /diem_dung_vi_tri_hop_le_check CHECK/);
  assert.equal(migrationGoong.length, 1);
  assert.match(migrationGoong[0], /ADD COLUMN IF NOT EXISTS goong_place_id VARCHAR\(512\)/);
  assert.match(migrationGoong[0], /ADD COLUMN IF NOT EXISTS dia_chi TEXT/);
  assert.match(migrationGoong[0], /diem_dung_vi_tri_hop_le_check CHECK/);
  assert.match(migrationGoong[0], /diem_dung_goong_place_id_khac_rong_check/);
  assert.equal(daApDung.size, 20);
  assert.equal(cacKhoa.length, 4);
  assert.equal(cacKhoa[0], 'lock:731082145');
  assert.equal(cacKhoa[3], 'unlock:731082145');
});

test('schema.sql dong bo rang buoc composite va trigger bao ve diem danh', () => {
  const schema = fs.readFileSync(path.resolve(__dirname, '../schema.sql'), 'utf8');

  assert.match(schema, /UNIQUE \(id, tuyen_id\)/);
  assert.match(
    schema,
    /FOREIGN KEY \(diem_dung_id, tuyen_id\) REFERENCES diem_dung\(id, tuyen_id\)/,
  );
  assert.match(schema, /dang_hoat_dong BOOLEAN NOT NULL DEFAULT TRUE/);
  assert.match(
    schema,
    /CREATE UNIQUE INDEX IF NOT EXISTS nguoi_dung_email_ci_key\s+ON nguoi_dung \(lower\(btrim\(email\)\)\)/,
  );
  assert.match(
    schema,
    /CREATE UNIQUE INDEX IF NOT EXISTS phu_huynh_hoc_sinh_hoc_sinh_id_key\s+ON phu_huynh_hoc_sinh \(hoc_sinh_id\)/,
  );
  assert.match(schema, /do_chinh_xac DOUBLE PRECISION/);
  assert.match(schema, /thoi_diem_do TIMESTAMP/);
  assert.match(schema, /google_place_id VARCHAR\(512\)/);
  assert.match(schema, /goong_place_id VARCHAR\(512\)/);
  assert.match(schema, /dia_chi TEXT/);
  assert.match(schema, /diem_dung_goong_place_id_khac_rong_check/);
  assert.match(schema, /vi_do DOUBLE PRECISION,/);
  assert.match(schema, /da_chap_nhan BOOLEAN NOT NULL DEFAULT FALSE/);
  assert.match(schema, /nguoi_dung_id INT REFERENCES nguoi_dung\(id\)/);
  assert.match(schema, /CREATE TRIGGER trg_kiem_tra_diem_danh_thuoc_chuyen/);
  assert.match(
    schema,
    /CREATE TRIGGER trg_chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc/,
  );
  assert.match(schema, /ORDER BY id\s+FOR UPDATE/);
  assert.match(schema, /AND trang_thai = 'DANG_CHAY'/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS don_nghi/);
  assert.match(schema, /trang_thai VARCHAR\(20\) NOT NULL DEFAULT 'PENDING'/);
  assert.match(schema, /CHECK \(den_ngay >= tu_ngay\)/);
  assert.match(schema, /phien_ban_phan_cong INT NOT NULL DEFAULT 1/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien/);
  assert.match(schema, /'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED'/);
});

test('migration chặn email trùng sau khi chuẩn hóa và tạo unique index không phân biệt hoa thường', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/010_case_insensitive_user_email.sql'),
    'utf8',
  );

  assert.match(migration, /GROUP BY lower\(btrim\(email\)\)[\s\S]*HAVING count\(\*\) > 1/);
  assert.match(migration, /RAISE EXCEPTION[\s\S]*normalized duplicate emails/);
  assert.match(
    migration,
    /CREATE UNIQUE INDEX IF NOT EXISTS nguoi_dung_email_ci_key\s+ON nguoi_dung \(lower\(btrim\(email\)\)\)/,
  );
});

test('migration chặn học sinh có nhiều phụ huynh và thêm metadata GPS', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/011_parent_student_unique_and_gps_precision.sql'),
    'utf8',
  );

  assert.match(migration, /GROUP BY hoc_sinh_id[\s\S]*HAVING count\(\*\) > 1/);
  assert.match(migration, /RAISE EXCEPTION[\s\S]*duplicate student IDs/);
  assert.match(
    migration,
    /CREATE UNIQUE INDEX IF NOT EXISTS phu_huynh_hoc_sinh_hoc_sinh_id_key\s+ON phu_huynh_hoc_sinh \(hoc_sinh_id\)/,
  );
  assert.match(migration, /ADD COLUMN IF NOT EXISTS do_chinh_xac DOUBLE PRECISION/);
  assert.match(migration, /ADD COLUMN IF NOT EXISTS thoi_diem_do TIMESTAMP/);
});

test('migration cho phép cấu hình cảnh báo trễ và mất GPS theo vai trò', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/020_trip_delay_and_gps_alerts.sql'),
    'utf8',
  );

  assert.match(migration, /'TRIP_DELAYED', 'GPS_STALE'/);
  assert.match(migration, /'ABSENCE_APPROVED', 'ABSENCE_REJECTED', 'TRIP_DELAYED'/);
});
