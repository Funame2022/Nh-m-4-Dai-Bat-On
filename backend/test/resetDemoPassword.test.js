const { test } = require('node:test');
const assert = require('node:assert/strict');

const {
  DEMO_STAFF_ACCOUNTS,
  isAllowedAccount,
  validateNewPassword,
} = require('../scripts/reset-demo-staff-password');

test('allowlist reset chỉ gồm tài xế và bảo mẫu demo', () => {
  assert.equal(DEMO_STAFF_ACCOUNTS.length, 2);
  assert.equal(isAllowedAccount('taixe@xetruong.vn', 'TAI_XE'), true);
  assert.equal(isAllowedAccount('baomau@xetruong.vn', 'BAO_MAU'), true);
  assert.equal(isAllowedAccount('admin@xetruong.vn', 'QUAN_LY'), false);
  assert.equal(isAllowedAccount('taixe@xetruong.vn', 'BAO_MAU'), false);
});

test('mật khẩu reset phải từ 8 đến 72 byte', () => {
  assert.doesNotThrow(() => validateNewPassword('12345678'));
  assert.throws(() => validateNewPassword('1234567'));
  assert.throws(() => validateNewPassword('x'.repeat(73)));
});
