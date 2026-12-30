const test = require('node:test');
const assert = require('node:assert/strict');
const { mocCanhBao } = require('../src/driverDocumentExpiryWorker');

test('cảnh báo hạn giấy tờ theo các mốc 60, 30, 7 ngày và hết hạn', () => {
  assert.equal(mocCanhBao(61), null);
  assert.equal(mocCanhBao(60), 60);
  assert.equal(mocCanhBao(31), 60);
  assert.equal(mocCanhBao(30), 30);
  assert.equal(mocCanhBao(8), 30);
  assert.equal(mocCanhBao(7), 7);
  assert.equal(mocCanhBao(1), 7);
  assert.equal(mocCanhBao(0), 0);
  assert.equal(mocCanhBao(-1), 0);
  assert.equal(mocCanhBao(NaN), null);
});
