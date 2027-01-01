const test = require('node:test');
const assert = require('node:assert/strict');
const {
  mocCanhBao,
  xuLyCanhBaoHetHan,
} = require('../src/driverDocumentExpiryWorker');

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

test('giấy tờ hết hạn chỉ tạo cảnh báo, không vô hiệu hóa tài khoản tài xế', async () => {
  const statements = [];
  const notices = [];
  const client = {
    async query(sql) {
      statements.push(sql.replace(/\s+/g, ' ').trim());
      if (sql.includes('SELECT driver.id AS tai_xe_id')) {
        return {
          rows: [{
            tai_xe_id: 8,
            nguoi_dung_id: 18,
            tai_lieu_id: 3,
            loai_tai_lieu: 'GPLX_TREN',
            phien_ban_tai_lieu_id: 9,
            han_su_dung: '2026-01-01',
            so_ngay_con_lai: 0,
          }],
        };
      }
      if (sql.includes('INSERT INTO tai_xe_ho_so_canh_bao')) {
        return { rows: [{ id: 21 }] };
      }
      if (sql.includes('SELECT id FROM nguoi_dung')) {
        return { rows: [{ id: 1 }] };
      }
      return { rows: [] };
    },
    release() {},
  };
  const pool = { connect: async () => client };

  const created = await xuLyCanhBaoHetHan({
    pool,
    notify: async (_client, notice) => notices.push(notice),
  });

  assert.equal(created, 1);
  assert.equal(notices.length, 1);
  assert.equal(notices[0].duLieu.soNgayConLai, 0);
  assert.equal(
    statements.some((sql) => /UPDATE (tai_xe|nguoi_dung)/.test(sql)),
    false,
  );
});
