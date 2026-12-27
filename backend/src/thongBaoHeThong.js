const { SU_KIEN } = require('./thongBaoCatalog');
const { baoThayDoiHopThu } = require('./hopThuRealtime');

function ungDungTheoVaiTro(vaiTro) {
  return vaiTro === 'QUAN_LY' ? 'ADMIN' : 'CLIENT';
}

function chuanHoaMaNguon(loaiNguon, nguonId) {
  return `${loaiNguon}:${nguonId}`;
}

async function taoOutbox(client, {
  loaiNguon,
  nguonId,
  nguoiNhanId,
  ungDung,
  loaiSuKien,
  tieuDe,
  noiDung,
  duLieu = {},
  khoaChongTrung,
  thongBaoHopThu = true,
}) {
  const data = {
    loaiSuKien,
    nguonLoai: loaiNguon,
    nguonId: String(nguonId ?? ''),
    ...duLieu,
  };
  const payload = JSON.stringify({
    title: tieuDe,
    body: noiDung,
    data,
  });
  const outboxKey = `outbox:${loaiNguon}:${nguonId}:${nguoiNhanId}:${loaiSuKien}`;
  const kq = await client.query(`
    INSERT INTO thong_bao_outbox (
      thong_bao_loai, thong_bao_id, nguoi_nhan_id, ung_dung,
      khoa_chong_trung, payload
    ) VALUES ($1, $2, $3, $4, $5, $6::jsonb)
    ON CONFLICT (khoa_chong_trung) DO NOTHING
    RETURNING id
  `, [
    loaiNguon,
    nguonId,
    nguoiNhanId,
    ungDung,
    khoaChongTrung ?? outboxKey,
    payload,
  ]);
  if (kq.rows?.[0] && thongBaoHopThu) {
    baoThayDoiHopThu(client, [nguoiNhanId]);
  }
  return kq;
}

async function taoOutboxTuThongBaoCu(client, {
  loaiNguon,
  nguonId,
  nguoiNhanId,
  vaiTro,
  loaiSuKien,
  tieuDe,
  noiDung,
  duLieu = {},
  thongBaoHopThu = true,
}) {
  return taoOutbox(client, {
    loaiNguon,
    nguonId,
    nguoiNhanId,
    ungDung: ungDungTheoVaiTro(vaiTro),
    loaiSuKien,
    tieuDe,
    noiDung,
    duLieu,
    thongBaoHopThu,
  });
}

async function taoThongBaoHeThong(client, {
  nguoiNhanIds,
  loaiSuKien,
  tieuDe,
  noiDung,
  duLieu = {},
  khoaChongTrung,
}) {
  const ids = [...new Set((nguoiNhanIds ?? []).map(Number))].filter(
    (id) => Number.isSafeInteger(id) && id > 0,
  );
  if (ids.length === 0 || !Object.values(SU_KIEN).includes(loaiSuKien)) {
    return [];
  }

  const nguoiDung = await client.query(`
    SELECT id, vai_tro
    FROM nguoi_dung
    WHERE id = ANY($1::int[]) AND dang_hoat_dong = TRUE
  `, [ids]);
  if (!nguoiDung.rows?.length) return [];

  const biTat = await client.query(`
    SELECT nguoi_dung_id
    FROM thong_bao_cai_dat
    WHERE nguoi_dung_id = ANY($1::int[])
      AND loai_su_kien = $2 AND bat = FALSE
  `, [ids, loaiSuKien]);
  const boQua = new Set((biTat.rows ?? []).map((row) => Number(row.nguoi_dung_id)));

  const daTao = [];
  for (const nguoi of nguoiDung.rows) {
    const nguoiNhanId = Number(nguoi.id);
    const key = `${khoaChongTrung}:${nguoiNhanId}:${loaiSuKien}`;
    const kq = await client.query(`
      INSERT INTO thong_bao_he_thong (
        nguoi_nhan_id, loai_su_kien, tieu_de, noi_dung, du_lieu, khoa_chong_trung
      ) VALUES ($1, $2, $3, $4, $5::jsonb, $6)
      ON CONFLICT (khoa_chong_trung) DO NOTHING
      RETURNING id, nguoi_nhan_id
    `, [
      nguoiNhanId,
      loaiSuKien,
      tieuDe,
      noiDung,
      JSON.stringify(duLieu),
      key,
    ]);
    const daChen = kq.rows?.[0];
    if (!daChen) continue;
    daTao.push(daChen);
    baoThayDoiHopThu(client, [nguoiNhanId]);
    if (boQua.has(nguoiNhanId)) continue;
    await taoOutbox(client, {
      loaiNguon: 'HE_THONG',
      nguonId: daChen.id,
      nguoiNhanId,
      ungDung: ungDungTheoVaiTro(nguoi.vai_tro),
      loaiSuKien,
      tieuDe,
      noiDung,
      duLieu,
      khoaChongTrung: `outbox:${chuanHoaMaNguon('HE_THONG', daChen.id)}:${nguoiNhanId}`,
      thongBaoHopThu: false,
    });
  }
  return daTao;
}

async function taoThongBaoChoVaiTro(client, vaiTro, thongBao) {
  const kq = await client.query(`
    SELECT id FROM nguoi_dung
    WHERE vai_tro = $1 AND dang_hoat_dong = TRUE
  `, [vaiTro]);
  const ids = (kq.rows ?? []).map((row) => Number(row.id));
  return taoThongBaoHeThong(client, {
    ...thongBao,
    nguoiNhanIds: ids,
  });
}

module.exports = {
  ungDungTheoVaiTro,
  taoOutbox,
  taoOutboxTuThongBaoCu,
  taoThongBaoHeThong,
  taoThongBaoChoVaiTro,
};
