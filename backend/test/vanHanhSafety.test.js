const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');

process.env.JWT_SECRET = 'khoa-thu-nghiem';

const NGAY = '2026-12-13';
const THOI_DIEM = '2026-12-13T01:00:00.000Z';

const state = {
  chuyen: new Map(),
  dangKy: [],
  diemDung: new Map(),
  diemDanh: [],
  baoNghi: [],
  hocSinh: new Map(),
  thongBao: [],
  xacNhanQuetXe: [],
  kiemTraXe: new Map(),
  queries: [],
  taiXeHoatDong: true,
  trangThaiGplx: 'DAT',
  demoEnabled: false,
  coBaoMau: true,
  baoMauHoatDong: true,
  nhanSuCoNghiPhep: false,
  staffingDecision: null,
};

function datLaiDuLieu() {
  state.chuyen.clear();
  state.dangKy = [];
  state.diemDung.clear();
  state.diemDanh = [];
  state.baoNghi = [];
  state.hocSinh.clear();
  state.thongBao = [];
  state.xacNhanQuetXe = [];
  state.kiemTraXe.clear();
  state.queries = [];
  state.taiXeHoatDong = true;
  state.trangThaiGplx = 'DAT';
  state.demoEnabled = false;
  state.coBaoMau = true;
  state.baoMauHoatDong = true;
  state.nhanSuCoNghiPhep = false;
  state.staffingDecision = null;

  state.chuyen.set(7, {
    id: 7,
    tuyen_id: 2,
    chieu: 'DON_SANG',
    ngay: NGAY,
    trang_thai: 'CHUA_CHAY',
    bat_dau_luc: null,
    ket_thuc_luc: null,
    chot_luc: THOI_DIEM,
    chot_boi: 1,
    cau_hinh_chot: {
      phien_ban: 1,
      tuyen: { tai_xe_id: 1, xe_id: 3, bao_mau_id: 2 },
    },
  });

  state.hocSinh.set(1, 'Học Sinh Một');
  state.hocSinh.set(2, 'Học Sinh Hai');
  state.dangKy = [
    { hoc_sinh_id: 1, tuyen_id: 2, chieu: 'DON_SANG', diem_dung_id: 10 },
    { hoc_sinh_id: 2, tuyen_id: 2, chieu: 'DON_SANG', diem_dung_id: 11 },
  ];
  state.diemDung.set(10, { id: 10, tuyen_id: 2 });
  state.diemDung.set(11, { id: 11, tuyen_id: 2 });
  state.diemDung.set(99, { id: 99, tuyen_id: 3 });
}

function timDiemDanh(chuyenId, hocSinhId, suKien) {
  return state.diemDanh.find(
    (dd) =>
      dd.chuyen_di_id === Number(chuyenId) &&
      dd.hoc_sinh_id === Number(hocSinhId) &&
      dd.su_kien === suKien,
  );
}

function danhDauChecklistDat(chuyenId = 7) {
  state.kiemTraXe.set(Number(chuyenId), {
    cac_muc: {
      lop_xe: true,
      den_xe: true,
      phanh: true,
      day_an_toan: true,
      cua_xe: true,
      thiet_bi_khan_cap: true,
    },
    ngoai_le_boi: null,
    ly_do_ngoai_le: null,
  });
}

function taoClient() {
  return {
    async query(sql, params = []) {
      const lenh = sql.replace(/\s+/g, ' ').trim();
      state.queries.push({ sql: lenh, params });

      if (lenh.includes('SELECT DISTINCT phhs.phu_huynh_id')) {
        // Chỉ mô phỏng phụ huynh nhận thông báo điểm danh; chuyến bắt đầu/kết
        // thúc trả rỗng để test tập trung vào thông báo điểm danh.
        const hocSinhId = params[1];
        if (hocSinhId == null) return { rows: [] };
        return {
          rows: [{
            phu_huynh_id: 50,
            hoc_sinh_id: Number(hocSinhId),
            ho_ten: state.hocSinh.get(Number(hocSinhId)) || 'Học sinh',
            ten_tuyen: 'Tuyến 02',
          }],
        };
      }

      if (lenh.startsWith('INSERT INTO thong_bao')) {
        state.thongBao.push({ sql: lenh, params });
        return { rows: [{}] };
      }
      if (lenh.includes('FROM buscare_demo_config')) {
        return { rows: [{ che_do_demo: state.demoEnabled }] };
      }

      if (lenh.startsWith('SELECT * FROM chuyen_di WHERE id = $1 FOR UPDATE')) {
        const chuyen = state.chuyen.get(Number(params[0]));
        return { rows: chuyen ? [{ ...chuyen }] : [] };
      }
      if (lenh.includes('AS tai_xe_dang_hoat_dong')) {
        return {
          rows: [{
            tai_xe_dang_hoat_dong: state.taiXeHoatDong,
            ho_ten: 'Tài Xế Demo',
            so_gplx: 'GPLX-TEST',
            trang_thai_gplx: state.trangThaiGplx,
            han_gplx: '2027-12-31',
            hang_gplx: 'D2',
            han_ho_so: '2026-12-12',
            trang_thai_ho_so: 'ACTIVE',
            ma_cccd: '012345678901',
            han_cccd: '2027-12-31',
            ngay_sinh: '1990-01-01',
            que_quan: 'Hà Nội',
            dia_chi_thuong_tru: 'Hà Nội',
            nguoi_lien_he_khan_cap: 'Người liên hệ',
            sdt_lien_he_khan_cap: '0900000000',
            giay_to_bat_buoc_thieu: [],
            xe_id: 3,
            hang_gplx_yeu_cau: 'D2',
          }],
        };
      }
      if (lenh.includes('FROM chuyen_di_quyet_dinh_nhan_su')) {
        if (lenh.includes("trang_thai = 'PENDING'")) {
          return {
            rows: state.staffingDecision?.trang_thai === 'PENDING'
              ? [{ id: 1 }]
              : [],
          };
        }
        return {
          rows: ['REPLACED', 'DRIVER_ONLY'].includes(
            state.staffingDecision?.trang_thai,
          )
            ? [{ ...state.staffingDecision }]
            : [],
        };
      }
      if (lenh.startsWith('SELECT tai_xe_id, bao_mau_id FROM tuyen')) {
        return {
          rows: [{
            tai_xe_id: 1,
            bao_mau_id: state.coBaoMau ? 2 : null,
          }],
        };
      }

      if (lenh.startsWith('SELECT id FROM nguoi_dung') && lenh.includes('ANY($1::int[])')) {
        const ids = params[0] || [];
        return {
          rows: ids
            .filter((id) =>
              (Number(id) !== 10 || state.taiXeHoatDong) &&
              (Number(id) !== 20 || state.baoMauHoatDong))
            .map((id) => ({ id: Number(id) })),
        };
      }

      if (lenh.startsWith('SELECT trang_thai FROM chuyen_di WHERE id = $1 FOR UPDATE')) {
        const chuyen = state.chuyen.get(Number(params[0]));
        return { rows: chuyen ? [{ trang_thai: chuyen.trang_thai }] : [] };
      }

      if (lenh.includes('FROM kiem_tra_xe_chuyen') && lenh.includes('FOR UPDATE')) {
        const inspection = state.kiemTraXe.get(Number(params[0]));
        return { rows: inspection ? [{ ...inspection }] : [] };
      }

      if (lenh.startsWith('UPDATE kiem_tra_xe_chuyen')) {
        const inspection = state.kiemTraXe.get(Number(params[0]));
        if (!inspection) return { rows: [] };
        inspection.ngoai_le_boi = Number(params[1]);
        inspection.ly_do_ngoai_le = params[2];
        return { rows: [{ ...inspection }] };
      }

      if (
        lenh.includes('SELECT tx.nguoi_dung_id AS tai_xe_nguoi_dung_id') &&
        lenh.includes('FROM chuyen_di cd')
      ) {
        return {
          rows: [{
            tai_xe_nguoi_dung_id: 10,
            bao_mau_nguoi_dung_id: state.coBaoMau ? 20 : null,
          }],
        };
      }

      if (lenh.includes("SELECT 'TAI_XE' AS vai_tro") && lenh.includes('FROM tai_xe')) {
        return {
          rows: [
            { vai_tro: 'TAI_XE', nguoi_dung_id: 10 },
            ...(params[1] != null
              ? [{ vai_tro: 'BAO_MAU', nguoi_dung_id: 20 }]
              : []),
          ],
        };
      }

      if (
        lenh.includes('SELECT vai_tro, nguoi_dung_id') &&
        lenh.includes('FROM xac_nhan_quet_xe')
      ) {
        return {
          rows: state.xacNhanQuetXe
            .filter((item) => item.chuyen_di_id === Number(params[0]))
            .map((item) => ({ ...item })),
        };
      }

      if (lenh.startsWith('INSERT INTO xac_nhan_quet_xe')) {
        const [chuyenDiId, vaiTro, nguoiDungId, lyDoNgoaiLe] = params;
        const existing = state.xacNhanQuetXe.find(
          (item) =>
            item.chuyen_di_id === Number(chuyenDiId) &&
            item.vai_tro === vaiTro,
        );
        const row = {
          chuyen_di_id: Number(chuyenDiId),
          vai_tro: vaiTro,
          nguoi_dung_id: Number(nguoiDungId),
          xac_nhan_luc: THOI_DIEM,
          ly_do_ngoai_le: lyDoNgoaiLe ?? null,
        };
        if (existing) Object.assign(existing, row);
        else state.xacNhanQuetXe.push(row);
        return { rows: [{ ...row }] };
      }

      if (lenh.startsWith('SELECT tuyen_id, chieu, trang_thai FROM chuyen_di WHERE id = $1 FOR UPDATE')) {
        const chuyen = state.chuyen.get(Number(params[0]));
        return {
          rows: chuyen
            ? [{ tuyen_id: chuyen.tuyen_id, chieu: chuyen.chieu, trang_thai: chuyen.trang_thai }]
            : [],
        };
      }

      if (lenh.startsWith("UPDATE chuyen_di SET trang_thai = 'DANG_CHAY'")) {
        const chuyen = state.chuyen.get(Number(params[0]));
        if (!chuyen || chuyen.trang_thai !== 'CHUA_CHAY') return { rows: [] };
        chuyen.trang_thai = 'DANG_CHAY';
        chuyen.bat_dau_luc = THOI_DIEM;
        return { rows: [{ ...chuyen }] };
      }

      if (lenh.includes('FROM don_nghi')) {
        return { rows: state.nhanSuCoNghiPhep ? [{ '?column?': 1 }] : [] };
      }

      if (lenh.startsWith("UPDATE chuyen_di SET trang_thai = 'HOAN_THANH'")) {
        const chuyen = state.chuyen.get(Number(params[0]));
        if (!chuyen || chuyen.trang_thai !== 'DANG_CHAY') return { rows: [] };
        chuyen.trang_thai = 'HOAN_THANH';
        chuyen.ket_thuc_luc = THOI_DIEM;
        return { rows: [{ ...chuyen }] };
      }

      if (lenh.includes('SELECT hs.ho_ten') && lenh.includes('bn.da_chap_nhan = TRUE')) {
        const chuyen = state.chuyen.get(Number(params[0]));
        if (!chuyen) return { rows: [] };
        const rows = state.dangKy
          .filter((dk) => dk.tuyen_id === chuyen.tuyen_id && dk.chieu === chuyen.chieu)
          .map((dk) => {
            const daLen = Boolean(timDiemDanh(chuyen.id, dk.hoc_sinh_id, 'LEN_XE'));
            const daXuong = Boolean(timDiemDanh(chuyen.id, dk.hoc_sinh_id, 'XUONG_XE'));
            const nghiDaChapNhan = state.baoNghi.some(
              (bn) =>
                bn.hoc_sinh_id === dk.hoc_sinh_id &&
                bn.ngay === chuyen.ngay &&
                bn.da_chap_nhan === true,
            );
            return {
              ho_ten: state.hocSinh.get(dk.hoc_sinh_id) || `HS ${dk.hoc_sinh_id}`,
              da_len: daLen,
              da_xuong: daXuong,
              nghi_da_chap_nhan: nghiDaChapNhan,
            };
          })
          .filter(
            (row) =>
              !(row.da_len && row.da_xuong) &&
              !(!row.da_len && row.nghi_da_chap_nhan),
          );
        return { rows };
      }

      if (lenh.includes('FROM dang_ky_tuyen') && lenh.includes('FOR UPDATE')) {
        const dk = state.dangKy.find(
          (item) =>
            item.tuyen_id === Number(params[0]) &&
            item.chieu === params[1] &&
            item.hoc_sinh_id === Number(params[2]),
        );
        return { rows: dk ? [{ '?column?': 1 }] : [] };
      }

      if (lenh.startsWith('SELECT 1 FROM diem_dung WHERE id = $1 AND tuyen_id = $2')) {
        const diemDung = state.diemDung.get(Number(params[0]));
        return {
          rows: diemDung && diemDung.tuyen_id === Number(params[1]) ? [{ '?column?': 1 }] : [],
        };
      }

      if (
        lenh.startsWith('SELECT * FROM diem_danh') &&
        lenh.includes('su_kien = $3')
      ) {
        const dd = timDiemDanh(params[0], params[1], params[2]);
        return { rows: dd ? [{ ...dd }] : [] };
      }

      if (
        lenh.startsWith('SELECT 1 FROM diem_danh') &&
        lenh.includes("su_kien = 'LEN_XE'")
      ) {
        const dd = timDiemDanh(params[0], params[1], 'LEN_XE');
        return { rows: dd ? [{ '?column?': 1 }] : [] };
      }

      if (lenh.startsWith('INSERT INTO diem_danh')) {
        const [chuyenDiId, hocSinhId, diemDungId, suKien, nguoiDungId] = params;
        if (timDiemDanh(chuyenDiId, hocSinhId, suKien)) return { rows: [] };
        const banGhi = {
          id: state.diemDanh.length + 1,
          chuyen_di_id: Number(chuyenDiId),
          hoc_sinh_id: Number(hocSinhId),
          diem_dung_id: diemDungId == null ? null : Number(diemDungId),
          su_kien: suKien,
          thoi_diem: THOI_DIEM,
          nguoi_dung_id: Number(nguoiDungId),
        };
        state.diemDanh.push(banGhi);
        return { rows: [{ ...banGhi }] };
      }

      throw new Error(`SQL khong mong doi: ${lenh}`);
    },
  };
}

const duongDanDb = require.resolve('../src/db');
require.cache[duongDanDb] = {
  id: duongDanDb,
  filename: duongDanDb,
  loaded: true,
  exports: {
    truyVan: async (sql, params) => {
      if (/SELECT vai_tro, dang_hoat_dong, auth_version\s+FROM nguoi_dung/.test(sql)) {
        return { rows: [{ vai_tro: params[1], dang_hoat_dong: true, auth_version: 0 }] };
      }
      if (/FROM phien_dang_nhap\s+WHERE id = \$1 AND nguoi_dung_id = \$2/.test(sql)) {
        return { rows: [{ id: params[0], thu_hoi_luc: null, het_han_luc: new Date(Date.now() + 60 * 60 * 1000), lan_hoat_dong_luc: new Date() }] };
      }
      if (/UPDATE phien_dang_nhap\s+SET lan_hoat_dong_luc/.test(sql)) {
        return { rows: [] };
      }
      if (sql.includes('SELECT * FROM chuyen_di WHERE id = $1')) {
        const trip = state.chuyen.get(Number(params[0]));
        return { rows: trip ? [{ ...trip }] : [] };
      }
      if (sql.includes('FROM chuyen_di_quyet_dinh_nhan_su')) {
        return {
          rows: ['REPLACED', 'DRIVER_ONLY'].includes(
            state.staffingDecision?.trang_thai,
          )
            ? [{ ...state.staffingDecision }]
            : [],
        };
      }
      if (sql.includes('SELECT tai_xe_id, bao_mau_id FROM tuyen')) {
        return {
          rows: [{
            tai_xe_id: 1,
            bao_mau_id: state.coBaoMau ? 2 : null,
          }],
        };
      }
      if (sql.includes("SELECT 'TAI_XE' AS vai_tro") && sql.includes('FROM tai_xe')) {
        return {
          rows: [
            { vai_tro: 'TAI_XE', nguoi_dung_id: 10 },
            ...(params[1] != null
              ? [{ vai_tro: 'BAO_MAU', nguoi_dung_id: 20 }]
              : []),
          ],
        };
      }
      throw new Error('Khong mong doi truyVan ngoai giao dich');
    },
    trongGiaoDich: async (callback) => callback(taoClient()),
    pool: { end: async () => {} },
  },
};

const vanHanhRouter = require('../src/routes/vanHanh');

let server;
let baseUrl;

before(async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/van-hanh', vanHanhRouter);
  await new Promise((resolve, reject) => {
    server = app.listen(0, '127.0.0.1', resolve);
    server.on('error', reject);
  });
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  server.closeAllConnections?.();
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  datLaiDuLieu();
});

async function goi(duongDan, body, { role = 'QUAN_LY', userId = 1 } = {}) {
  const tuyChon = {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${jwt.sign({
        id: userId,
        vaiTro: role,
        authVersion: 0,
        sid: '11111111-1111-4111-8111-111111111111',
      }, process.env.JWT_SECRET, { expiresIn: '1h' })}`,
      'Content-Type': 'application/json',
    },
  };
  if (body !== undefined) tuyChon.body = JSON.stringify(body);
  const response = await fetch(baseUrl + duongDan, tuyChon);
  const ketQua = await response.json().catch(() => null);
  return { status: response.status, body: ketQua };
}

async function batDauChuyen() {
  return goi('/api/van-hanh/chuyen/7/bat-dau', undefined, {
    role: 'TAI_XE',
    userId: 10,
  });
}

test('bắt đầu chuyến đã hoàn thành bị từ chối 409 và giữ nguyên trạng thái', async () => {
  state.chuyen.get(7).trang_thai = 'HOAN_THANH';

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'HOAN_THANH');
});

test('bắt đầu chuyến CHUA_CHAY chuyển sang DANG_CHAY', async () => {
  danhDauChecklistDat();
  const kq = await batDauChuyen();

  assert.equal(kq.status, 200);
  assert.equal(kq.body.trang_thai, 'DANG_CHAY');
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
});

test('bắt đầu chuyến bị chặn khi chưa có checklist xe', async () => {
  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /checklist an toàn xe/i);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('bắt đầu chuyến checklist chưa đạt phải có ngoại lệ được duyệt', async () => {
  danhDauChecklistDat();
  state.kiemTraXe.get(7).cac_muc.phanh = false;

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /quản lý duyệt ngoại lệ/i);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('quản lý duyệt checklist không đạt với lý do được audit', async () => {
  danhDauChecklistDat();
  state.kiemTraXe.get(7).cac_muc.phanh = false;

  const result = await goi(
    '/api/van-hanh/chuyen/7/ngoai-le-kiem-tra-xe',
    { lyDo: 'Đã đánh giá và cho phép chạy chuyến này.' },
  );

  assert.equal(result.status, 200);
  assert.equal(state.kiemTraXe.get(7).ngoai_le_boi, 1);
  assert.equal(
    state.kiemTraXe.get(7).ly_do_ngoai_le,
    'Đã đánh giá và cho phép chạy chuyến này.',
  );
});

test('không thể duyệt ngoại lệ checklist sau khi chuyến đã bắt đầu', async () => {
  danhDauChecklistDat();
  state.kiemTraXe.get(7).cac_muc.phanh = false;
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';

  const result = await goi(
    '/api/van-hanh/chuyen/7/ngoai-le-kiem-tra-xe',
    { lyDo: 'Đã đánh giá và cho phép chạy chuyến này.' },
  );

  assert.equal(result.status, 409);
  assert.match(result.body.loi, /trước khi chuyến bắt đầu/i);
  assert.equal(state.kiemTraXe.get(7).ngoai_le_boi, null);
});

test('bắt đầu chuyến chưa được quản lý chốt bị từ chối', async () => {
  const chuyen = state.chuyen.get(7);
  chuyen.chot_luc = null;
  chuyen.chot_boi = null;
  chuyen.cau_hinh_chot = null;

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /quản lý chốt chuyến/i);
  assert.equal(chuyen.trang_thai, 'CHUA_CHAY');
});

test('kết thúc khi chuyến chưa bắt đầu bị từ chối 409', async () => {
  const kq = await goi('/api/van-hanh/chuyen/7/ket-thuc');

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('kết thúc chuyến đã hoàn thành lần nữa bị từ chối 409', async () => {
  state.chuyen.get(7).trang_thai = 'HOAN_THANH';

  const kq = await goi('/api/van-hanh/chuyen/7/ket-thuc');

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'HOAN_THANH');
});

test('kết thúc bị chặn khi còn học sinh đã lên xe nhưng chưa xuống', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';
  state.diemDanh.push({
    id: 1,
    chuyen_di_id: 7,
    hoc_sinh_id: 1,
    diem_dung_id: 10,
    su_kien: 'LEN_XE',
    thoi_diem: THOI_DIEM,
    nguoi_dung_id: 1,
  });

  const kq = await goi('/api/van-hanh/chuyen/7/ket-thuc');

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
  assert.ok(kq.body.danhSachChuaHoanTat.some((ten) => ten.includes('Học Sinh Một')));
});

test('báo nghỉ đã chấp nhận không được bỏ qua học sinh đã lên xe chưa xuống', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';
  state.diemDanh.push({
    id: 1,
    chuyen_di_id: 7,
    hoc_sinh_id: 1,
    diem_dung_id: 10,
    su_kien: 'LEN_XE',
    thoi_diem: THOI_DIEM,
    nguoi_dung_id: 1,
  });
  state.baoNghi.push({ hoc_sinh_id: 1, ngay: NGAY, da_chap_nhan: true });

  const kq = await goi('/api/van-hanh/chuyen/7/ket-thuc');

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
});

test('báo nghỉ chưa được chấp nhận không miễn yêu cầu điểm danh', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';
  state.baoNghi.push({ hoc_sinh_id: 1, ngay: NGAY, da_chap_nhan: false });

  const kq = await goi('/api/van-hanh/chuyen/7/ket-thuc');

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
});

test('kết thúc thành công khi mọi học sinh đã lên-xuống hoặc có báo nghỉ đã chấp nhận', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';
  state.diemDanh.push(
    {
      id: 1,
      chuyen_di_id: 7,
      hoc_sinh_id: 1,
      diem_dung_id: 10,
      su_kien: 'LEN_XE',
      thoi_diem: THOI_DIEM,
      nguoi_dung_id: 1,
    },
    {
      id: 2,
      chuyen_di_id: 7,
      hoc_sinh_id: 1,
      diem_dung_id: 11,
      su_kien: 'XUONG_XE',
      thoi_diem: THOI_DIEM,
      nguoi_dung_id: 1,
    },
  );
  state.baoNghi.push({ hoc_sinh_id: 2, ngay: NGAY, da_chap_nhan: true });

  const withoutReason = await goi(
    '/api/van-hanh/chuyen/7/ket-thuc',
    undefined,
  );
  assert.equal(withoutReason.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');

  const kq = await goi('/api/van-hanh/chuyen/7/ket-thuc', {
    lyDoNgoaiLe: 'Quản lý xác nhận ngoại lệ kiểm tra xe.',
  });

  assert.equal(kq.status, 200);
  assert.equal(kq.body.trang_thai, 'HOAN_THANH');
  assert.equal(state.chuyen.get(7).trang_thai, 'HOAN_THANH');
});

test('không được xác nhận quét xe khi roster còn học sinh chưa đối soát', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';

  const result = await goi(
    '/api/van-hanh/chuyen/7/xac-nhan-quet-xe',
    {},
    { role: 'TAI_XE', userId: 10 },
  );

  assert.equal(result.status, 409);
  assert.match(result.body.loi, /đối soát điểm danh/i);
  assert.equal(state.xacNhanQuetXe.length, 0);
});

test('từ chối kết thúc nếu thiếu xác nhận quét xe của nhân sự được phân công', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';
  state.diemDanh.push(
    {
      id: 1,
      chuyen_di_id: 7,
      hoc_sinh_id: 1,
      diem_dung_id: 10,
      su_kien: 'LEN_XE',
      thoi_diem: THOI_DIEM,
      nguoi_dung_id: 10,
    },
    {
      id: 2,
      chuyen_di_id: 7,
      hoc_sinh_id: 1,
      diem_dung_id: 11,
      su_kien: 'XUONG_XE',
      thoi_diem: THOI_DIEM,
      nguoi_dung_id: 10,
    },
    {
      id: 3,
      chuyen_di_id: 7,
      hoc_sinh_id: 2,
      diem_dung_id: 11,
      su_kien: 'LEN_XE',
      thoi_diem: THOI_DIEM,
      nguoi_dung_id: 10,
    },
    {
      id: 4,
      chuyen_di_id: 7,
      hoc_sinh_id: 2,
      diem_dung_id: 11,
      su_kien: 'XUONG_XE',
      thoi_diem: THOI_DIEM,
      nguoi_dung_id: 10,
    },
  );

  const result = await goi(
    '/api/van-hanh/chuyen/7/ket-thuc',
    undefined,
    { role: 'TAI_XE', userId: 10 },
  );

  assert.equal(result.status, 409);
  assert.deepEqual(result.body.xacNhanConThieu, ['TAI_XE', 'BAO_MAU']);
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
});

test('chỉ nhân sự được phân công đúng vai trò mới xác nhận và đủ xác nhận mới kết thúc', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';
  state.diemDanh.push(
    ...[1, 2].flatMap((hocSinhId, index) => [
      {
        id: index * 2 + 1,
        chuyen_di_id: 7,
        hoc_sinh_id: hocSinhId,
        diem_dung_id: 10,
        su_kien: 'LEN_XE',
        thoi_diem: THOI_DIEM,
        nguoi_dung_id: 10,
      },
      {
        id: index * 2 + 2,
        chuyen_di_id: 7,
        hoc_sinh_id: hocSinhId,
        diem_dung_id: 11,
        su_kien: 'XUONG_XE',
        thoi_diem: THOI_DIEM,
        nguoi_dung_id: 10,
      },
    ]),
  );

  const driverConfirm = await goi(
    '/api/van-hanh/chuyen/7/xac-nhan-quet-xe',
    {},
    { role: 'TAI_XE', userId: 10 },
  );
  const caregiverConfirm = await goi(
    '/api/van-hanh/chuyen/7/xac-nhan-quet-xe',
    {},
    { role: 'BAO_MAU', userId: 20 },
  );
  const finish = await goi(
    '/api/van-hanh/chuyen/7/ket-thuc',
    undefined,
    { role: 'TAI_XE', userId: 10 },
  );

  assert.equal(driverConfirm.status, 200);
  assert.equal(caregiverConfirm.status, 200);
  assert.equal(finish.status, 200);
  assert.equal(state.xacNhanQuetXe.length, 2);
  assert.equal(state.chuyen.get(7).trang_thai, 'HOAN_THANH');
});

test('điểm danh xuống xe trước khi lên xe bị từ chối 400 và không ghi', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';

  const kq = await goi('/api/van-hanh/chuyen/7/diem-danh', {
    hocSinhId: 1,
    diemDungId: 10,
    suKien: 'XUONG_XE',
  });

  assert.equal(kq.status, 400);
  assert.equal(state.diemDanh.length, 0);
});

test('điểm danh khi chuyến chưa chạy bị từ chối 409 và không ghi', async () => {
  const kq = await goi('/api/van-hanh/chuyen/7/diem-danh', {
    hocSinhId: 1,
    diemDungId: 10,
    suKien: 'LEN_XE',
  });

  assert.equal(kq.status, 409);
  assert.equal(state.diemDanh.length, 0);
});

test('điểm danh học sinh không thuộc chuyến bị từ chối 400 và không ghi', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';

  const kq = await goi('/api/van-hanh/chuyen/7/diem-danh', {
    hocSinhId: 999,
    diemDungId: 10,
    suKien: 'LEN_XE',
  });

  assert.equal(kq.status, 400);
  assert.equal(state.diemDanh.length, 0);
});

test('điểm danh với điểm dừng không thuộc tuyến bị từ chối 400 và không ghi', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';

  const kq = await goi('/api/van-hanh/chuyen/7/diem-danh', {
    hocSinhId: 1,
    diemDungId: 99,
    suKien: 'LEN_XE',
  });

  assert.equal(kq.status, 400);
  assert.match(kq.body.loi, /không thuộc tuyến/);
  assert.equal(state.diemDanh.length, 0);
});

test('điểm danh lặp lại giữ nguyên thời điểm và không phát lại thông báo', async () => {
  state.chuyen.get(7).trang_thai = 'DANG_CHAY';

  const lanDau = await goi('/api/van-hanh/chuyen/7/diem-danh', {
    hocSinhId: 1,
    diemDungId: 10,
    suKien: 'LEN_XE',
  });
  assert.equal(lanDau.status, 201);
  assert.equal(state.diemDanh.length, 1);
  assert.equal(state.thongBao.length, 1);

  const lanLap = await goi('/api/van-hanh/chuyen/7/diem-danh', {
    hocSinhId: 1,
    diemDungId: 10,
    suKien: 'LEN_XE',
  });

  assert.equal(lanLap.status, 201);
  assert.equal(lanLap.body.thoi_diem, THOI_DIEM);
  assert.equal(state.diemDanh.length, 1);
  assert.equal(state.diemDanh[0].thoi_diem, THOI_DIEM);
  assert.equal(state.thongBao.length, 1);
  assert.ok(
    !state.queries.some(({ sql }) => /UPDATE diem_danh SET thoi_diem/.test(sql)),
    'không được cập nhật lại thời điểm điểm danh đã có',
  );
});

test('bắt đầu chuyến bị chặn khi tài xế của tuyến đã bị vô hiệu hóa', async () => {
  danhDauChecklistDat();
  state.taiXeHoatDong = false;

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /không hoạt động/i);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('bắt đầu chuyến bị chặn khi GPLX tài xế chưa được xác minh', async () => {
  danhDauChecklistDat();
  state.trangThaiGplx = 'CHO_XAC_MINH';

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /giấy phép lái xe chưa được Admin xác minh/i);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('bật demo toàn cục bỏ qua giấy tờ thật nhưng vẫn cần checklist an toàn xe', async () => {
  const envCu = {
    NODE_ENV: process.env.NODE_ENV,
    BUSCARE_DEMO_SWITCH_ALLOWED: process.env.BUSCARE_DEMO_SWITCH_ALLOWED,
    BUSCARE_DEPLOYMENT_ENV: process.env.BUSCARE_DEPLOYMENT_ENV,
    BUSCARE_DEMO_DATABASE_HOST: process.env.BUSCARE_DEMO_DATABASE_HOST,
    DATABASE_URL: process.env.DATABASE_URL,
  };
  process.env.NODE_ENV = 'development';
  process.env.BUSCARE_DEMO_SWITCH_ALLOWED = 'true';
  process.env.BUSCARE_DEPLOYMENT_ENV = 'demo';
  process.env.BUSCARE_DEMO_DATABASE_HOST = '127.0.0.1';
  process.env.DATABASE_URL = 'postgres://demo@127.0.0.1:5433/buscare_demo';
  state.demoEnabled = true;
  state.trangThaiGplx = 'CHO_XAC_MINH';

  try {
    const chuaChecklist = await batDauChuyen();
    assert.equal(chuaChecklist.status, 409);
    assert.match(chuaChecklist.body.loi, /checklist an toàn xe/);
    assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');

    danhDauChecklistDat();
    const daDuyetChecklist = await batDauChuyen();
    assert.equal(daDuyetChecklist.status, 200);
    assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
  } finally {
    for (const [key, value] of Object.entries(envCu)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});

test('bắt đầu chuyến bị chặn khi bảo mẫu của tuyến đã bị vô hiệu hóa', async () => {
  danhDauChecklistDat();
  state.baoMauHoatDong = false;

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('bắt đầu chuyến không có bảo mẫu bị chặn nếu quản lý chưa duyệt', async () => {
  danhDauChecklistDat();
  state.coBaoMau = false;
  state.chuyen.get(7).cau_hinh_chot.tuyen.bao_mau_id = null;

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /quản lý duyệt chế độ tài xế/i);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('bắt đầu chuyến không có bảo mẫu sau khi quản lý duyệt tài xế tự vận hành', async () => {
  danhDauChecklistDat();
  state.coBaoMau = false;
  state.chuyen.get(7).cau_hinh_chot.tuyen.bao_mau_id = null;
  state.staffingDecision = { trang_thai: 'DRIVER_ONLY', bao_mau_id: null };

  const kq = await batDauChuyen();

  assert.equal(kq.status, 200);
  assert.equal(state.chuyen.get(7).trang_thai, 'DANG_CHAY');
});

test('bắt đầu chuyến bị chặn khi nhân sự có nghỉ phép đã duyệt trong ngày', async () => {
  danhDauChecklistDat();
  state.nhanSuCoNghiPhep = true;

  const kq = await batDauChuyen();

  assert.equal(kq.status, 409);
  assert.match(kq.body.loi, /đơn nghỉ/);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});

test('bắt đầu chuyến bị chặn khi báo vắng bảo mẫu chưa được quản lý quyết định', async () => {
  danhDauChecklistDat();
  state.staffingDecision = { trang_thai: 'PENDING', bao_mau_id: null };

  const result = await batDauChuyen();

  assert.equal(result.status, 409);
  assert.match(result.body.loi, /đang chờ quản lý quyết định/i);
  assert.equal(state.chuyen.get(7).trang_thai, 'CHUA_CHAY');
});
