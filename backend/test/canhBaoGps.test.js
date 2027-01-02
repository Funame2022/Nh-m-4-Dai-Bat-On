const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  phatCanhBaoTre,
  taoGpsMatWorker,
  tinhDanhSachCanhBaoTre,
} = require('../src/canhBaoGps');

test('chỉ tạo cảnh báo trễ khi ETA vượt giờ điểm dừng ít nhất 10 phút', () => {
  const canhBao = tinhDanhSachCanhBaoTre({
    diemDung: [{
      id: 4,
      thu_tu: 1,
      ten: 'Cổng trường',
      vi_do: 10.772,
      kinh_do: 106.698,
      gio_du_kien: '09:00',
    }],
    hocSinh: [
      { hoc_sinh_id: 7, diem_dung_id: 4, ten_hoc_sinh: 'An' },
      { hoc_sinh_id: 8, diem_dung_id: 4, ten_hoc_sinh: 'Bình', da_hoan_tat: true },
    ],
    viTriHienTai: { vi_do: 10.772, kinh_do: 106.698 },
    hienTai: new Date('2026-12-19T02:20:00.000Z'),
  });

  assert.deepEqual(canhBao, [{
    hocSinhId: 7,
    tenHocSinh: 'An',
    diemDungId: 4,
    tenDiemDung: 'Cổng trường',
    trePhut: 20,
    gioDen: '09:20',
  }]);
});

test('GPS mới phát cảnh báo trễ tới đúng học sinh và mang ETA vào thông báo', async () => {
  const lenh = [];
  const thongBao = [];
  const db = {
    query: async (sql, params) => {
      lenh.push({ sql, params });
      if (/SELECT cd\.id, cd\.chieu/.test(sql)) {
        return { rows: [{ id: 31, chieu: 'DON_SANG', ngay: '2026-12-19' }] };
      }
      if (/FROM diem_dung/.test(sql)) {
        return {
          rows: [{
            id: 4,
            thu_tu: 1,
            ten: 'Cổng trường',
            vi_do: 10.772,
            kinh_do: 106.698,
            gio_du_kien: '09:00:00',
          }],
        };
      }
      return {
        rows: [{
          hoc_sinh_id: 7,
          ten_hoc_sinh: 'An',
          diem_dung_id: 4,
          da_hoan_tat: false,
        }],
      };
    },
  };

  const count = await phatCanhBaoTre({
    db,
    chuyenId: 31,
    viDo: 10.772,
    kinhDo: 106.698,
    now: new Date('2026-12-19T02:20:00.000Z'),
    notifyTrip: async (_db, notification) => thongBao.push(notification),
  });

  assert.equal(count, 1);
  assert.equal(lenh.length, 3);
  const queryDiemDung = lenh.find(({ sql }) => /FROM diem_dung/.test(sql));
  assert.match(queryDiemDung.sql, /CASE WHEN \$2::text IN/);
  assert.deepEqual(queryDiemDung.params, [31, 'DON_SANG']);
  assert.equal(thongBao[0].loai, 'TRIP_DELAYED');
  assert.equal(thongBao[0].hocSinhId, 7);
  assert.deepEqual(thongBao[0].chiTiet, {
    trePhut: 20,
    gioDen: '09:20',
    tenDiemDung: 'Cổng trường',
  });
});

test('cảnh báo mất GPS chỉ nhắm quản lý và khóa trùng theo mốc GPS cuối', async () => {
  const roleNotifications = [];
  const userNotifications = [];
  const worker = taoGpsMatWorker({
    dbPool: {
      query: async (sql, params) => {
        if (/SELECT DISTINCT phhs\.phu_huynh_id AS id/.test(sql)) {
          assert.deepEqual(params, [31]);
          return { rows: [{ id: 4 }] };
        }
        assert.match(sql, /trang_thai = 'DANG_CHAY'/);
        assert.match(sql, /vi_tri_xe/);
        assert.deepEqual(params, [120]);
        return {
          rows: [{
            chuyen_di_id: 31,
            ten_tuyen: 'Tuyến A',
            bien_so: '51A-12345',
            gps_cuoi_luc: '2026-12-19T02:17:00.000Z',
          }],
        };
      },
    },
    notifyRole: async (...args) => roleNotifications.push(args),
    notifyUsers: async (...args) => userNotifications.push(args),
    logger: { error() {} },
  });

  assert.equal(await worker.pollOnce(), true);
  assert.equal(roleNotifications.length, 1);
  assert.equal(roleNotifications[0][1], 'QUAN_LY');
  assert.equal(roleNotifications[0][2].loaiSuKien, 'GPS_STALE');
  assert.equal(roleNotifications[0][2].khoaChongTrung, 'gps-mat:31:2026-12-19T02:17:00.000Z');
  assert.deepEqual(userNotifications[0][1].nguoiNhanIds, [4]);
  assert.equal(userNotifications[0][1].loaiSuKien, 'GPS_STALE');
  assert.equal(userNotifications[0][1].khoaChongTrung, roleNotifications[0][2].khoaChongTrung);
  worker.stop();
});

test('cảnh báo mất GPS không gửi gì khi không có chuyến quá ngưỡng', async () => {
  let soThongBao = 0;
  const worker = taoGpsMatWorker({
    dbPool: { query: async () => ({ rows: [] }) },
    notifyRole: async () => { soThongBao += 1; },
    notifyUsers: async () => { soThongBao += 1; },
    logger: { error() {} },
  });

  assert.equal(await worker.pollOnce(), true);
  assert.equal(soThongBao, 0);
  worker.stop();
});
