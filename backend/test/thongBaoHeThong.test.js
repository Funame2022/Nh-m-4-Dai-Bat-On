const { test } = require('node:test');
const assert = require('node:assert/strict');
const { taoThongBaoHeThong } = require('../src/thongBaoHeThong');

function taoClient({ pushEnabled }) {
  const queries = [];
  const client = {
    sauCommit: [],
    query: async (sql, params) => {
      queries.push({ sql, params });
      if (/SELECT id, vai_tro/.test(sql)) {
        return { rows: [{ id: 8, vai_tro: 'PHU_HUYNH' }] };
      }
      if (/SELECT nguoi_dung_id/.test(sql)) {
        return { rows: pushEnabled ? [] : [{ nguoi_dung_id: 8 }] };
      }
      if (/INSERT INTO thong_bao_he_thong/.test(sql)) {
        return { rows: [{ id: 22, nguoi_nhan_id: 8 }] };
      }
      if (/INSERT INTO thong_bao_outbox/.test(sql)) {
        return { rows: [{ id: 31 }] };
      }
      throw new Error(`Truy vấn không dự kiến: ${sql}`);
    },
  };
  return { client, queries };
}

async function tao(pushEnabled) {
  const { client, queries } = taoClient({ pushEnabled });
  const notifications = await taoThongBaoHeThong(client, {
    nguoiNhanIds: [8],
    loaiSuKien: 'TRIP_STARTED',
    tieuDe: 'Xe bắt đầu chạy',
    noiDung: 'Chuyến sáng đã khởi hành.',
    khoaChongTrung: 'trip:7',
  });
  return { client, queries, notifications };
}

test('tắt push vẫn lưu thông báo hệ thống vào hộp thư', async () => {
  const { client, queries, notifications } = await tao(false);

  assert.equal(notifications.length, 1);
  assert.equal(
    queries.some(({ sql }) => /INSERT INTO thong_bao_he_thong/.test(sql)),
    true,
  );
  assert.equal(
    queries.some(({ sql }) => /INSERT INTO thong_bao_outbox/.test(sql)),
    false,
  );
  assert.equal(client.sauCommit.length, 1);
});

test('push bật chỉ phát một thay đổi hộp thư dù tạo cả inbox và outbox', async () => {
  const { client, queries } = await tao(true);

  assert.equal(
    queries.some(({ sql }) => /INSERT INTO thong_bao_outbox/.test(sql)),
    true,
  );
  assert.equal(client.sauCommit.length, 1);
});
