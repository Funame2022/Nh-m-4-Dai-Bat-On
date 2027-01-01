const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  danhGiaTaiXeChoXe,
  kiemTraTaiXeChoXe,
} = require('../src/staffEligibility');

const XE = { hang_gplx_yeu_cau: 'D2' };

function hoSoTaiXe(overrides = {}) {
  return {
    dang_hoat_dong: true,
    hang_gplx: 'D2',
    ...overrides,
  };
}

test('cho phép hồ sơ mẫu không có giấy tờ đã xác minh hoặc còn hạn', () => {
  assert.deepEqual(
    danhGiaTaiXeChoXe({
      taiXe: hoSoTaiXe({
        so_gplx: null,
        trang_thai_gplx: 'CHO_XAC_MINH',
        han_gplx: null,
        han_cccd: null,
        trang_thai_ho_so: 'DRAFT',
        giay_to_bat_buoc_thieu: ['GPLX_TREN', 'KHAM_SUCKHOE'],
      }),
      xe: XE,
    }),
    { duDieuKien: true, lyDo: [] },
  );
});

test('vẫn chặn tài khoản không hoạt động', () => {
  const result = danhGiaTaiXeChoXe({
    taiXe: hoSoTaiXe({ dang_hoat_dong: false }),
    xe: XE,
  });
  assert.equal(result.duDieuKien, false);
  assert.match(result.lyDo.join(' '), /không hoạt động/);
});

test('vẫn cần hạng mẫu khớp với hạng xe', () => {
  for (const [taiXe, xe] of [
    [hoSoTaiXe({ hang_gplx: null }), XE],
    [hoSoTaiXe({ hang_gplx: 'B' }), XE],
    [hoSoTaiXe(), { hang_gplx_yeu_cau: null }],
  ]) {
    assert.equal(danhGiaTaiXeChoXe({ taiXe, xe }).duDieuKien, false);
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

test('điều kiện phân công chỉ đọc trạng thái tài khoản và hạng mẫu', async () => {
  const result = await kiemTraTaiXeChoXe({
    query: async (sql) => {
      assert.doesNotMatch(sql, /ho_so_tai_lieu|buscare_demo|trang_thai_gplx|han_gplx/);
      return {
        rows: [{
          tai_xe_dang_hoat_dong: true,
          hang_gplx: 'D2',
          xe_id: 7,
          hang_gplx_yeu_cau: 'D2',
        }],
      };
    },
  }, 3, 7);
  assert.deepEqual(result, { duDieuKien: true, lyDo: [] });
});
