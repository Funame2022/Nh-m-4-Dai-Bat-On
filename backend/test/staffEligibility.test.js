const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  danhGiaTaiXeChoXe,
  kiemTraTaiXeChoXe,
  laMoiTruongDemoDuocPhep,
} = require('../src/staffEligibility');

const NGAY = new Date('2027-01-15T00:00:00.000Z');
const XE = { hang_gplx_yeu_cau: 'D2' };
const ENV_KEYS = [
  'NODE_ENV',
  'BUSCARE_DEMO_SWITCH_ALLOWED',
  'BUSCARE_DEPLOYMENT_ENV',
  'BUSCARE_DEMO_DATABASE_HOST',
  'DATABASE_URL',
];

function hoSoTaiXe(overrides = {}) {
  return {
    dang_hoat_dong: true,
    so_gplx: 'GPLX-123',
    trang_thai_gplx: 'DAT',
    han_gplx: '2027-12-31',
    hang_gplx: 'D2',
    trang_thai_ho_so: 'ACTIVE',
    ho_ten: 'Tài Xế Demo',
    ma_cccd: '012345678901',
    ngay_sinh: '1990-01-01',
    han_cccd: '2030-01-01',
    que_quan: 'Hà Nội',
    dia_chi_thuong_tru: 'Hà Nội',
    nguoi_lien_he_khan_cap: 'Người liên hệ',
    sdt_lien_he_khan_cap: '0900000000',
    giay_to_bat_buoc_thieu: [],
    ...overrides,
  };
}

function docMoiTruongDemo() {
  const previous = Object.fromEntries(
    ENV_KEYS.map((key) => [key, process.env[key]]),
  );
  process.env.NODE_ENV = 'development';
  process.env.BUSCARE_DEMO_SWITCH_ALLOWED = 'true';
  process.env.BUSCARE_DEPLOYMENT_ENV = 'demo';
  process.env.BUSCARE_DEMO_DATABASE_HOST = '127.0.0.1';
  process.env.DATABASE_URL = 'postgres://demo@127.0.0.1:5433/buscare_demo';
  return () => {
    for (const [key, value] of Object.entries(previous)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  };
}

test('cho phép tài xế đủ hồ sơ, GPLX và đúng hạng xe', () => {
  assert.deepEqual(
    danhGiaTaiXeChoXe({
      taiXe: hoSoTaiXe(),
      xe: XE,
      now: NGAY,
    }),
    { duDieuKien: true, lyDo: [] },
  );
});

test('tắt demo thì chặn thiếu GPLX, giấy tờ, hồ sơ hoặc hạng xe', () => {
  const caKiemTra = [
    hoSoTaiXe({ trang_thai_gplx: 'CHO_XAC_MINH' }),
    hoSoTaiXe({ so_gplx: '' }),
    hoSoTaiXe({ han_gplx: '2027-01-14' }),
    hoSoTaiXe({ hang_gplx: null }),
    hoSoTaiXe({ giay_to_bat_buoc_thieu: ['CCCD_TREN', 'KHAM_SUCKHOE'] }),
    hoSoTaiXe({ trang_thai_ho_so: 'DRAFT' }),
    hoSoTaiXe({ han_cccd: '2027-01-14' }),
  ];

  for (const taiXe of caKiemTra) {
    assert.equal(
      danhGiaTaiXeChoXe({ taiXe, xe: XE, now: NGAY }).duDieuKien,
      false,
    );
  }
});

test('không tìm thấy hồ sơ thì không cho phân công hoặc bắt đầu', async () => {
  const result = await kiemTraTaiXeChoXe(
    { query: async () => ({ rows: [] }) },
    5,
    6,
  );
  assert.equal(result.duDieuKien, false);
  assert.match(result.lyDo[0], /Không tìm thấy/);
});

test('bật demo bỏ toàn bộ giấy tờ thật nhưng vẫn kiểm tra tài khoản và hạng xe mô phỏng', async () => {
  const restore = docMoiTruongDemo();
  const row = {
    ...hoSoTaiXe({
      so_gplx: null,
      trang_thai_gplx: 'CHO_XAC_MINH',
      han_gplx: null,
      trang_thai_ho_so: 'DRAFT',
      ma_cccd: null,
      han_cccd: null,
      giay_to_bat_buoc_thieu: ['CCCD_TREN', 'GPLX_TREN', 'KHAM_SUCKHOE'],
    }),
    tai_xe_dang_hoat_dong: true,
    xe_id: 7,
    hang_gplx_yeu_cau: 'D2',
    ho_so_phien_ban: 4,
  };
  const db = {
    query: async (sql) => sql.includes('buscare_demo_config')
      ? { rows: [{ che_do_demo: true }] }
      : { rows: [row] },
  };

  try {
    const result = await kiemTraTaiXeChoXe(db, 3, 7, { now: NGAY });
    assert.equal(result.duDieuKien, true);
    assert.equal(result.duocDuyetDemo, true);

    row.hang_gplx = null;
    const missingClass = await kiemTraTaiXeChoXe(db, 3, 7, { now: NGAY });
    assert.equal(missingClass.duDieuKien, false);

    row.hang_gplx = 'D2';
    row.tai_xe_dang_hoat_dong = false;
    const inactive = await kiemTraTaiXeChoXe(db, 3, 7, { now: NGAY });
    assert.equal(inactive.duDieuKien, false);
  } finally {
    restore();
  }
});

test('tắt demo yêu cầu giấy tờ thật kể cả khi hồ sơ còn thời hạn rà soát', async () => {
  const restore = docMoiTruongDemo();
  const row = {
    tai_xe_dang_hoat_dong: true,
    so_gplx: null,
    trang_thai_gplx: 'CHO_XAC_MINH',
    han_gplx: null,
    hang_gplx: 'D2',
    han_ho_so: '2027-01-30',
    trang_thai_ho_so: null,
    giay_to_bat_buoc_thieu: ['GPLX_TREN', 'KHAM_SUCKHOE'],
    xe_id: 7,
    hang_gplx_yeu_cau: 'D2',
  };
  const db = {
    query: async (sql) => sql.includes('buscare_demo_config')
      ? { rows: [{ che_do_demo: false }] }
      : { rows: [row] },
  };

  try {
    const result = await kiemTraTaiXeChoXe(db, 3, 7, {
      choPhepGiaiDoanRasoat: true,
      now: NGAY,
    });
    assert.equal(result.duDieuKien, false);
    assert.match(result.lyDo.join(' '), /chưa được Admin xác minh đạt/);
    assert.match(result.lyDo.join(' '), /Thiếu hoặc hết hạn giấy tờ bắt buộc/);
  } finally {
    restore();
  }
});

test('công tắc demo chỉ có hiệu lực trên deployment demo riêng không phải production', () => {
  const base = {
    BUSCARE_DEMO_SWITCH_ALLOWED: 'true',
    BUSCARE_DEPLOYMENT_ENV: 'demo',
    BUSCARE_DEMO_DATABASE_HOST: 'db-demo.example.com',
    NODE_ENV: 'staging',
    DATABASE_URL: 'postgres://demo@db-demo.example.com:5432/buscare_demo',
  };
  assert.equal(laMoiTruongDemoDuocPhep(base), true);
  assert.equal(
    laMoiTruongDemoDuocPhep({ ...base, NODE_ENV: 'production' }),
    false,
  );
  assert.equal(
    laMoiTruongDemoDuocPhep({ ...base, BUSCARE_DEPLOYMENT_ENV: 'production' }),
    false,
  );
  assert.equal(
    laMoiTruongDemoDuocPhep({ ...base, BUSCARE_DEMO_DATABASE_HOST: 'other.example.com' }),
    false,
  );
  assert.equal(
    laMoiTruongDemoDuocPhep({
      ...base,
      DATABASE_URL: 'postgres://demo@db-demo.example.com:5432/production',
    }),
    false,
  );
  assert.equal(
    laMoiTruongDemoDuocPhep({ ...base, BUSCARE_DEMO_SWITCH_ALLOWED: 'false' }),
    false,
  );
});

test('thiếu cấu hình database demo thì kiểm tra không được bỏ giấy tờ thật', async () => {
  const restore = docMoiTruongDemo();
  const row = {
    ...hoSoTaiXe({ so_gplx: null, trang_thai_gplx: 'CHO_XAC_MINH' }),
    tai_xe_dang_hoat_dong: true,
    xe_id: 7,
    hang_gplx_yeu_cau: 'D2',
  };
  const db = {
    query: async (sql) => sql.includes('buscare_demo_config')
      ? { rows: [] }
      : { rows: [row] },
  };

  try {
    await assert.rejects(
      kiemTraTaiXeChoXe(db, 3, 7, { now: NGAY }),
      /Thiếu cấu hình database demo/,
    );
  } finally {
    restore();
  }
});
