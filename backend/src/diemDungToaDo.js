const goongMaps = require('./goongMaps');

async function boSungToaDoDiemDung(danhSach) {
  return Promise.all(danhSach.map(async (diem) => {
    const coToaDo = diem.vi_do !== null && diem.vi_do !== undefined &&
      diem.kinh_do !== null && diem.kinh_do !== undefined &&
      Number.isFinite(Number(diem.vi_do)) && Number.isFinite(Number(diem.kinh_do));
    if (!diem.goong_place_id || coToaDo) return diem;
    try {
      const chiTiet = await goongMaps.layChiTietDiaDiem(diem.goong_place_id);
      return {
        ...diem,
        vi_do: chiTiet.viDo,
        kinh_do: chiTiet.kinhDo,
        dia_chi: diem.dia_chi || chiTiet.diaChi,
      };
    } catch (_) {
      return diem;
    }
  }));
}

module.exports = { boSungToaDoDiemDung };
