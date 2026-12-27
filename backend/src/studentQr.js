const { createHash, randomBytes } = require('node:crypto');

const TOKEN_BYTES = 32;
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{43}$/;

function taoTokenQrHocSinh() {
  return randomBytes(TOKEN_BYTES).toString('base64url');
}

function bamTokenQr(token) {
  return createHash('sha256').update(token, 'utf8').digest('hex');
}

function laTokenQrHopLe(token) {
  return typeof token === 'string' && TOKEN_PATTERN.test(token);
}

module.exports = { taoTokenQrHocSinh, bamTokenQr, laTokenQrHopLe };
