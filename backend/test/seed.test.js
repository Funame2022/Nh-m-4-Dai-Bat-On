const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');

const MAT_KHAU_DEMO = 'MatKhauDemoManh123!';

function ganEnv(ten, giaTri) {
  if (giaTri === undefined) delete process.env[ten];
  else process.env[ten] = giaTri;
}

const trangThai = {
  cacLenh: [],
  soLanGiaoDich: 0,
  daDongPool: false,
  query: async () => ({ rows: [{ id: 1 }] }),
};

const fakeDb = {
  pool: {
    end: async () => {
      trangThai.daDongPool = true;
    },
  },
  truyVan: async () => {
    throw new Error('seed phai dung client trong giao dich');
  },
  trongGiaoDich: async (callback) => {
    trangThai.soLanGiaoDich += 1;
    return callback({
      query: (sql, params) => {
        trangThai.cacLenh.push({ sql, params });
        return trangThai.query(sql, params);
      },
    });
  },
};

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: fakeDb,
};

const seed = require('../src/seed');
const soLenhKhiRequire = trangThai.cacLenh.length;

beforeEach(() => {
  trangThai.cacLenh = [];
  trangThai.soLanGiaoDich = 0;
  trangThai.daDongPool = false;
  trangThai.query = async (sql) => {
    if (/SELECT id, vai_tro, dang_hoat_dong FROM nguoi_dung WHERE lower\(btrim\(email\)\) = \$1/.test(sql)) {
      return { rows: [] };
    }
    return { rows: [{ id: 1 }] };
  };
});

function taoDbDiemDungGiaLap(dsBanDau) {
  const state = { stops: dsBanDau.map((diem) => ({ ...diem })) };
  let idTiepTheo = Math.max(0, ...state.stops.map((diem) => diem.id)) + 1;

  trangThai.query = async (sql, params = []) => {
    const lenh = sql.replace(/\s+/g, ' ').trim();

    if (/SELECT id, vai_tro, dang_hoat_dong FROM nguoi_dung WHERE lower\(btrim\(email\)\) = \$1/.test(lenh)) {
      return { rows: [] };
    }

    if (/FROM diem_dung dd/.test(lenh)) {
      return {
        rows: state.stops
          .slice()
          .sort((a, b) => a.id - b.id)
          .map((diem) => ({ ...diem })),
      };
    }

    if (/^UPDATE diem_dung SET thu_tu = \$1, ten = \$2, vi_do = \$3, kinh_do = \$4, gio_du_kien = \$5 WHERE id = \$6/.test(lenh)) {
      const [thu_tu, ten, vi_do, kinh_do, gio_du_kien, id] = params;
      const diem = state.stops.find((d) => d.id === id);
      Object.assign(diem, { thu_tu, ten, vi_do, kinh_do, gio_du_kien });
      return { rows: [{ ...diem }] };
    }

    if (/^UPDATE diem_dung SET thu_tu = \$1 WHERE id = \$2/.test(lenh)) {
      const [thu_tu, id] = params;
      const diem = state.stops.find((d) => d.id === id);
      diem.thu_tu = thu_tu;
      return { rows: [{ ...diem }] };
    }

    if (/^INSERT INTO diem_dung/.test(lenh)) {
      const [tuyen_id, thu_tu, ten, vi_do, kinh_do, gio_du_kien] = params;
      const diem = {
        id: idTiepTheo,
        tuyen_id,
        thu_tu,
        ten,
        vi_do,
        kinh_do,
        gio_du_kien,
        co_dang_ky: false,
        co_diem_danh: false,
      };
      idTiepTheo += 1;
      state.stops.push(diem);
      return { rows: [{ ...diem }] };
    }

    if (/^DELETE FROM diem_dung/.test(lenh)) {
      const [id, tuyen_id] = params;
      state.stops = state.stops.filter(
        (diem) => !(diem.id === id && diem.tuyen_id === tuyen_id)
      );
      return { rows: [] };
    }

    return { rows: [{ id: 1 }] };
  };

  return state;
}

test('require seed khong tu dong nap du lieu', () => {
  assert.equal(typeof seed.napDuLieuMau, 'function');
  assert.equal(typeof seed.main, 'function');
  assert.equal(soLenhKhiRequire, 0);
});

test('seed dung DON_SANG hop le cho dang ky va chuyen di', async () => {
  await seed.napDuLieuMau(MAT_KHAU_DEMO);

  const cacLenhLienQuan = trangThai.cacLenh.filter(({ sql }) =>
    /INSERT INTO (dang_ky_tuyen|chuyen_di)/.test(sql)
  );
  assert.equal(
    cacLenhLienQuan.filter(({ sql }) => /INSERT INTO dang_ky_tuyen/.test(sql)).length,
    2
  );
  assert.equal(
    cacLenhLienQuan.filter(({ sql }) => /INSERT INTO chuyen_di/.test(sql)).length,
    1
  );

  const giaTriChieu = [];
  for (const { sql, params } of cacLenhLienQuan) {
    assert.doesNotMatch(sql, /'DON'(?!_)/);
    assert.doesNotMatch(sql, /'TRA_CHIEU'/);
    giaTriChieu.push(
      ...params.filter(
        (giaTri) => giaTri === 'DON' || giaTri === 'DON_SANG' || giaTri === 'TRA_CHIEU'
      )
    );
  }

  assert.deepEqual(giaTriChieu, ['DON_SANG', 'DON_SANG', 'DON_SANG']);
  for (const giaTri of giaTriChieu) {
    assert.ok(['DON_SANG', 'TRA_CHIEU'].includes(giaTri));
  }
});

test('seed khong reset trang thai va thoi diem cua chuyen di khi chay lai', async () => {
  await seed.napDuLieuMau(MAT_KHAU_DEMO);

  const lenhChuyenDi = trangThai.cacLenh.find(({ sql }) => /INSERT INTO chuyen_di/.test(sql));
  assert.ok(lenhChuyenDi);
  assert.match(lenhChuyenDi.sql, /ON CONFLICT \(tuyen_id, ngay, chieu\) DO NOTHING/);
  assert.doesNotMatch(lenhChuyenDi.sql, /DO UPDATE/);
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /UPDATE chuyen_di/.test(sql)));
});

test('seed chay trong mot giao dich va khong ghi de thong tin xac thuc', async () => {
  await seed.napDuLieuMau(MAT_KHAU_DEMO);

  assert.equal(trangThai.soLanGiaoDich, 1);

  const timLenh = (regex) => trangThai.cacLenh.find(({ sql }) => regex.test(sql))?.sql || '';

  assert.doesNotMatch(timLenh(/INSERT INTO nguoi_dung/), /ON CONFLICT \(email\)/);
  assert.ok(
    !trangThai.cacLenh.some(({ sql }) =>
      /UPDATE nguoi_dung[\s\S]*(mat_khau_hash|vai_tro|dang_hoat_dong)/.test(sql)
    )
  );
  assert.match(
    timLenh(/INSERT INTO tai_xe/),
    /ON CONFLICT \(nguoi_dung_id\) DO UPDATE/
  );
  assert.match(timLenh(/INSERT INTO xe/), /ON CONFLICT \(bien_so\) DO UPDATE/);
  assert.match(timLenh(/INSERT INTO hoc_sinh/), /ON CONFLICT \(ma_hs\) DO UPDATE/);
  const taiKhoanChen = trangThai.cacLenh.filter(({ sql }) =>
    /INSERT INTO nguoi_dung/.test(sql)
  );
  assert.equal(taiKhoanChen.length, 3);
  assert.deepEqual(
    taiKhoanChen.map(({ params }) => params[4]).sort(),
    ['BAO_MAU', 'QUAN_LY', 'TAI_XE'],
  );
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /PHU_HUYNH/.test(sql)));
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /phu_huynh_hoc_sinh/.test(sql)));
});

test('seed khoi phuc diem dung bi doi thu tu/ten ma khong tao ban trung', async () => {
  const state = taoDbDiemDungGiaLap([
    {
      id: 1, tuyen_id: 1, thu_tu: 2, ten: 'Nhà thờ Đức Bà (Q1) - da doi ten',
      vi_do: 10.1, kinh_do: 106.1, gio_du_kien: '09:00', co_dang_ky: true, co_diem_danh: false,
    },
    {
      id: 2, tuyen_id: 1, thu_tu: 2, ten: 'Chợ Bến Thành (Q1)',
      vi_do: 10.7725, kinh_do: 106.6980, gio_du_kien: '06:45', co_dang_ky: false, co_diem_danh: false,
    },
    {
      id: 3, tuyen_id: 1, thu_tu: 3, ten: 'Cổng trường THPT Thực Hành Sài Gòn',
      vi_do: 10.7599, kinh_do: 106.6822, gio_du_kien: '07:05', co_dang_ky: false, co_diem_danh: false,
    },
  ]);

  await seed.napDuLieuMau(MAT_KHAU_DEMO);

  const thuTu = new Map();
  for (const diem of state.stops) {
    assert.ok(!thuTu.has(diem.thu_tu), `trung thu_tu ${diem.thu_tu}`);
    thuTu.set(diem.thu_tu, diem);
  }

  assert.equal(state.stops.length, 3);
  assert.ok(state.stops.some((diem) => diem.id === 1), 'giu diem dang duoc tham chieu');
  assert.equal(thuTu.get(1).ten, 'Nhà thờ Đức Bà (Q1)');
  assert.equal(thuTu.get(2).ten, 'Chợ Bến Thành (Q1)');
  assert.equal(thuTu.get(3).ten, 'Cổng trường THPT Thực Hành Sài Gòn');
  assert.equal(
    trangThai.cacLenh.filter(({ sql }) => /INSERT INTO diem_dung/.test(sql)).length,
    0
  );
});

test('seed xoa diem mo coi va giu diem du co tham chieu ngoai dai fixture', async () => {
  const state = taoDbDiemDungGiaLap([
    {
      id: 1, tuyen_id: 1, thu_tu: 1, ten: 'Nhà thờ Đức Bà (Q1)',
      vi_do: 10.7798, kinh_do: 106.6990, gio_du_kien: '06:30', co_dang_ky: false, co_diem_danh: false,
    },
    {
      id: 2, tuyen_id: 1, thu_tu: 2, ten: 'Chợ Bến Thành (Q1)',
      vi_do: 10.7725, kinh_do: 106.6980, gio_du_kien: '06:45', co_dang_ky: false, co_diem_danh: false,
    },
    {
      id: 3, tuyen_id: 1, thu_tu: 3, ten: 'Cổng trường THPT Thực Hành Sài Gòn',
      vi_do: 10.7599, kinh_do: 106.6822, gio_du_kien: '07:05', co_dang_ky: false, co_diem_danh: false,
    },
    {
      id: 4, tuyen_id: 1, thu_tu: 4, ten: 'Diem mo coi',
      vi_do: 10.5, kinh_do: 106.5, gio_du_kien: '08:00', co_dang_ky: false, co_diem_danh: false,
    },
    {
      id: 5, tuyen_id: 1, thu_tu: 5, ten: 'Diem du co tham chieu',
      vi_do: 10.6, kinh_do: 106.6, gio_du_kien: '08:30', co_dang_ky: true, co_diem_danh: false,
    },
  ]);

  await seed.napDuLieuMau(MAT_KHAU_DEMO);

  assert.ok(!state.stops.some((diem) => diem.id === 4), 'xoa diem mo coi');
  const diemDu = state.stops.find((diem) => diem.id === 5);
  assert.ok(diemDu, 'giu diem du co tham chieu');
  assert.ok(diemDu.thu_tu > 3, 'dua diem du ra ngoai dai fixture');

  const thuTuFixture = state.stops
    .filter((diem) => diem.thu_tu >= 1 && diem.thu_tu <= 3)
    .map((diem) => diem.thu_tu)
    .sort((a, b) => a - b);
  assert.deepEqual(thuTuFixture, [1, 2, 3]);
});

test('napDuLieuMau khong nuot loi co so du lieu', async () => {
  trangThai.query = async () => {
    throw new Error('loi co so du lieu');
  };

  await assert.rejects(() => seed.napDuLieuMau(MAT_KHAU_DEMO), /loi co so du lieu/);
});

test('main dat process.exitCode = 1 va dong pool khi seed loi', async () => {
  const exitCodeCu = process.exitCode;
  const consoleErrorCu = console.error;
  const nodeEnvCu = process.env.NODE_ENV;
  const optInCu = process.env.ENABLE_DEMO_SEED;
  const matKhauCu = process.env.DEMO_SEED_PASSWORD;
  process.exitCode = undefined;
  console.error = () => {};
  process.env.NODE_ENV = 'development';
  process.env.ENABLE_DEMO_SEED = 'true';
  process.env.DEMO_SEED_PASSWORD = MAT_KHAU_DEMO;
  trangThai.query = async () => {
    throw new Error('loi DB');
  };

  try {
    await seed.main();
    assert.equal(process.exitCode, 1);
    assert.equal(trangThai.daDongPool, true);
  } finally {
    console.error = consoleErrorCu;
    process.exitCode = exitCodeCu;
    ganEnv('NODE_ENV', nodeEnvCu);
    ganEnv('ENABLE_DEMO_SEED', optInCu);
    ganEnv('DEMO_SEED_PASSWORD', matKhauCu);
  }
});

test('main dong pool va khong dat exit code loi khi thanh cong', async () => {
  const exitCodeCu = process.exitCode;
  const consoleLogCu = console.log;
  const nodeEnvCu = process.env.NODE_ENV;
  const optInCu = process.env.ENABLE_DEMO_SEED;
  const matKhauCu = process.env.DEMO_SEED_PASSWORD;
  process.exitCode = undefined;
  console.log = () => {};
  process.env.NODE_ENV = 'development';
  process.env.ENABLE_DEMO_SEED = 'true';
  process.env.DEMO_SEED_PASSWORD = MAT_KHAU_DEMO;

  try {
    await seed.main();
    assert.equal(process.exitCode, undefined);
    assert.equal(trangThai.daDongPool, true);
  } finally {
    console.log = consoleLogCu;
    process.exitCode = exitCodeCu;
    ganEnv('NODE_ENV', nodeEnvCu);
    ganEnv('ENABLE_DEMO_SEED', optInCu);
    ganEnv('DEMO_SEED_PASSWORD', matKhauCu);
  }
});

test('napDuLieuMau tu choi mat khau thieu, ngan hoac qua dai truoc giao dich', async () => {
  for (const matKhau of [undefined, '', '1234567', 'x'.repeat(73), 12345678]) {
    await assert.rejects(
      () => seed.napDuLieuMau(matKhau),
      /8 den 72 byte/,
    );
  }
  assert.equal(trangThai.soLanGiaoDich, 0);
  assert.equal(trangThai.cacLenh.length, 0);
});

test('main tu choi production du da bat opt-in va co mat khau', async () => {
  const exitCodeCu = process.exitCode;
  const consoleErrorCu = console.error;
  const nodeEnvCu = process.env.NODE_ENV;
  const optInCu = process.env.ENABLE_DEMO_SEED;
  const matKhauCu = process.env.DEMO_SEED_PASSWORD;
  process.exitCode = undefined;
  console.error = () => {};
  process.env.NODE_ENV = 'production';
  process.env.ENABLE_DEMO_SEED = 'true';
  process.env.DEMO_SEED_PASSWORD = MAT_KHAU_DEMO;

  try {
    await seed.main();
    assert.equal(process.exitCode, 1);
    assert.equal(trangThai.soLanGiaoDich, 0);
    assert.equal(trangThai.cacLenh.length, 0);
  } finally {
    console.error = consoleErrorCu;
    process.exitCode = exitCodeCu;
    ganEnv('NODE_ENV', nodeEnvCu);
    ganEnv('ENABLE_DEMO_SEED', optInCu);
    ganEnv('DEMO_SEED_PASSWORD', matKhauCu);
  }
});

test('main tu choi thieu opt-in hoac mat khau truoc giao dich', async () => {
  const exitCodeCu = process.exitCode;
  const consoleErrorCu = console.error;
  const nodeEnvCu = process.env.NODE_ENV;
  const optInCu = process.env.ENABLE_DEMO_SEED;
  const matKhauCu = process.env.DEMO_SEED_PASSWORD;
  console.error = () => {};

  try {
    process.env.NODE_ENV = 'development';
    delete process.env.ENABLE_DEMO_SEED;
    process.env.DEMO_SEED_PASSWORD = MAT_KHAU_DEMO;
    process.exitCode = undefined;
    await seed.main();
    assert.equal(process.exitCode, 1);
    assert.equal(trangThai.soLanGiaoDich, 0);

    process.env.ENABLE_DEMO_SEED = 'true';
    delete process.env.DEMO_SEED_PASSWORD;
    process.exitCode = undefined;
    await seed.main();
    assert.equal(process.exitCode, 1);
    assert.equal(trangThai.soLanGiaoDich, 0);
  } finally {
    console.error = consoleErrorCu;
    process.exitCode = exitCodeCu;
    ganEnv('NODE_ENV', nodeEnvCu);
    ganEnv('ENABLE_DEMO_SEED', optInCu);
    ganEnv('DEMO_SEED_PASSWORD', matKhauCu);
  }
});

function cauHinhTaiKhoanHienCo(banGhiTheoEmail) {
  trangThai.query = async (sql, params = []) => {
    if (/SELECT id, vai_tro, dang_hoat_dong FROM nguoi_dung WHERE lower\(btrim\(email\)\) = \$1/.test(sql)) {
      const banGhi = banGhiTheoEmail[params[0]];
      return { rows: banGhi ? [banGhi] : [] };
    }
    return { rows: [{ id: 1 }] };
  };
}

test('seed tu choi tai khoan demo co vai tro khong khop', async () => {
  cauHinhTaiKhoanHienCo({
    'admin@xetruong.vn': { id: 7, vai_tro: 'PHU_HUYNH', dang_hoat_dong: true },
  });

  await assert.rejects(
    () => seed.napDuLieuMau(MAT_KHAU_DEMO),
    /khong khop QUAN_LY/,
  );
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /UPDATE nguoi_dung/.test(sql)));
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /INSERT INTO nguoi_dung/.test(sql)));
});

test('seed tu choi tai khoan demo da bi vo hieu hoa', async () => {
  cauHinhTaiKhoanHienCo({
    'admin@xetruong.vn': { id: 7, vai_tro: 'QUAN_LY', dang_hoat_dong: false },
  });

  await assert.rejects(
    () => seed.napDuLieuMau(MAT_KHAU_DEMO),
    /vo hieu hoa/,
  );
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /UPDATE nguoi_dung/.test(sql)));
});

test('seed chi cap nhat ho so tai khoan demo dang hoat dong, khong dong vao xac thuc', async () => {
  cauHinhTaiKhoanHienCo({
    'admin@xetruong.vn': { id: 101, vai_tro: 'QUAN_LY', dang_hoat_dong: true },
    'taixe@xetruong.vn': { id: 102, vai_tro: 'TAI_XE', dang_hoat_dong: true },
    'baomau@xetruong.vn': { id: 103, vai_tro: 'BAO_MAU', dang_hoat_dong: true },
  });

  await seed.napDuLieuMau(MAT_KHAU_DEMO);

  const capNhatNguoiDung = trangThai.cacLenh.filter(({ sql }) =>
    /UPDATE nguoi_dung/.test(sql)
  );
  assert.equal(capNhatNguoiDung.length, 3);
  for (const { sql, params } of capNhatNguoiDung) {
    assert.match(sql, /SET ho_ten = \$1, sdt = \$2/);
    assert.doesNotMatch(sql, /mat_khau_hash|vai_tro|dang_hoat_dong/);
    assert.equal(params.length, 3);
  }
  assert.ok(!trangThai.cacLenh.some(({ sql }) => /INSERT INTO nguoi_dung/.test(sql)));
  assert.ok(
    !trangThai.cacLenh.some(({ sql }) =>
      /nguoi_dung[\s\S]*(mat_khau_hash =|vai_tro =|dang_hoat_dong =)/.test(sql)
        && !/INSERT INTO nguoi_dung/.test(sql)
    )
  );
});
