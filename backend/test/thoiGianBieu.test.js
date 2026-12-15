const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  tinhThoiGianBieu,
  giayTrongNgay,
  ngayVietNam,
  dinhDangGioVietNam,
} = require('../src/thoiGianBieu');

const DIEM_DUNG = [
  {
    id: 1,
    thu_tu: 1,
    ten: 'Cổng chính',
    dia_chi: '1 Đường A',
    vi_do: 10.77,
    kinh_do: 106.7,
    gio_du_kien: '07:05:00',
    la_diem_cua_con: false,
  },
  {
    id: 2,
    thu_tu: 2,
    ten: 'Ngã tư B',
    dia_chi: '2 Đường B',
    vi_do: 10.78,
    kinh_do: 106.71,
    gio_du_kien: '07:12:00',
    la_diem_cua_con: true,
  },
  {
    id: 3,
    thu_tu: 3,
    ten: 'Trường học',
    dia_chi: '3 Đường C',
    vi_do: 10.79,
    kinh_do: 106.72,
    gio_du_kien: '07:14:00',
    la_diem_cua_con: false,
  },
];

const VI_TRI_BAT_DAU = {
  vi_do: 10.76,
  kinh_do: 106.69,
  thoi_diem: '2026-12-15T00:00:00.000Z',
};
const VI_TRI_HIEN_TAI = {
  vi_do: 10.765,
  kinh_do: 106.695,
  thoi_diem: '2026-12-15T00:00:00.000Z',
};
const NOW = new Date('2026-12-15T00:00:00.000Z'); // 07:00 giờ Việt Nam

test('chưa có GPS thì giữ giờ dự kiến và không bịa ETA', () => {
  const ketQua = tinhThoiGianBieu({
    diemDung: DIEM_DUNG,
    viTriBatDau: null,
    viTriHienTai: null,
    trangThai: 'CHUA_CHAY',
    hienTai: NOW,
  });

  assert.equal(ketQua.nguon_uoc_tinh, 'CHUA_CO_DU_LIEU');
  assert.equal(ketQua.vi_tri_bat_dau, null);
  assert.equal(ketQua.vi_tri_hien_tai, null);
  assert.ok(ketQua.diem_dung.every((d) => d.phut_con_lai === null));
  assert.ok(ketQua.diem_dung.every((d) => d.gio_den_du_kien === null));
  assert.equal(ketQua.diem_dung[1].gio_du_kien, '07:12:00');
  assert.equal(ketQua.diem_dung[1].la_diem_cua_con, true);
});

test('đang chạy với chang Goong tính đủ ETA, khoảng cách và độ trễ từng trạm', () => {
  const ketQua = tinhThoiGianBieu({
    diemDung: DIEM_DUNG,
    viTriBatDau: VI_TRI_BAT_DAU,
    viTriHienTai: VI_TRI_HIEN_TAI,
    trangThai: 'DANG_CHAY',
    hienTai: NOW,
    legs: [
      { distanceMeters: 1000, durationSeconds: 300 },
      { distanceMeters: 1000, durationSeconds: 300 },
      { distanceMeters: 1000, durationSeconds: 300 },
    ],
    dungTramGiay: 60,
  });

  assert.equal(ketQua.nguon_uoc_tinh, 'GOONG');
  assert.equal(ketQua.vi_tri_bat_dau.vi_do, 10.76);
  assert.equal(ketQua.thoi_diem_tinh, NOW.toISOString());
  assert.deepEqual(
    ketQua.diem_dung.map((d) => ({
      gio: d.gio_den_du_kien,
      phut: d.phut_con_lai,
      tre: d.tre_phut,
      met: d.khoang_cach_m,
      trangThai: d.trang_thai,
    })),
    [
      { gio: '07:05', phut: 5, tre: 0, met: 1000, trangThai: 'DU_KIEN' },
      { gio: '07:11', phut: 11, tre: -1, met: 2000, trangThai: 'DU_KIEN' },
      { gio: '07:17', phut: 17, tre: 3, met: 3000, trangThai: 'DU_KIEN' },
    ],
  );
});

test('trạm đầu cách xe dưới 80m được đánh dấu sắp đến', () => {
  const ketQua = tinhThoiGianBieu({
    diemDung: DIEM_DUNG.slice(0, 1),
    viTriBatDau: VI_TRI_BAT_DAU,
    viTriHienTai: VI_TRI_HIEN_TAI,
    trangThai: 'DANG_CHAY',
    hienTai: NOW,
    legs: [{ distanceMeters: 50, durationSeconds: 30 }],
  });

  assert.equal(ketQua.diem_dung[0].trang_thai, 'SAP_DEN');
  assert.equal(ketQua.diem_dung[0].phut_con_lai, 1);
});

test('Goong thiếu dữ liệu thì tự ước lượng theo đường bộ và vẫn trả ETA', () => {
  const ketQua = tinhThoiGianBieu({
    diemDung: DIEM_DUNG,
    viTriBatDau: VI_TRI_BAT_DAU,
    viTriHienTai: VI_TRI_HIEN_TAI,
    trangThai: 'DANG_CHAY',
    hienTai: NOW,
    legs: null,
  });

  assert.equal(ketQua.nguon_uoc_tinh, 'KHOANG_CACH');
  assert.ok(ketQua.diem_dung.every((d) => d.phut_con_lai !== null));
  assert.ok(ketQua.diem_dung[2].khoang_cach_m > ketQua.diem_dung[0].khoang_cach_m);
  assert.ok(ketQua.diem_dung.every((d) => d.gio_den_du_kien !== null));
});

test('chuyến hoàn thành hoặc thiếu tọa độ điểm dừng không tạo ETA giả', () => {
  const daXong = tinhThoiGianBieu({
    diemDung: DIEM_DUNG,
    viTriHienTai: VI_TRI_HIEN_TAI,
    trangThai: 'HOAN_THANH',
    hienTai: NOW,
    legs: [
      { distanceMeters: 1000, durationSeconds: 300 },
      { distanceMeters: 1000, durationSeconds: 300 },
      { distanceMeters: 1000, durationSeconds: 300 },
    ],
  });
  assert.equal(daXong.nguon_uoc_tinh, 'CHUA_CO_DU_LIEU');
  assert.ok(daXong.diem_dung.every((d) => d.trang_thai === 'DA_HOAN_THANH'));
  assert.ok(daXong.diem_dung.every((d) => d.phut_con_lai === null));

  const thieuToaDo = tinhThoiGianBieu({
    diemDung: [{ ...DIEM_DUNG[0], vi_do: null, kinh_do: null }],
    viTriHienTai: VI_TRI_HIEN_TAI,
    trangThai: 'DANG_CHAY',
    hienTai: NOW,
    legs: [{ distanceMeters: 500, durationSeconds: 120 }],
  });
  assert.equal(thieuToaDo.nguon_uoc_tinh, 'CHUA_CO_DU_LIEU');
  assert.equal(thieuToaDo.diem_dung[0].gio_den_du_kien, null);
});

test('mốc giờ Việt Nam đúng khi UTC còn ở ngày hôm trước', () => {
  const now = new Date('2026-12-14T18:00:00.000Z'); // 01:00 ngày 15/12 giờ VN
  assert.equal(ngayVietNam(now), '2026-12-15');
  assert.equal(dinhDangGioVietNam(new Date('2026-12-14T18:05:00.000Z')), '01:05');
  assert.equal(giayTrongNgay('07:12:30'), 7 * 3600 + 12 * 60 + 30);
  assert.equal(giayTrongNgay('25:00'), null);

  const ketQua = tinhThoiGianBieu({
    diemDung: [{ ...DIEM_DUNG[0], gio_du_kien: '01:10:00' }],
    viTriHienTai: VI_TRI_HIEN_TAI,
    trangThai: 'DANG_CHAY',
    hienTai: now,
    legs: [{ distanceMeters: 500, durationSeconds: 300 }],
  });
  assert.equal(ketQua.diem_dung[0].gio_den_du_kien, '01:05');
  assert.equal(ketQua.diem_dung[0].tre_phut, -5);
});
