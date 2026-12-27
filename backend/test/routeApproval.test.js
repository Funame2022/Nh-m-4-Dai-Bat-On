const { test, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { xuLyQuyetDinh } = require('../src/routeApproval');

const state = {
  yeuCau: null,
  phienBan: new Map(),
  suVu: null,
  quyetDinh: [],
  kiemToan: [],
  viTriMoiNhat: null,
};

function resetState() {
  state.yeuCau = {
    id: 5,
    chuyen_di_id: 7,
    su_vu_id: 9,
    phien_ban_hien_tai_id: 11,
    phien_ban_de_xuat_id: 12,
    nguoi_gui_id: 3,
    ly_do: 'Kẹt xe',
    ghi_chu: null,
    vi_do: 10.005,
    kinh_do: 106.0,
    do_chinh_xac: 5,
    pham_vi_duyet: 'DEN_DIEM_DUNG_KE_TIEP',
    hieu_luc_den: null,
    trang_thai: 'CHO_DUYET',
  };
  state.phienBan = new Map([
    [11, {
      id: 11,
      chuyen_di_id: 7,
      phien_ban: 1,
      loai: 'GOC',
      segments: [[
        { viDo: 10.0, kinhDo: 106.0 },
        { viDo: 10.01, kinhDo: 106.0 },
      ]],
      diem_dung: [
        { id: 101, progressMeters: 555 },
        { id: 102, progressMeters: 1111 },
      ],
      trang_thai: 'HIEU_LUC',
    }],
    [12, {
      id: 12,
      chuyen_di_id: 7,
      phien_ban: 2,
      loai: 'THAY_THE_DE_XUAT',
      segments: [[
        { viDo: 10.005, kinhDo: 106.0 },
        { viDo: 10.01, kinhDo: 106.0 },
      ]],
      diem_dung: [
        { id: 101, progressMeters: 0 },
        { id: 102, progressMeters: 555 },
      ],
      trang_thai: 'DE_XUAT',
    }],
  ]);
  state.suVu = { id: 9, chuyen_di_id: 7, loai: 'LECH_TUYEN', trang_thai: 'CHO_PHE_DUYET' };
  state.quyetDinh = [];
  state.kiemToan = [];
  state.viTriMoiNhat = null;
}

function capNhatTheoSet(row, sql, params) {
  const keys = [...sql.matchAll(/(\w+)\s*=\s*\$(\d+)/g)].map((m) => ({
    key: m[1],
    index: Number(m[2]) - 1,
  }));
  for (const { key, index } of keys) {
    row[key] = params[index];
  }
}

async function query(sql, params = []) {
  if (/SELECT \* FROM quyet_dinh_tuyen WHERE idempotency_key/.test(sql)) {
    const row = state.quyetDinh.find((item) => item.idempotency_key === params[0]);
    return { rows: row ? [row] : [] };
  }
  if (/SELECT \* FROM yeu_cau_tuyen_thay_the WHERE id = \$1(?: LIMIT 1)?/.test(sql)) {
    return { rows: [state.yeuCau] };
  }
  if (/SELECT \* FROM yeu_cau_tuyen_thay_the WHERE id = \$1 FOR UPDATE/.test(sql)) {
    return { rows: [state.yeuCau] };
  }
  if (/SELECT \* FROM phien_ban_tuyen WHERE id = \$1/.test(sql)) {
    const row = state.phienBan.get(Number(params[0]));
    return { rows: row ? [row] : [] };
  }
  if (/FROM vi_tri_xe/.test(sql)) {
    return { rows: state.viTriMoiNhat ? [{ ...state.viTriMoiNhat }] : [] };
  }
  if (/INSERT INTO quyet_dinh_tuyen/.test(sql)) {
    let row;
    if (/VALUES \(\$1, \$2, 'DA_XEM'/.test(sql)) {
      row = {
        id: state.quyetDinh.length + 1,
        yeu_cau_id: params[0],
        admin_id: params[1],
        hanh_dong: 'DA_XEM',
        ly_do: params[2],
        idempotency_key: params[3],
      };
    } else if (/VALUES \(\$1, \$2, 'YEU_CAU_GIAI_TRINH'/.test(sql)) {
      row = {
        id: state.quyetDinh.length + 1,
        yeu_cau_id: params[0],
        admin_id: params[1],
        hanh_dong: 'YEU_CAU_GIAI_TRINH',
        ly_do: params[2],
        idempotency_key: params[3],
      };
    } else if (/VALUES \(\$1, \$2, 'DUYET'/.test(sql)) {
      row = {
        id: state.quyetDinh.length + 1,
        yeu_cau_id: params[0],
        admin_id: params[1],
        hanh_dong: 'DUYET',
        pham_vi: params[2],
        hieu_luc_den: params[3],
        ly_do: params[4],
        idempotency_key: params[5],
      };
    } else {
      row = {
        id: state.quyetDinh.length + 1,
        yeu_cau_id: params[0],
        admin_id: params[1],
        hanh_dong: 'TU_CHOI',
        ly_do: params[2],
        idempotency_key: params[3],
      };
    }
    state.quyetDinh.push(row);
    return { rows: [row] };
  }
  if (/UPDATE phien_ban_tuyen\s+SET loai = 'THAY_THE_DA_DUYET'/.test(sql)) {
    const row = state.phienBan.get(Number(params[4]));
    row.loai = 'THAY_THE_DA_DUYET';
    row.trang_thai = 'HIEU_LUC';
    row.pham_vi_duyet = params[0];
    row.diem_dung_ket_thuc_id = params[1];
    row.hieu_luc_den = params[2];
    row.tao_boi = params[3];
    return { rows: [row] };
  }
  if (/UPDATE phien_ban_tuyen\s+SET trang_thai = 'HET_HIEU_LUC'/.test(sql)) {
    const row = state.phienBan.get(11);
    if (row) row.trang_thai = 'HET_HIEU_LUC';
    return { rows: [row] };
  }
  if (/UPDATE phien_ban_tuyen SET trang_thai = 'TU_CHOI'/.test(sql)) {
    const row = state.phienBan.get(Number(params[0]));
    if (row) row.trang_thai = 'TU_CHOI';
    return { rows: [row] };
  }
  if (/UPDATE yeu_cau_tuyen_thay_the\s+SET trang_thai = 'DA_DUYET'/.test(sql)) {
    state.yeuCau.trang_thai = 'DA_DUYET';
    state.yeuCau.pham_vi_duyet = params[0];
    state.yeuCau.hieu_luc_den = params[1];
    return { rows: [state.yeuCau] };
  }
  if (/UPDATE yeu_cau_tuyen_thay_the\s+SET trang_thai = 'TU_CHOI'/.test(sql)) {
    state.yeuCau.trang_thai = 'TU_CHOI';
    return { rows: [state.yeuCau] };
  }
  if (/UPDATE yeu_cau_tuyen_thay_the SET cap_nhat_luc/.test(sql)) {
    return { rows: [state.yeuCau] };
  }
  if (/UPDATE su_vu_lech_tuyen[\s\S]*SET trang_thai = 'DA_DONG'/.test(sql)) {
    if (state.suVu) state.suVu.trang_thai = 'DA_DONG';
    return { rows: state.suVu ? [state.suVu] : [] };
  }
  if (/UPDATE su_vu_lech_tuyen[\s\S]*SET trang_thai = 'TU_CHOI'/.test(sql)) {
    if (state.suVu) state.suVu.trang_thai = 'TU_CHOI';
    return { rows: state.suVu ? [state.suVu] : [] };
  }
  if (/UPDATE canh_bao_van_hanh/.test(sql)) return { rows: [] };
  if (/INSERT INTO nhat_ky_kiem_toan/.test(sql)) {
    state.kiemToan.push({ params });
    return { rows: [{ id: state.kiemToan.length }] };
  }
  return { rows: [] };
}

const db = { query };

beforeEach(resetState);

test('Admin duyệt yêu cầu: route đề xuất thành hiệu lực, route cũ hết hiệu lực, đóng sự vụ và audit', async () => {
  const result = await xuLyQuyetDinh({
    yeuCauId: 5,
    adminId: 2,
    hanhDong: 'DUYET',
    phamVi: 'DEN_DIEM_DUNG_KE_TIEP',
    db,
  });
  assert.equal(result.yeuCau.trang_thai, 'DA_DUYET');
  assert.equal(result.phienBan.id, 12);
  assert.equal(result.phienBan.trang_thai, 'HIEU_LUC');
  assert.equal(result.phienBan.loai, 'THAY_THE_DA_DUYET');
  assert.equal(result.phienBan.diem_dung_ket_thuc_id, 101);
  assert.equal(state.phienBan.get(11).trang_thai, 'HET_HIEU_LUC');
  assert.equal(state.suVu.trang_thai, 'DA_DONG');
  assert.equal(result.quyetDinh.hanh_dong, 'DUYET');
  assert.equal(state.kiemToan.length, 1);
});

test('Admin duyệt đến điểm dừng kế tiếp dùng tiến độ mới nhất khi tuyến đề xuất quay gần nhau', async () => {
  const deXuat = state.phienBan.get(12);
  deXuat.segments = [
    [
      { viDo: 10.0, kinhDo: 106.0 },
      { viDo: 10.01, kinhDo: 106.0 },
    ],
    [
      { viDo: 10.01, kinhDo: 106.0 },
      { viDo: 10.0, kinhDo: 106.0 },
    ],
  ];
  deXuat.diem_dung = [
    { id: 101, progressMeters: 500 },
    { id: 102, progressMeters: 1100 },
    { id: 103, progressMeters: 1700 },
    { id: 104, progressMeters: 2200 },
  ];
  state.viTriMoiNhat = {
    vi_do: 10.004,
    kinh_do: 106.0,
    progress_m: 1780,
  };

  const result = await xuLyQuyetDinh({
    yeuCauId: 5,
    adminId: 2,
    hanhDong: 'DUYET',
    phamVi: 'DEN_DIEM_DUNG_KE_TIEP',
    db,
  });

  assert.equal(result.phienBan.diem_dung_ket_thuc_id, 104);
});

test('Quyết định thứ hai bị từ chối 409 sau khi đã duyệt', async () => {
  await xuLyQuyetDinh({
    yeuCauId: 5,
    adminId: 2,
    hanhDong: 'DUYET',
    db,
  });
  await assert.rejects(
    () => xuLyQuyetDinh({
      yeuCauId: 5,
      adminId: 3,
      hanhDong: 'TU_CHOI',
      db,
    }),
    (error) => error.trangThai === 409,
  );
  assert.equal(state.quyetDinh.length, 1);
});

test('Idempotency key trả lại quyết định cũ và không tạo thêm audit', async () => {
  const first = await xuLyQuyetDinh({
    yeuCauId: 5,
    adminId: 2,
    hanhDong: 'TU_CHOI',
    lyDo: 'Không đủ lý do',
    idempotencyKey: 'key-1',
    db,
  });
  const second = await xuLyQuyetDinh({
    yeuCauId: 5,
    adminId: 2,
    hanhDong: 'TU_CHOI',
    lyDo: 'Không đủ lý do',
    idempotencyKey: 'key-1',
    db,
  });
  assert.equal(first.idempotent, false);
  assert.equal(second.idempotent, true);
  assert.equal(state.quyetDinh.length, 1);
  assert.equal(state.kiemToan.length, 1);
});

test('Đánh dấu đã xem không làm thay đổi trạng thái yêu cầu chờ duyệt', async () => {
  const result = await xuLyQuyetDinh({
    yeuCauId: 5,
    adminId: 2,
    hanhDong: 'DA_XEM',
    db,
  });
  assert.equal(result.yeuCau.trang_thai, 'CHO_DUYET');
  assert.equal(result.quyetDinh.hanh_dong, 'DA_XEM');
});
