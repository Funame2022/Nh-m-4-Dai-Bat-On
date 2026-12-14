const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const {
  ganMaLoiChoPhanHoi,
  guiLoiTuException,
} = require('../src/apiErrors');

let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(ganMaLoiChoPhanHoi);
  app.get('/legacy-error', (req, res) =>
    res.status(409).json({ loi: 'Dữ liệu bị trùng' }),
  );
  app.get('/database-error', (req, res) =>
    guiLoiTuException(res, {
      code: '42P01',
      message: 'relation private_table does not exist',
    }),
  );
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

test('phản hồi lỗi cũ được bổ sung maLoi mà vẫn giữ loi', async () => {
  const response = await fetch(`${baseUrl}/legacy-error`);
  const body = await response.json();

  assert.equal(response.status, 409);
  assert.equal(body.maLoi, 'XUNG_DOT_DU_LIEU');
  assert.equal(body.loi, 'Dữ liệu bị trùng');
});

test('exception cơ sở dữ liệu không lộ chi tiết nội bộ ra response', async () => {
  const response = await fetch(`${baseUrl}/database-error`);
  const body = await response.json();

  assert.equal(response.status, 500);
  assert.equal(body.maLoi, 'LOI_HE_THONG');
  assert.equal(body.loi, 'Không thể xử lý yêu cầu. Vui lòng thử lại.');
  assert.doesNotMatch(JSON.stringify(body), /private_table|42P01/);
});
