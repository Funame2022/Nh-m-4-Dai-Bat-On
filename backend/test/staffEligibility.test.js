const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  danhGiaTaiXeChoXe,
  kiemTraTaiXeChoXe,
} = require('../src/staffEligibility');

const NGAY = new Date('2027-01-15T00:00:00.000Z');

function hoSoTaiXe(overrides = {}) {
  return {
    dang_hoat_dong: true,
    so_gplx: 'GPLX-123',
    trang_thai_gplx: 'DAT',
    han_gplx: '2027-12-31',
    hang_gplx: 'D2',
    ...overrides,
  };
}

test('cho phép tài xế đã xác minh với GPLX còn hạn đúng hạng xe', () => {
  assert.deepEqual(
    danhGiaTaiXeChoXe({
      taiXe: hoSoTaiXe(),
      xe: { hang_gplx_yeu_cau: 'D2' },
      now: NGAY,
    }),
    { duDieuKien: true, lyDo: [] },
  );
});

test('chặn GPLX thiếu, hết hạn, sai hạng hoặc chưa xác minh', () => {
  const caKiemTra = [
    [hoSoTaiXe({ trang_thai_gplx: 'CHO_XAC_MINH' }), 'D2'],
    [hoSoTaiXe({ so_gplx: '' }), 'D2'],
    [hoSoTaiXe({ han_gplx: '2027-01-14' }), 'D2'],
    [hoSoTaiXe({ hang_gplx: null }), 'D2'],
    [hoSoTaiXe(), null],
    [hoSoTaiXe(), 'D'],
  ];

  for (const [taiXe, hangYeuCau] of caKiemTra) {
    assert.equal(
      danhGiaTaiXeChoXe({
        taiXe,
        xe: { hang_gplx_yeu_cau: hangYeuCau },
        now: NGAY,
      }).duDieuKien,
      false,
    );
  }
});

test('chỉ cho phép chuẩn bị phân công trong thời hạn rà soát hồ sơ cũ', async () => {
  const db = {
    query: async () => ({
      rows: [{
        tai_xe_dang_hoat_dong: true,
        so_gplx: 'GPLX-123',
        trang_thai_gplx: 'CHO_XAC_MINH',
        han_gplx: null,
        hang_gplx: null,
        han_ho_so: '2027-01-30',
        xe_id: 7,
        hang_gplx_yeu_cau: 'D2',
      }],
    }),
  };

  const trongGiaiDoan = await kiemTraTaiXeChoXe(db, 3, 7, {
    choPhepGiaiDoanRasoat: true,
    now: NGAY,
  });
  const hetGiaiDoan = await kiemTraTaiXeChoXe(db, 3, 7, {
    choPhepGiaiDoanRasoat: true,
    now: new Date('2027-02-01T00:00:00.000Z'),
  });

  assert.equal(trongGiaiDoan.duDieuKien, true);
  assert.equal(trongGiaiDoan.dangTrongGiaiDoanRasoat, true);
  assert.equal(hetGiaiDoan.duDieuKien, false);
  assert.equal(hetGiaiDoan.dangTrongGiaiDoanRasoat, false);
});

test('không tìm thấy hồ sơ thì không cho phân công hoặc bắt đầu', async () => {
  const ketQua = await kiemTraTaiXeChoXe({ query: async () => ({ rows: [] }) }, 5, 6);
  assert.equal(ketQua.duDieuKien, false);
  assert.match(ketQua.lyDo[0], /Không tìm thấy/);
});
