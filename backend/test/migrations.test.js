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
  const migrationTripLock = [];
  const migrationRouteGuidance = [];
  const migrationParentNotes = [];
  const migrationPartialDelivery = [];
  const migrationVehicleSweep = [];
  const migrationStaffing = [];
  const migrationDriverDemo = [];
  const migrationGlobalDemo = [];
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
      if (sql.includes('CREATE OR REPLACE FUNCTION chan_thay_doi_dang_ky_khi_chuyen_chua_ket_thuc')) {
        migrationRoster.push(sql);
      }
      if (sql.includes('CREATE TABLE IF NOT EXISTS don_nghi')) migrationNghiPhep.push(sql);
      if (sql.includes('CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien')) migrationPhanCong.push(sql);
      if (sql.includes('ADD COLUMN IF NOT EXISTS google_place_id VARCHAR(512)')) migrationPlaceId.push(sql);
      if (sql.includes('ADD COLUMN IF NOT EXISTS goong_place_id VARCHAR(512)')) migrationGoong.push(sql);
      if (sql.includes('ADD COLUMN IF NOT EXISTS chot_luc TIMESTAMP')) {
        migrationTripLock.push(sql);
      }
      if (sql.includes('CREATE TABLE IF NOT EXISTS phien_ban_tuyen')) {
        migrationRouteGuidance.push(sql);
      }
      if (sql.includes('CREATE TABLE IF NOT EXISTS ghi_chu_phu_huynh')) {
        migrationParentNotes.push(sql);
      }
      if (sql.includes("'PARTIAL'")) migrationPartialDelivery.push(sql);
      if (sql.includes('CREATE TABLE IF NOT EXISTS xac_nhan_quet_xe')) {
        migrationVehicleSweep.push(sql);
      }
      if (sql.includes('CREATE TABLE IF NOT EXISTS chuyen_di_quyet_dinh_nhan_su')) {
        migrationStaffing.push(sql);
      }
      if (sql.includes('CREATE TABLE IF NOT EXISTS tai_xe_demo_phe_duyet')) {
        migrationDriverDemo.push(sql);
      }
      if (sql.includes('CREATE TABLE IF NOT EXISTS buscare_demo_config')) {
        migrationGlobalDemo.push(sql);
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
  assert.equal(migrationRoster.length, 3);
  assert.match(migrationRoster[0], /BEFORE INSERT OR UPDATE OR DELETE ON dang_ky_tuyen/);
  assert.match(migrationRoster[0], /ORDER BY id\s+FOR UPDATE/);
  assert.match(migrationRoster[0], /ARRAY\[tuyen_cu, tuyen_moi\]/);
  assert.match(
    migrationRoster[0],
    /trang_thai IN \('CHUA_CHAY', 'DANG_CHAY'\)/,
  );
  assert.match(migrationRoster[0], /RAISE EXCEPTION[\s\S]*Hay ket thuc chuyen truoc/);
  assert.match(migrationRoster[1], /AND trang_thai = 'DANG_CHAY'/);
  assert.match(migrationRoster[2], /chot_luc IS NOT NULL/);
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
  assert.equal(migrationTripLock.length, 1);
  assert.match(migrationTripLock[0], /ADD COLUMN IF NOT EXISTS chot_luc TIMESTAMP/);
  assert.match(migrationTripLock[0], /ADD COLUMN IF NOT EXISTS cau_hinh_chot JSONB/);
  assert.match(migrationTripLock[0], /BEFORE UPDATE OR DELETE ON chuyen_di/);
  assert.match(migrationTripLock[0], /BEFORE INSERT OR UPDATE OR DELETE ON diem_dung/);
  assert.match(migrationTripLock[0], /trang_thai IN \('CHUA_CHAY', 'DANG_CHAY'\)/);
  assert.match(migrationTripLock[0], /Quan ly phai chot cau hinh truoc khi bat dau chuyen/);
  assert.equal(migrationRouteGuidance.length, 1);
  assert.match(migrationRouteGuidance[0], /CREATE TABLE IF NOT EXISTS phien_ban_tuyen/);
  assert.match(migrationRouteGuidance[0], /CREATE TABLE IF NOT EXISTS su_vu_lech_tuyen/);
  assert.match(migrationRouteGuidance[0], /CREATE TABLE IF NOT EXISTS yeu_cau_tuyen_thay_the/);
  assert.match(migrationRouteGuidance[0], /CREATE TABLE IF NOT EXISTS nhat_ky_kiem_toan/);
  assert.match(migrationRouteGuidance[0], /uq_yeu_cau_tuyen_cho_duyet/);
  assert.equal(migrationParentNotes.length, 1);
  assert.match(migrationParentNotes[0], /UNIQUE \(phu_huynh_id, ma_yeu_cau\)/);
  assert.match(migrationParentNotes[0], /'PARENT_NOTE_CREATED'/);
  assert.equal(migrationPartialDelivery.length, 1);
  assert.match(
    migrationPartialDelivery[0],
    /DROP CONSTRAINT IF EXISTS thong_bao_outbox_trang_thai_check/,
  );
  assert.equal(migrationVehicleSweep.length, 1);
  assert.match(migrationVehicleSweep[0], /UNIQUE \(chuyen_di_id, vai_tro\)/);
  assert.match(migrationVehicleSweep[0], /vai_tro <> 'QUAN_LY'.*ly_do_ngoai_le IS NULL/s);
  assert.equal(migrationStaffing.length, 1);
  assert.match(migrationStaffing[0], /'PENDING', 'REPLACED', 'DRIVER_ONLY'/);
  assert.match(migrationStaffing[0], /uq_chuyen_di_nhan_su_pending/);
  assert.match(migrationStaffing[0], /uq_ma_qr_hoc_sinh_active_owner/);
  assert.match(migrationStaffing[0], /row_number\(\) OVER[\s\S]*PARTITION BY phu_huynh_id, hoc_sinh_id/);
  assert.equal(migrationDriverDemo.length, 1);
  assert.match(migrationDriverDemo[0], /trang_thai IN \('DAT', 'THU_HOI'\)/);
  assert.match(migrationDriverDemo[0], /phien_ban_ho_so INT NOT NULL/);
  assert.match(migrationDriverDemo[0], /ENABLE ROW LEVEL SECURITY/);
  assert.equal(migrationGlobalDemo.length, 1);
  assert.match(migrationGlobalDemo[0], /che_do_demo BOOLEAN NOT NULL DEFAULT FALSE/);
  assert.match(migrationGlobalDemo[0], /ON CONFLICT \(id\) DO NOTHING/);
  assert.match(migrationGlobalDemo[0], /che_do_demo_cu BOOLEAN NOT NULL/);
  assert.match(migrationGlobalDemo[0], /ENABLE ROW LEVEL SECURITY/);
  const migrationFiles = fs
    .readdirSync(path.resolve(__dirname, '../migrations'))
    .filter((file) => /^\d+_.*\.sql$/.test(file));
  assert.equal(daApDung.size, migrationFiles.length);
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
  assert.match(schema, /chot_luc TIMESTAMP/);
  assert.match(schema, /cau_hinh_chot JSONB/);
  assert.match(schema, /CREATE TRIGGER trg_chan_thay_doi_chuyen_da_chot/);
  assert.match(schema, /CREATE TRIGGER trg_chan_sua_diem_dung_khi_chuyen_da_chot/);
  assert.match(schema, /ORDER BY id\s+FOR UPDATE/);
  assert.match(schema, /chot_luc IS NOT NULL/);
  assert.match(schema, /trang_thai IN \('CHUA_CHAY', 'DANG_CHAY'\)/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS don_nghi/);
  assert.match(schema, /trang_thai VARCHAR\(20\) NOT NULL DEFAULT 'PENDING'/);
  assert.match(schema, /CHECK \(den_ngay >= tu_ngay\)/);
  assert.match(schema, /phien_ban_phan_cong INT NOT NULL DEFAULT 1/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS thong_bao_nhan_vien/);
  assert.match(schema, /'ASSIGNMENT_CREATED', 'ASSIGNMENT_CHANGED'/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS phien_ban_tuyen/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS su_vu_lech_tuyen/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS quyet_dinh_tuyen/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS nhat_ky_kiem_toan/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS chuyen_di_quyet_dinh_nhan_su/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS tai_xe_demo_phe_duyet/);
  assert.match(schema, /idx_tai_xe_demo_phe_duyet_latest/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS buscare_demo_config/);
  assert.match(schema, /che_do_demo BOOLEAN NOT NULL DEFAULT FALSE/);
  assert.match(schema, /CREATE TABLE IF NOT EXISTS buscare_demo_config_audit/);
  assert.match(schema, /uq_chuyen_di_nhan_su_pending/);
  assert.match(schema, /uq_ma_qr_hoc_sinh_active_owner/);
  assert.match(schema, /ALTER TABLE chuyen_di_quyet_dinh_nhan_su ENABLE ROW LEVEL SECURITY/);
});

test('notification migrations retain legacy event types already stored in settings', () => {
  for (const file of [
    '023_parent_staff_notes.sql',
    '026_near_stop_notifications.sql',
    '029_staff_operations.sql',
  ]) {
    const migration = fs.readFileSync(
      path.resolve(__dirname, '../migrations', file),
      'utf8',
    );
    assert.match(migration, /'TRIP_DELAYED'/, file);
    assert.match(migration, /'GPS_STALE'/, file);
  }

  const schema = fs.readFileSync(path.resolve(__dirname, '../schema.sql'), 'utf8');
  assert.match(schema, /'TRIP_DELAYED'/);
  assert.match(schema, /'GPS_STALE'/);
});

test('public API hardening revokes client grants, enables RLS, and pins trigger search paths', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/030_lock_down_public_api.sql'),
    'utf8',
  );
  const schema = fs.readFileSync(path.resolve(__dirname, '../schema.sql'), 'utf8');

  for (const sql of [migration, schema]) {
    assert.match(sql, /REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon, authenticated/);
    assert.match(sql, /REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated/);
    assert.match(sql, /REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated/);
    assert.match(sql, /ALTER TABLE %I\.%I ENABLE ROW LEVEL SECURITY/);
    assert.match(sql, /SET search_path = public, pg_temp/);
  }

  for (const sql of [migration, schema]) {
    assert.match(sql, /ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public/);
    assert.match(sql, /REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC/);
  }
  assert.doesNotMatch(migration, /FORCE ROW LEVEL SECURITY/);
});

test('finalized trips may be deleted while their updates remain protected', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/031_allow_delete_completed_trips.sql'),
    'utf8',
  );
  const schema = fs.readFileSync(path.resolve(__dirname, '../schema.sql'), 'utf8');

  assert.match(
    schema,
    /IF TG_OP = 'DELETE' THEN\s+RETURN OLD;\s+END IF;/,
  );
  assert.match(migration, /IF TG_OP = 'DELETE' THEN\s+RETURN OLD;\s+END IF;/);
  assert.match(migration, /OLD\.trang_thai = 'CHUA_CHAY' AND NEW\.trang_thai = 'DANG_CHAY'/);
  assert.match(migration, /OLD\.trang_thai = 'DANG_CHAY' AND NEW\.trang_thai = 'HOAN_THANH'/);
  assert.match(migration, /IF OLD\.chot_luc IS NOT NULL THEN/);
  assert.match(migration, /Khong the sua cau hinh chuyen da duoc quan ly chot/);
});

test('auth session migration stores private metadata and locks new tables with RLS', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/032_auth_sessions_and_security_events.sql'),
    'utf8',
  );
  const schema = fs.readFileSync(path.resolve(__dirname, '../schema.sql'), 'utf8');

  for (const sql of [migration, schema]) {
    assert.match(sql, /CREATE TABLE IF NOT EXISTS phien_dang_nhap/);
    assert.match(sql, /CREATE TABLE IF NOT EXISTS su_kien_bao_mat/);
    assert.match(sql, /CREATE TABLE IF NOT EXISTS gioi_han_dang_nhap/);
    assert.match(sql, /ALTER TABLE phien_dang_nhap ENABLE ROW LEVEL SECURITY/);
    assert.match(sql, /ALTER TABLE su_kien_bao_mat ENABLE ROW LEVEL SECURITY/);
    assert.match(sql, /ALTER TABLE gioi_han_dang_nhap ENABLE ROW LEVEL SECURITY/);
    assert.match(sql, /FROM anon, authenticated/);
  }
  assert.match(migration, /REFERENCES nguoi_dung\(id\) ON DELETE CASCADE/);
  assert.match(migration, /khoa_bam TEXT PRIMARY KEY CHECK/);
  assert.doesNotMatch(migration, /(?:^|\s)(email|mat_khau_hash|jwt|token)\s+(text|varchar)/i);
});

test('security history migration enriches sessions and adds owned alert records', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/040_security_history_enrichment.sql'),
    'utf8',
  );

  assert.match(migration, /ADD COLUMN IF NOT EXISTS lan_hoat_dong_luc/);
  assert.match(migration, /CREATE TABLE IF NOT EXISTS canh_bao_bao_mat/);
  assert.match(migration, /REFERENCES nguoi_dung\(id\) ON DELETE CASCADE/);
  assert.match(migration, /ALTER TABLE canh_bao_bao_mat ENABLE ROW LEVEL SECURITY/);
  assert.doesNotMatch(migration, /\b(access_token|refresh_token|cookie|mat_khau)\b/i);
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

test('bucket tài liệu nhân sự là private và giới hạn đúng định dạng/dung lượng', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/037_private_staff_credentials_bucket.sql'),
    'utf8',
  );
  assert.match(migration, /staff-credentials/);
  assert.match(migration, /public = FALSE|public,\s*FALSE/);
  assert.match(migration, /10485760/);
  assert.match(migration, /application\/pdf/);
  assert.match(migration, /image\/heic/);
});

test('migration hồ sơ tài liệu tài xế có trạng thái, lịch sử, giới hạn dung lượng và RLS', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/036_driver_profile_documents.sql'),
    'utf8',
  );
  const schema = fs.readFileSync(
    path.resolve(__dirname, '../schema.sql'),
    'utf8',
  );

  for (const sql of [migration, schema]) {
    assert.match(sql, /CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu/);
    assert.match(sql, /CREATE TABLE IF NOT EXISTS tai_xe_ho_so_tai_lieu_lich_su/);
    assert.match(sql, /CCCD_TREN[\s\S]*GPLX_TREN/);
    assert.match(sql, /kich_thuoc BIGINT[\s\S]*10485760/);
    assert.match(sql, /trang_thai_ho_so/);
  }
  assert.match(migration, /ENABLE ROW LEVEL SECURITY/);
  assert.match(migration, /REVOKE ALL PRIVILEGES[\s\S]*FROM anon, authenticated/);
});

test('migration OCR lưu lịch sử extraction, provenance và fallback manual', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/041_driver_ocr_extraction_history.sql'),
    'utf8',
  );

  assert.match(migration, /CREATE TABLE IF NOT EXISTS tai_xe_ho_so_ocr_extraction/);
  assert.match(migration, /source_type VARCHAR\(20\)/);
  assert.match(migration, /is_manual_override BOOLEAN/);
  assert.match(migration, /confidence_score NUMERIC/);
  assert.match(migration, /fallback_required BOOLEAN/);
  assert.match(migration, /idx_tai_lieu_han_su_dung/);
  assert.match(migration, /idx_tai_xe_gplx_expiry/);
  assert.match(migration, /ENABLE ROW LEVEL SECURITY/);
});

test('migration đồng bộ hồ sơ nhân sự giữ đầy đủ CCCD, liên hệ khẩn cấp và tài liệu', () => {
  const migration = fs.readFileSync(
    path.resolve(__dirname, '../migrations/035_staff_profile_reconciliation.sql'),
    'utf8',
  );
  const schema = fs.readFileSync(
    path.resolve(__dirname, '../schema.sql'),
    'utf8',
  );

  for (const sql of [migration, schema]) {
    assert.match(sql, /ma_cccd/);
    assert.match(sql, /nguoi_lien_he_khan_cap/);
    assert.match(sql, /anh_chan_dung_path/);
  }
  assert.match(migration, /ADD COLUMN IF NOT EXISTS gplx_truoc_path TEXT/);
  assert.match(migration, /ADD COLUMN IF NOT EXISTS chung_chi_so_cuu_path TEXT/);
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
