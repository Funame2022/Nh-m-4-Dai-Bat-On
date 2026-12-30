const REQUIRED_DRIVER_DOCUMENTS = Object.freeze([
  'CCCD_TREN',
  'CCCD_DUOI',
  'GPLX_TREN',
  'GPLX_DUOI',
  'KHAM_SUCKHOE',
  'XET_NGHIEM_MA_TUY',
  'ANH_CHAN_DUNG',
]);

const EXPIRY_REQUIRED_DOCUMENTS = new Set([
  'GPLX_TREN',
  'GPLX_DUOI',
  'KHAM_SUCKHOE',
  'XET_NGHIEM_MA_TUY',
]);

const DRIVER_DOCUMENT_LABELS = Object.freeze({
  CCCD_TREN: 'CCCD mặt trước',
  CCCD_DUOI: 'CCCD mặt sau',
  GPLX_TREN: 'GPLX mặt trước',
  GPLX_DUOI: 'GPLX mặt sau',
  KHAM_SUCKHOE: 'Giấy khám sức khỏe',
  XET_NGHIEM_MA_TUY: 'Phiếu xét nghiệm ma túy',
  BIEN_BAN_NONG_DO_CON: 'Biên bản đo nồng độ cồn theo chuyến',
  ANH_CHAN_DUNG: 'Ảnh chân dung',
});

function laNgayIso(ngay) {
  if (typeof ngay !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(ngay)) return false;
  const parsed = new Date(`${ngay}T00:00:00.000Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === ngay;
}

function ngayHienTaiIso(now = new Date()) {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

function themNgay(ngayIso, soNgay) {
  if (!laNgayIso(ngayIso) || !Number.isInteger(soNgay) || soNgay < 1 || soNgay > 3650) {
    return null;
  }
  const date = new Date(`${ngayIso}T00:00:00.000Z`);
  date.setUTCDate(date.getUTCDate() + soNgay);
  return date.toISOString().slice(0, 10);
}

function tinhHanSuDung({
  loaiTaiLieu,
  hanSuDung,
  ngayCap,
  ngayLayMau,
  ngayKy,
  xacNhanHanTheoCauHinh,
  cauHinh,
}) {
  if (hanSuDung != null && hanSuDung !== '') {
    if (!laNgayIso(hanSuDung)) {
      return { loi: 'Ngày hết hạn không hợp lệ.' };
    }
    return { hanSuDung, nguon: 'IN_DOCUMENT', cauHinh: null, ngayGoc: null };
  }

  if (loaiTaiLieu === 'BIEN_BAN_NONG_DO_CON') {
    const day = ngayCap;
    if (!laNgayIso(day)) {
      return { loi: 'Biên bản nồng độ cồn cần có ngày lập.' };
    }
    return { hanSuDung: day, nguon: 'PER_SHIFT', cauHinh: null, ngayGoc: day };
  }

  const configCode = loaiTaiLieu === 'KHAM_SUCKHOE'
    ? 'KHOE_NGAY_HIEU_LUC'
    : loaiTaiLieu === 'XET_NGHIEM_MA_TUY'
      ? 'MA_TUY_NGAY_HIEU_LUC'
      : null;
  if (!configCode) {
    return { hanSuDung: null, nguon: null, cauHinh: null, ngayGoc: null };
  }
  if (!xacNhanHanTheoCauHinh) {
    return { hanSuDung: null, nguon: null, cauHinh: null, ngayGoc: null };
  }
  if (!cauHinh || !cauHinh.xac_nhan_luc || !cauHinh.nguoi_xac_nhan_id) {
    return { loi: 'Chưa có thời hạn cấu hình được Admin xác nhận.' };
  }

  const sourceDate = configCode === 'KHOE_NGAY_HIEU_LUC'
    ? ngayCap
    : cauHinh.moc_ngay === 'NGAY_LAY_MAU'
      ? ngayLayMau
      : cauHinh.moc_ngay === 'NGAY_KY'
        ? ngayKy
        : null;
  if (!laNgayIso(sourceDate)) {
    return { loi: 'Thiếu ngày gốc để tính hạn theo cấu hình.' };
  }
  const expiryDate = themNgay(sourceDate, Number(cauHinh.so_ngay_hieu_luc));
  if (!expiryDate) return { loi: 'Thời hạn cấu hình không hợp lệ.' };
  return {
    hanSuDung: expiryDate,
    nguon: 'SYSTEM_CONFIG',
    ngayGoc: sourceDate,
    cauHinh: {
      ma: configCode,
      mocNgay: cauHinh.moc_ngay,
      soNgay: Number(cauHinh.so_ngay_hieu_luc),
      ngayGoc: sourceDate,
      hanSuDung: expiryDate,
      nguoiXacNhanId: Number(cauHinh.nguoi_xac_nhan_id),
      xacNhanLuc: cauHinh.xac_nhan_luc,
    },
  };
}

function danhSachGiayToThieu(documents, today) {
  const byType = new Map(
    (Array.isArray(documents) ? documents : []).map((document) => [
      document.loai_tai_lieu,
      document,
    ]),
  );
  return REQUIRED_DRIVER_DOCUMENTS.filter((type) => {
    const document = byType.get(type);
    if (
      !document ||
      document.da_xoa_luc ||
      document.trang_thai !== 'DAT' ||
      document.trang_thai_chat_luong !== 'DAT'
    ) {
      return true;
    }
    if (EXPIRY_REQUIRED_DOCUMENTS.has(type)) {
      return !document.han_su_dung || String(document.han_su_dung).slice(0, 10) < today;
    }
    return Boolean(
      document.han_su_dung &&
      String(document.han_su_dung).slice(0, 10) < today,
    );
  });
}

function kiemTraThongTinBatBuoc(profile) {
  const missing = [];
  const requiredText = [
    ['ho_ten', 'Họ tên'],
    ['ma_cccd', 'Số CCCD'],
    ['que_quan', 'Quê quán'],
    ['dia_chi_thuong_tru', 'Địa chỉ thường trú'],
    ['so_gplx', 'Số GPLX'],
    ['hang_gplx', 'Hạng GPLX'],
    ['nguoi_lien_he_khan_cap', 'Người liên hệ khẩn cấp'],
    ['sdt_lien_he_khan_cap', 'Số liên hệ khẩn cấp'],
  ];
  for (const [key, label] of requiredText) {
    if (typeof profile?.[key] !== 'string' || profile[key].trim() === '') {
      missing.push(label);
    }
  }
  if (!/^\d{9,12}$/.test(String(profile?.ma_cccd || ''))) missing.push('Số CCCD hợp lệ');
  if (!laNgayIso(String(profile?.ngay_sinh || ''))) missing.push('Ngày sinh');
  if (!laNgayIso(String(profile?.han_cccd || ''))) missing.push('Ngày hết hạn CCCD');
  if (!laNgayIso(String(profile?.han_gplx || ''))) missing.push('Ngày hết hạn GPLX');
  return [...new Set(missing)];
}

module.exports = {
  REQUIRED_DRIVER_DOCUMENTS,
  DRIVER_DOCUMENT_LABELS,
  EXPIRY_REQUIRED_DOCUMENTS,
  laNgayIso,
  ngayHienTaiIso,
  themNgay,
  tinhHanSuDung,
  danhSachGiayToThieu,
  kiemTraThongTinBatBuoc,
};
