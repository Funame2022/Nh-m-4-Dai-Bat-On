const DUNG_TRAM_GIAY_MAC_DINH = 45;
const HE_SO_DUONG_BO = 1.25;
const TOC_DO_TRUNG_BINH_KM_H = 25;
const KHOANG_CACH_SAP_DEN_M = 80;
const LE_CH_VN_MS = 7 * 60 * 60 * 1000;

function laSoHuuHan(giaTri) {
  return typeof giaTri === 'number' && Number.isFinite(giaTri);
}

function laToaDo(viDo, kinhDo) {
  return (
    giaTriHopLe(viDo, -90, 90) &&
    giaTriHopLe(kinhDo, -180, 180)
  );
}

function giaTriHopLe(giaTri, min, max) {
  if (giaTri === null || giaTri === undefined || giaTri === '') return false;
  const so = Number(giaTri);
  return Number.isFinite(so) && so >= min && so <= max;
}

function haversineMeters(a, b) {
  const R = 6371000;
  const rad = (goc) => (goc * Math.PI) / 180;
  const dLat = rad(Number(b.vi_do) - Number(a.vi_do));
  const dLon = rad(Number(b.kinh_do) - Number(a.kinh_do));
  const lat1 = rad(Number(a.vi_do));
  const lat2 = rad(Number(b.vi_do));
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(h)));
}

function giayTrongNgay(gio) {
  if (typeof gio !== 'string') return null;
  const match = /^(\d{1,2}):(\d{2})(?::(\d{2}))?/.exec(gio.trim());
  if (!match) return null;
  const gioSo = Number(match[1]);
  const phut = Number(match[2]);
  const giay = Number(match[3] ?? 0);
  if (gioSo > 23 || phut > 59 || giay > 59) return null;
  return gioSo * 3600 + phut * 60 + giay;
}

function ngayVietNam(date) {
  const shifted = new Date(date.getTime() + LE_CH_VN_MS);
  const nam = shifted.getUTCFullYear();
  const thang = String(shifted.getUTCMonth() + 1).padStart(2, '0');
  const ngay = String(shifted.getUTCDate()).padStart(2, '0');
  return `${nam}-${thang}-${ngay}`;
}

function mocThoiGianVietNam(ngay, giayTrongNgaySo) {
  const [nam, thang, ngayTrongThang] = ngay.split('-').map(Number);
  return Date.UTC(nam, thang - 1, ngayTrongThang) + giayTrongNgaySo * 1000 - LE_CH_VN_MS;
}

function dinhDangGioVietNam(date) {
  const shifted = new Date(date.getTime() + LE_CH_VN_MS);
  const gio = String(shifted.getUTCHours()).padStart(2, '0');
  const phut = String(shifted.getUTCMinutes()).padStart(2, '0');
  return `${gio}:${phut}`;
}

function taoChangDuongKhoangCach(diemXuatPhat, diemDung) {
  const diem = [diemXuatPhat, ...diemDung];
  const changDuong = [];
  for (let i = 0; i < diem.length - 1; i++) {
    const distanceMeters = Math.round(
      haversineMeters(diem[i], diem[i + 1]) * HE_SO_DUONG_BO,
    );
    const durationSeconds = Math.max(
      1,
      Math.round((distanceMeters / 1000 / TOC_DO_TRUNG_BINH_KM_H) * 3600),
    );
    changDuong.push({ distanceMeters, durationSeconds });
  }
  return changDuong;
}

function chuanHoaDiemDung(diem) {
  return {
    id: diem.id ?? null,
    thu_tu: diem.thu_tu ?? null,
    ten: typeof diem.ten === 'string' ? diem.ten : '',
    dia_chi: typeof diem.dia_chi === 'string' ? diem.dia_chi : '',
    vi_do: laToaDo(diem.vi_do, diem.kinh_do) ? Number(diem.vi_do) : null,
    kinh_do: laToaDo(diem.vi_do, diem.kinh_do) ? Number(diem.kinh_do) : null,
    gio_du_kien: typeof diem.gio_du_kien === 'string' ? diem.gio_du_kien : null,
    la_diem_cua_con: diem.la_diem_cua_con === true,
  };
}

function tinhThoiGianBieu({
  diemDung = [],
  viTriBatDau = null,
  viTriHienTai = null,
  trangThai = 'CHUA_TAO',
  hienTai = new Date(),
  legs = null,
  dungTramGiay = DUNG_TRAM_GIAY_MAC_DINH,
}) {
  if (!Array.isArray(diemDung)) {
    throw new TypeError('diemDung phải là mảng');
  }
  const now = hienTai instanceof Date ? hienTai : new Date(hienTai);
  if (Number.isNaN(now.getTime())) {
    throw new TypeError('hienTai không hợp lệ');
  }

  const coViTriHienTai = viTriHienTai && laToaDo(viTriHienTai.vi_do, viTriHienTai.kinh_do);
  const tatCaDiemCoToaDo = diemDung.every((diem) => laToaDo(diem.vi_do, diem.kinh_do));
  const laDangChay = trangThai === 'DANG_CHAY';
  const coTheUocTinh = laDangChay && coViTriHienTai && tatCaDiemCoToaDo;

  let nguonUocTinh = 'CHUA_CO_DU_LIEU';
  let cacChang = null;
  if (coTheUocTinh) {
    const legGoongHopLe =
      Array.isArray(legs) &&
      legs.length === diemDung.length &&
      legs.every(
        (leg) =>
          laSoHuuHan(leg?.distanceMeters) &&
          laSoHuuHan(leg?.durationSeconds) &&
          leg.distanceMeters >= 0 &&
          leg.durationSeconds >= 0,
      );
    if (legGoongHopLe) {
      cacChang = legs.map((leg) => ({
        distanceMeters: leg.distanceMeters,
        durationSeconds: leg.durationSeconds,
      }));
      nguonUocTinh = 'GOONG';
    } else {
      cacChang = taoChangDuongKhoangCach(
        { vi_do: Number(viTriHienTai.vi_do), kinh_do: Number(viTriHienTai.kinh_do) },
        diemDung.map((diem) => ({ vi_do: Number(diem.vi_do), kinh_do: Number(diem.kinh_do) })),
      );
      nguonUocTinh = 'KHOANG_CACH';
    }
  }

  const ngay = ngayVietNam(now);
  let tongGiay = 0;
  let tongMet = 0;

  const ketQuaDiemDung = diemDung.map((rawDiem, index) => {
    const diem = chuanHoaDiemDung(rawDiem);
    const giayDuKien = giayTrongNgay(diem.gio_du_kien);
    const mocDuKien = giayDuKien == null ? null : mocThoiGianVietNam(ngay, giayDuKien);
    const ketQua = {
      ...diem,
      trang_thai: 'CHUA_CO_UOC_TINH',
      khoang_cach_m: null,
      phut_con_lai: null,
      gio_den_du_kien: null,
      tre_phut: null,
    };
    if (!cacChang) return ketQua;

    const chang = cacChang[index];
    if (index > 0) tongGiay += dungTramGiay;
    tongGiay += chang.durationSeconds;
    tongMet += chang.distanceMeters;
    const mocDen = new Date(now.getTime() + tongGiay * 1000);
    return {
      ...ketQua,
      trang_thai: tongMet <= KHOANG_CACH_SAP_DEN_M ? 'SAP_DEN' : 'DU_KIEN',
      khoang_cach_m: Math.round(tongMet),
      phut_con_lai: Math.max(0, Math.ceil(tongGiay / 60)),
      gio_den_du_kien: dinhDangGioVietNam(mocDen),
      tre_phut: mocDuKien == null
        ? null
        : Math.round((mocDen.getTime() - mocDuKien) / 60000),
    };
  });

  if (trangThai === 'HOAN_THANH') {
    for (const diem of ketQuaDiemDung) diem.trang_thai = 'DA_HOAN_THANH';
  }

  return {
    nguon_uoc_tinh: nguonUocTinh,
    thoi_diem_tinh: now.toISOString(),
    dung_tram_giay: dungTramGiay,
    vi_tri_bat_dau: viTriBatDau && laToaDo(viTriBatDau.vi_do, viTriBatDau.kinh_do)
      ? {
          vi_do: Number(viTriBatDau.vi_do),
          kinh_do: Number(viTriBatDau.kinh_do),
          thoi_diem: viTriBatDau.thoi_diem ?? null,
        }
      : null,
    vi_tri_hien_tai: coViTriHienTai
      ? {
          vi_do: Number(viTriHienTai.vi_do),
          kinh_do: Number(viTriHienTai.kinh_do),
          thoi_diem: viTriHienTai.thoi_diem ?? null,
        }
      : null,
    diem_dung: ketQuaDiemDung,
  };
}

module.exports = {
  tinhThoiGianBieu,
  haversineMeters,
  giayTrongNgay,
  ngayVietNam,
  dinhDangGioVietNam,
  DUNG_TRAM_GIAY_MAC_DINH,
};
