const test = require('node:test');
const assert = require('node:assert/strict');
const {
  kiemTraThongTinBatBuoc,
  tinhHanSuDung,
} = require('../src/driverDocumentWorkflow');

test('hồ sơ mẫu không cần ngày hết hạn giấy tờ để hoàn tất thông tin', () => {
  assert.deepEqual(kiemTraThongTinBatBuoc({
    ho_ten: 'Tài Xế Mẫu',
    ma_cccd: '012345678901',
    que_quan: 'Hà Nội',
    dia_chi_thuong_tru: 'Hà Nội',
    so_gplx: 'GPLX-MAU',
    hang_gplx: 'D2',
    nguoi_lien_he_khan_cap: 'Người liên hệ',
    sdt_lien_he_khan_cap: '0900000000',
    ngay_sinh: '1990-01-01',
    han_gplx: null,
    han_cccd: null,
  }), []);
});

test('giữ ngày lập làm dữ liệu nguồn cho giấy tờ mẫu theo ca chuyến', () => {
  assert.equal(
    tinhHanSuDung({
      loaiTaiLieu: 'BIEN_BAN_NONG_DO_CON',
    }).loi,
    'Biên bản nồng độ cồn cần có ngày lập.',
  );
  assert.deepEqual(
    tinhHanSuDung({
      loaiTaiLieu: 'BIEN_BAN_NONG_DO_CON',
      ngayCap: '2026-06-01',
    }),
    {
      hanSuDung: '2026-06-01',
      nguon: 'PER_SHIFT',
      cauHinh: null,
      ngayGoc: '2026-06-01',
    },
  );
});
