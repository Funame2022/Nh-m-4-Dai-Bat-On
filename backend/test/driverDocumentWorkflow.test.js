const test = require('node:test');
const assert = require('node:assert/strict');
const {
  REQUIRED_DRIVER_DOCUMENTS,
  danhSachGiayToThieu,
  tinhHanSuDung,
} = require('../src/driverDocumentWorkflow');

test('hồ sơ đủ giấy tờ thường không bắt biên bản nồng độ cồn trước khi phân tuyến', () => {
  const documents = REQUIRED_DRIVER_DOCUMENTS.map((type) => ({
    loai_tai_lieu: type,
    trang_thai: 'DAT',
    trang_thai_chat_luong: 'DAT',
    han_su_dung: [
      'GPLX_TREN',
      'GPLX_DUOI',
      'KHAM_SUCKHOE',
      'XET_NGHIEM_MA_TUY',
    ].includes(type)
      ? '2099-12-31'
      : null,
  }));
  assert.deepEqual(danhSachGiayToThieu(documents, '2026-01-01'), []);
  assert.equal(
    REQUIRED_DRIVER_DOCUMENTS.includes('BIEN_BAN_NONG_DO_CON'),
    false,
  );
});

test('biên bản nồng độ cồn bắt buộc có ngày lập và chỉ hiệu lực trong ca chuyến', () => {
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
