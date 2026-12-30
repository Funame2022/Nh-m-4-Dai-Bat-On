const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  cauHinhOcr,
  chuanHoaKetQuaChatLuong,
  chuanHoaKetQuaTruong,
  qualityStatusForIssues,
} = require('../src/driverOcrWorker');

test('private OCR worker chỉ khởi động với private HTTPS endpoint và token', () => {
  assert.throws(() => cauHinhOcr({}), /Thiếu cấu hình/);
  assert.throws(() => cauHinhOcr({
    DRIVER_OCR_PRIVATE_URL: 'http://ocr.example.test',
    DRIVER_OCR_PRIVATE_TOKEN: 'private-token',
    NODE_ENV: 'production',
  }), /HTTPS/);
  assert.throws(() => cauHinhOcr({
    DRIVER_OCR_PRIVATE_URL: 'https://user:password@ocr.internal',
    DRIVER_OCR_PRIVATE_TOKEN: 'private-token',
    NODE_ENV: 'production',
  }), /HTTPS/);
  const config = cauHinhOcr({
    DRIVER_OCR_PRIVATE_URL: 'https://ocr.internal',
    DRIVER_OCR_PRIVATE_TOKEN: 'private-token',
    NODE_ENV: 'production',
  });
  assert.equal(config.url.origin, 'https://ocr.internal');
});

test('quality failure được chuẩn hóa và không chấp nhận trạng thái thiếu', () => {
  assert.deepEqual(
    chuanHoaKetQuaChatLuong({
      status: 'FAIL',
      issues: [{ code: 'BLUR', page: 1 }, { code: 'untrusted', page: -1 }],
    }),
    {
      status: 'FAIL',
      issues: [
        { code: 'BLUR', page: 1 },
        { code: 'UNREADABLE', page: null },
      ],
    },
  );
  assert.throws(() => chuanHoaKetQuaChatLuong({ status: 'UNKNOWN' }));
});

test('OCR không lưu giá trị dưới ngưỡng hoặc trường không được phép', () => {
  const result = chuanHoaKetQuaTruong({
    fields: {
      ma_cccd: { value: '012345678901', confidence: 0.9499 },
      ho_ten: { value: 'Nguyen Van A', confidence: 0.9 },
      han_gplx: { value: '2030-01-01', confidence: 0.95 },
      so_tai_khoan: { value: '123', confidence: 1 },
    },
  });
  assert.deepEqual(result.fields.ma_cccd, {
    status: 'MANUAL_REQUIRED',
    confidence: 0.9499,
  });
  assert.equal(result.fields.ho_ten.value, 'Nguyen Van A');
  assert.equal(result.fields.han_gplx.value, '2030-01-01');
  assert.equal(result.fields.so_tai_khoan, undefined);
  assert.equal(result.requiresManual, true);
});

test('quality issue được ánh xạ sang trạng thái extraction rõ ràng', () => {
  assert.equal(qualityStatusForIssues([{ code: 'BLUR' }]), 'BLURRY');
  assert.equal(qualityStatusForIssues([{ code: 'GLARE' }]), 'GLARE');
  assert.equal(qualityStatusForIssues([{ code: 'CROPPED' }]), 'CROP_MISSING');
  assert.equal(qualityStatusForIssues([{ code: 'UNREADABLE' }]), 'OCR_FAILED');
});
