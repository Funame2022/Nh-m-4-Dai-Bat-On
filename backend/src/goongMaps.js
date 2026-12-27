const API_BASE = 'https://rsapi.goong.io/v2';
const API_DIRECTIONS = 'https://rsapi.goong.io/Direction';
const THOI_GIAN_CHO = 10000;

function taoLoi(trangThai, maLoi, message) {
  const error = new Error(message);
  error.trangThai = trangThai;
  error.maLoi = maLoi;
  return error;
}

function layKhoaMayChu() {
  const key = (process.env.GOONG_API_KEY || '').trim();
  if (!key) {
    throw taoLoi(
      503,
      'CHUA_CAU_HINH_GOONG_MAPS',
      'Tìm kiếm địa chỉ Goong chưa được cấu hình trên máy chủ.',
    );
  }
  return key;
}

function laPlaceIdHopLe(giaTri) {
  if (typeof giaTri !== 'string') return false;
  const placeId = giaTri.trim();
  return placeId.length >= 1 && placeId.length <= 512 && !/\s/.test(placeId);
}

function laToaDo(giaTri, nhoNhat, lonNhat) {
  if (giaTri === null || giaTri === undefined || giaTri === '') return false;
  const so = Number(giaTri);
  return Number.isFinite(so) && so >= nhoNhat && so <= lonNhat;
}

function laPhanHoiRong(data) {
  return data?.status === 'ZERO_RESULTS' || data?.status === 'NOT_FOUND';
}

async function goiJson(duongDan, thamSo, { choPhepRong = false } = {}) {
  const key = layKhoaMayChu();
  const url = new URL(`${API_BASE}${duongDan}`);
  for (const [ten, giaTri] of Object.entries(thamSo)) {
    if (giaTri !== undefined && giaTri !== null && giaTri !== '') {
      url.searchParams.set(ten, String(giaTri));
    }
  }
  url.searchParams.set('api_key', key);

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), THOI_GIAN_CHO);
  let response;
  try {
    response = await fetch(url.toString(), {
      method: 'GET',
      headers: { Accept: 'application/json' },
      signal: controller.signal,
    });
  } catch (error) {
    if (error?.name === 'AbortError') {
      throw taoLoi(
        503,
        'GOONG_MAPS_HET_THOI_GIAN',
        'Dịch vụ địa chỉ Goong phản hồi quá lâu. Vui lòng thử lại.',
      );
    }
    throw taoLoi(
      503,
      'GOONG_MAPS_KHONG_KHA_DUNG',
      'Không thể kết nối dịch vụ địa chỉ Goong. Vui lòng thử lại.',
    );
  } finally {
    clearTimeout(timer);
  }

  let data = null;
  try {
    data = await response.json();
  } catch (_) {
    data = null;
  }
  if (!response.ok) {
    if (response.status === 404 || laPhanHoiRong(data)) {
      throw taoLoi(
        404,
        'KHONG_TIM_THAY_DIA_DIEM',
        'Không tìm thấy địa điểm phù hợp tại vị trí này.',
      );
    }
    throw taoLoi(
      503,
      'GOONG_MAPS_KHONG_KHA_DUNG',
      'Dịch vụ địa chỉ Goong tạm thời không khả dụng. Vui lòng thử lại.',
    );
  }
  if (!data || typeof data !== 'object') {
    throw taoLoi(
      503,
      'GOONG_MAPS_PHAN_HOI_KHONG_HOP_LE',
      'Dịch vụ địa chỉ Goong trả về dữ liệu không hợp lệ.',
    );
  }
  if (laPhanHoiRong(data)) {
    if (choPhepRong) return data;
    throw taoLoi(
      404,
      'KHONG_TIM_THAY_DIA_DIEM',
      'Không tìm thấy địa điểm phù hợp tại vị trí này.',
    );
  }
  if (typeof data.status === 'string' && data.status !== '' && data.status !== 'OK') {
    throw taoLoi(
      503,
      'GOONG_MAPS_KHONG_KHA_DUNG',
      'Dịch vụ địa chỉ Goong tạm thời không khả dụng. Vui lòng thử lại.',
    );
  }
  return data;
}

function chuanHoaDiaDiem(data, fallback = {}) {
  const location = data?.geometry?.location;
  const viDo = location?.lat ?? fallback.viDo;
  const kinhDo = location?.lng ?? fallback.kinhDo;
  if (!laToaDo(viDo, -90, 90) || !laToaDo(kinhDo, -180, 180)) {
    throw taoLoi(
      503,
      'GOONG_MAPS_PHAN_HOI_KHONG_HOP_LE',
      'Dịch vụ địa chỉ Goong không trả về tọa độ hợp lệ.',
    );
  }
  const placeId = typeof data?.place_id === 'string' ? data.place_id.trim() : '';
  const formattedAddress = typeof data?.formatted_address === 'string'
    ? data.formatted_address.trim()
    : '';
  const name = typeof data?.name === 'string' ? data.name.trim() : '';
  return {
    placeId,
    diaChi: formattedAddress || name,
    viDo: Number(viDo),
    kinhDo: Number(kinhDo),
  };
}

function moTaGoiY(item) {
  if (typeof item?.description === 'string' && item.description.trim()) {
    return item.description.trim();
  }
  const main = typeof item?.structured_formatting?.main_text === 'string'
    ? item.structured_formatting.main_text.trim()
    : '';
  const secondary = typeof item?.structured_formatting?.secondary_text === 'string'
    ? item.structured_formatting.secondary_text.trim()
    : '';
  return [main, secondary].filter(Boolean).join(', ');
}

async function timGoiY(input, { sessionToken, viDo, kinhDo } = {}) {
  const query = typeof input === 'string' ? input.trim() : '';
  if (query.length < 3 || query.length > 200) {
    throw taoLoi(
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Vui lòng nhập từ 3 đến 200 ký tự để tìm địa điểm.',
    );
  }
  const token = typeof sessionToken === 'string' ? sessionToken.trim() : '';
  if (token.length > 128) {
    throw taoLoi(400, 'DU_LIEU_KHONG_HOP_LE', 'Phiên tìm kiếm không hợp lệ.');
  }
  const thamSo = { input: query, limit: 5 };
  if (laToaDo(viDo, -90, 90) && laToaDo(kinhDo, -180, 180)) {
    thamSo.location = `${Number(viDo)},${Number(kinhDo)}`;
    thamSo.radius = 50;
  }
  const data = await goiJson('/place/autocomplete', thamSo, { choPhepRong: true });
  if (!Array.isArray(data.predictions)) return [];
  return data.predictions
    .map((item) => ({
      placeId: typeof item?.place_id === 'string' ? item.place_id.trim() : '',
      text: moTaGoiY(item),
    }))
    .filter((item) => laPlaceIdHopLe(item.placeId) && item.text);
}

async function layChiTietDiaDiem(placeId) {
  if (!laPlaceIdHopLe(placeId)) {
    throw taoLoi(400, 'DU_LIEU_KHONG_HOP_LE', 'Place ID không hợp lệ.');
  }
  const id = placeId.trim();
  const data = await goiJson('/place/detail', { place_id: id });
  const result = data?.result;
  if (!result) {
    throw taoLoi(
      404,
      'KHONG_TIM_THAY_DIA_DIEM',
      'Không tìm thấy thông tin địa điểm.',
    );
  }
  const diaDiem = chuanHoaDiaDiem(result);
  if (!diaDiem.placeId) diaDiem.placeId = id;
  return diaDiem;
}

async function daoNguocToaDo(viDo, kinhDo) {
  if (!laToaDo(viDo, -90, 90) || !laToaDo(kinhDo, -180, 180)) {
    throw taoLoi(400, 'DU_LIEU_KHONG_HOP_LE', 'Tọa độ không hợp lệ.');
  }
  const data = await goiJson('/geocode', {
    latlng: `${Number(viDo)},${Number(kinhDo)}`,
  });
  const result = Array.isArray(data.results) ? data.results[0] : null;
  if (!result) {
    throw taoLoi(
      404,
      'KHONG_TIM_THAY_DIA_DIEM',
      'Không tìm thấy địa chỉ tại vị trí này. Vui lòng chọn vị trí khác.',
    );
  }
  const diaDiem = chuanHoaDiaDiem(result, { viDo, kinhDo });
  if (!diaDiem.placeId && !diaDiem.diaChi) {
    throw taoLoi(
      404,
      'KHONG_TIM_THAY_DIA_DIEM',
      'Không tìm thấy địa chỉ tại vị trí này. Vui lòng chọn vị trí khác.',
    );
  }
  return diaDiem;
}

function chuanHoaBuocChiDuong(step, index) {
  const viDo = Number(step?.start_location?.lat);
  const kinhDo = Number(step?.start_location?.lng);
  const viDoCuoi = Number(step?.end_location?.lat);
  const kinhDoCuoi = Number(step?.end_location?.lng);
  const huongDan = typeof step?.html_instructions === 'string'
    ? step.html_instructions.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim()
    : typeof step?.instruction === 'string'
      ? step.instruction.trim()
      : '';
  return {
    thu_tu: index + 1,
    huongDan,
    chiDan: step?.maneuver ?? step?.maneuver_type ?? null,
    khoangCachM: Number.isFinite(step?.distance?.value) ? step.distance.value : null,
    thoiGianS: Number.isFinite(step?.duration?.value) ? step.duration.value : null,
    viDo: Number.isFinite(viDo) ? viDo : null,
    kinhDo: Number.isFinite(kinhDo) ? kinhDo : null,
    viDoCuoi: Number.isFinite(viDoCuoi) ? viDoCuoi : null,
    kinhDoCuoi: Number.isFinite(kinhDoCuoi) ? kinhDoCuoi : null,
    polyline: typeof step?.polyline?.points === 'string'
      ? step.polyline.points
      : null,
  };
}

async function layMotChangDuong(diemDau, diemCuoi, { chiTiet = false } = {}) {
  const url = new URL(API_DIRECTIONS);
  url.searchParams.set('origin', `${diemDau.viDo},${diemDau.kinhDo}`);
  url.searchParams.set('destination', `${diemCuoi.viDo},${diemCuoi.kinhDo}`);
  url.searchParams.set('vehicle', 'car');
  url.searchParams.set('api_key', layKhoaMayChu());

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), THOI_GIAN_CHO);
  let response;
  try {
    response = await fetch(url.toString(), {
      method: 'GET',
      headers: { Accept: 'application/json' },
      signal: controller.signal,
    });
  } catch (error) {
    if (error?.name === 'AbortError') {
      throw taoLoi(
        503,
        'GOONG_DIRECTIONS_HET_THOI_GIAN',
        'Dịch vụ chỉ đường Goong phản hồi quá lâu. Vui lòng thử lại.',
      );
    }
    throw taoLoi(
      503,
      'GOONG_DIRECTIONS_KHONG_KHA_DUNG',
      'Không thể kết nối dịch vụ chỉ đường Goong. Vui lòng thử lại.',
    );
  } finally {
    clearTimeout(timer);
  }

  let data;
  try {
    data = await response.json();
  } catch (_) {
    data = null;
  }
  const route = data?.routes?.[0];
  if (!response.ok || !route) {
    if (data?.status === 'ZERO_RESULTS' || data?.status === 'NOT_FOUND') {
      throw taoLoi(
        404,
        'KHONG_TIM_THAY_DUONG_DI',
        'Không tìm thấy đường đi giữa các điểm đã chọn.',
      );
    }
    throw taoLoi(
      503,
      'GOONG_DIRECTIONS_KHONG_KHA_DUNG',
      'Dịch vụ chỉ đường Goong tạm thời không khả dụng. Vui lòng thử lại.',
    );
  }

  const encodedPolyline = route.overview_polyline?.points;
  if (typeof encodedPolyline !== 'string' || !encodedPolyline) {
    throw taoLoi(
      503,
      'GOONG_DIRECTIONS_PHAN_HOI_KHONG_HOP_LE',
      'Dịch vụ chỉ đường Goong trả về tuyến đường không hợp lệ.',
    );
  }
  const leg = Array.isArray(route.legs) ? route.legs[0] : null;
  const ketQua = {
    encodedPolyline,
    distanceMeters: Number.isFinite(leg?.distance?.value)
      ? leg.distance.value
      : null,
    durationSeconds: Number.isFinite(leg?.duration?.value)
      ? leg.duration.value
      : null,
  };
  if (chiTiet) {
    ketQua.steps = Array.isArray(leg?.steps)
      ? leg.steps.map(chuanHoaBuocChiDuong)
      : [];
  }
  return ketQua;
}

async function layChiDuong(diemXuatPhat, diemDung) {
  const laToaDoHopLe = (diem) =>
    diem &&
    laToaDo(diem.viDo, -90, 90) &&
    laToaDo(diem.kinhDo, -180, 180);
  if (
    !laToaDoHopLe(diemXuatPhat) ||
    !Array.isArray(diemDung) ||
    diemDung.length < 1 ||
    diemDung.length > 25 ||
    diemDung.some((diem) => !laToaDoHopLe(diem))
  ) {
    throw taoLoi(
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Vị trí xuất phát hoặc điểm dừng không hợp lệ.',
    );
  }

  const diemTheoThuTu = [diemXuatPhat, ...diemDung];
  const cacChangDuong = [];
  for (let index = 0; index < diemTheoThuTu.length - 1; index++) {
    cacChangDuong.push(
      await layMotChangDuong(diemTheoThuTu[index], diemTheoThuTu[index + 1]),
    );
  }

  const tong = (key) => {
    const cacGiaTri = cacChangDuong
      .map((chang) => chang[key])
      .filter(Number.isFinite);
    return cacGiaTri.length === cacChangDuong.length
      ? cacGiaTri.reduce((sum, value) => sum + value, 0)
      : null;
  };
  return {
    segments: cacChangDuong.map((chang) => chang.encodedPolyline),
    legs: cacChangDuong.map((chang) => ({
      distanceMeters: chang.distanceMeters,
      durationSeconds: chang.durationSeconds,
    })),
    distanceMeters: tong('distanceMeters'),
    durationSeconds: tong('durationSeconds'),
  };
}

async function layChiDuongChiTiet(diemXuatPhat, diemDung) {
  const laToaDoHopLe = (diem) =>
    diem &&
    laToaDo(diem.viDo, -90, 90) &&
    laToaDo(diem.kinhDo, -180, 180);
  if (
    !laToaDoHopLe(diemXuatPhat) ||
    !Array.isArray(diemDung) ||
    diemDung.length < 1 ||
    diemDung.length > 25 ||
    diemDung.some((diem) => !laToaDoHopLe(diem))
  ) {
    throw taoLoi(
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Vị trí xuất phát hoặc điểm dừng không hợp lệ.',
    );
  }

  const diemTheoThuTu = [diemXuatPhat, ...diemDung];
  const cacChangDuong = [];
  for (let index = 0; index < diemTheoThuTu.length - 1; index++) {
    cacChangDuong.push(
      await layMotChangDuong(
        diemTheoThuTu[index],
        diemTheoThuTu[index + 1],
        { chiTiet: true },
      ),
    );
  }

  const tong = (key) => {
    const cacGiaTri = cacChangDuong
      .map((chang) => chang[key])
      .filter(Number.isFinite);
    return cacGiaTri.length === cacChangDuong.length
      ? cacGiaTri.reduce((sum, value) => sum + value, 0)
      : null;
  };
  const steps = [];
  cacChangDuong.forEach((chang, legIndex) => {
    for (const buoc of chang.steps || []) {
      steps.push({ ...buoc, legIndex, thu_tu: steps.length + 1 });
    }
  });
  return {
    segments: cacChangDuong.map((chang) => chang.encodedPolyline),
    legs: cacChangDuong.map((chang, legIndex) => ({
      legIndex,
      distanceMeters: chang.distanceMeters,
      durationSeconds: chang.durationSeconds,
      steps: chang.steps || [],
    })),
    steps,
    distanceMeters: tong('distanceMeters'),
    durationSeconds: tong('durationSeconds'),
  };
}

module.exports = {
  timGoiY,
  layChiTietDiaDiem,
  daoNguocToaDo,
  layChiDuong,
  layChiDuongChiTiet,
  laPlaceIdHopLe,
};
