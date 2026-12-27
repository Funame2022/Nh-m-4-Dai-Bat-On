const { truyVan } = require('./db');
const { docJson, taoLoi } = require('./routeGuidance');
const { projectPointToRoute } = require('./routeGeometry');

const HANH_DONG_HOP_LE = ['DA_XEM', 'DUYET', 'TU_CHOI', 'YEU_CAU_GIAI_TRINH'];
const PHAM_VI_HOP_LE = ['DEN_DIEM_DUNG_KE_TIEP', 'DEN_HET_CHUYEN', 'DEN_THOI_DIEM'];
const TRANG_THAI_SU_VU_DONG = ['DA_HET_LECH', 'DA_DONG'];

function queryFn(db) {
  if (db && typeof db.query === 'function') return db.query.bind(db);
  return truyVan;
}

function laIdHopLe(giaTri) {
  if (typeof giaTri !== 'string' && typeof giaTri !== 'number') return false;
  const so = Number(giaTri);
  return Number.isSafeInteger(so) && so >= 1;
}

async function ghiKiemToan(db, {
  actorId,
  actorVaiTro,
  hanhDong,
  entityType,
  entityId,
  truoc = null,
  sau = null,
  lyDo = null,
  ip = null,
}) {
  const query = queryFn(db);
  await query(`
    INSERT INTO nhat_ky_kiem_toan
      (actor_id, actor_vai_tro, hanh_dong, entity_type, entity_id,
       du_lieu_truoc, du_lieu_sau, ly_do, ip)
    VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7::jsonb, $8, $9)
  `, [
    actorId,
    actorVaiTro,
    hanhDong,
    entityType,
    entityId,
    truoc ? JSON.stringify(truoc) : null,
    sau ? JSON.stringify(sau) : null,
    lyDo,
    ip,
  ]);
}

async function chonDiemDungKetThuc(phienBan, viTri, db) {
  const stops = docJson(phienBan?.diem_dung, []);
  if (!Array.isArray(stops) || stops.length === 0) return null;
  const query = queryFn(db);
  let viTriDung = {
    viDo: Number(viTri?.vi_do ?? viTri?.viDo),
    kinhDo: Number(viTri?.kinh_do ?? viTri?.kinhDo),
  };
  try {
    const moiNhat = await query(`
      SELECT vi_do, kinh_do
      FROM vi_tri_xe
      WHERE chuyen_di_id = $1
      ORDER BY id DESC
      LIMIT 1
    `, [phienBan.chuyen_di_id]);
    const row = moiNhat.rows?.[0];
    if (row && Number.isFinite(Number(row.vi_do)) && Number.isFinite(Number(row.kinh_do))) {
      viTriDung = { viDo: Number(row.vi_do), kinhDo: Number(row.kinh_do) };
    }
  } catch (_) {
    // Dùng vị trí lúc gửi yêu cầu nếu chưa đọc được GPS mới nhất.
  }
  let progressTruoc = null;
  if (viTri?.phien_ban_hien_tai_id) {
    try {
      const tienDoKq = await query(`
        SELECT progress_m
        FROM vi_tri_xe
        WHERE chuyen_di_id = $1
          AND phien_ban_tuyen_id = $2
          AND progress_m IS NOT NULL
        ORDER BY id DESC
        LIMIT 1
      `, [phienBan.chuyen_di_id, viTri.phien_ban_hien_tai_id]);
      const value = tienDoKq.rows?.[0]?.progress_m;
      if (value !== null && value !== undefined && Number.isFinite(Number(value))) {
        progressTruoc = Number(value);
      }
    } catch (_) {
      progressTruoc = null;
    }
  }
  const match = projectPointToRoute(
    viTriDung,
    docJson(phienBan?.segments, []),
    progressTruoc === null
      ? {}
      : { previousProgressMeters: progressTruoc },
  );
  const progress = match && !match.vuotRangBuocTienDo
    ? match.progressMeters
    : 0;
  const stop = stops.find((diem) => (
    !Number.isFinite(Number(diem.progressMeters)) ||
    Number(diem.progressMeters) >= progress - 5
  ));
  return stop?.id ?? null;
}

async function xuLyQuyetDinh({
  yeuCauId,
  adminId,
  adminVaiTro = 'QUAN_LY',
  hanhDong,
  phamVi = null,
  hieuLucDen = null,
  lyDo = null,
  idempotencyKey = null,
  ip = null,
  db = truyVan,
}) {
  const query = queryFn(db);
  if (!laIdHopLe(yeuCauId)) throw taoLoi(400, 'Mã yêu cầu không hợp lệ.');
  if (!HANH_DONG_HOP_LE.includes(hanhDong)) {
    throw taoLoi(400, 'Hành động quyết định không hợp lệ.');
  }
  if (idempotencyKey) {
    const daCo = await query(
      'SELECT * FROM quyet_dinh_tuyen WHERE idempotency_key = $1 LIMIT 1',
      [idempotencyKey],
    );
    if (daCo.rows?.[0]) {
      const yeuCau = await query(
        'SELECT * FROM yeu_cau_tuyen_thay_the WHERE id = $1',
        [daCo.rows[0].yeu_cau_id],
      );
      return {
        idempotent: true,
        quyetDinh: daCo.rows[0],
        yeuCau: yeuCau.rows?.[0] ?? null,
      };
    }
  }

  const kqYeuCau = await query(
    'SELECT * FROM yeu_cau_tuyen_thay_the WHERE id = $1 FOR UPDATE',
    [yeuCauId],
  );
  const yeuCau = kqYeuCau.rows?.[0];
  if (!yeuCau) throw taoLoi(404, 'Không tìm thấy yêu cầu tuyến thay thế.');

  if (hanhDong === 'DA_XEM') {
    const kq = await query(`
      INSERT INTO quyet_dinh_tuyen (yeu_cau_id, admin_id, hanh_dong, ly_do, idempotency_key)
      VALUES ($1, $2, 'DA_XEM', $3, $4)
      RETURNING *
    `, [yeuCauId, adminId, lyDo, idempotencyKey]);
    await query(`
      UPDATE canh_bao_van_hanh
      SET trang_thai = 'DA_XEM', da_xem_luc = COALESCE(da_xem_luc, NOW())
      WHERE yeu_cau_id = $1 AND trang_thai IN ('CHO_GUI', 'DA_GUI', 'DA_NHAN')
    `, [yeuCauId]);
    await ghiKiemToan(db, {
      actorId: adminId,
      actorVaiTro: adminVaiTro,
      hanhDong: 'DA_XEM_YEU_CAU_THAY_THE',
      entityType: 'yeu_cau_tuyen_thay_the',
      entityId: Number(yeuCauId),
      sau: { yeuCau, quyetDinh: kq.rows?.[0] },
      lyDo,
      ip,
    });
    return { idempotent: false, quyetDinh: kq.rows?.[0], yeuCau };
  }

  if (yeuCau.trang_thai !== 'CHO_DUYET') {
    throw taoLoi(409, 'Yêu cầu này đã được xử lý hoặc không còn chờ duyệt.');
  }
  if (hanhDong === 'YEU_CAU_GIAI_TRINH') {
    const kq = await query(`
      INSERT INTO quyet_dinh_tuyen (yeu_cau_id, admin_id, hanh_dong, ly_do, idempotency_key)
      VALUES ($1, $2, 'YEU_CAU_GIAI_TRINH', $3, $4)
      RETURNING *
    `, [yeuCauId, adminId, lyDo, idempotencyKey]);
    await query(`
      UPDATE yeu_cau_tuyen_thay_the SET cap_nhat_luc = NOW() WHERE id = $1
    `, [yeuCauId]);
    await query(`
      UPDATE canh_bao_van_hanh
      SET trang_thai = 'DA_GUI', leo_thang_luc = NOW()
      WHERE yeu_cau_id = $1
        AND trang_thai IN ('CHO_GUI', 'DA_GUI', 'DA_NHAN')
    `, [yeuCauId]);
    await ghiKiemToan(db, {
      actorId: adminId,
      actorVaiTro: adminVaiTro,
      hanhDong: 'YEU_CAU_GIAI_TRINH',
      entityType: 'yeu_cau_tuyen_thay_the',
      entityId: Number(yeuCauId),
      truoc: yeuCau,
      sau: { quyetDinh: kq.rows?.[0] },
      lyDo,
      ip,
    });
    return { idempotent: false, quyetDinh: kq.rows?.[0], yeuCau };
  }

  if (hanhDong === 'DUYET') {
    const phamViChon = phamVi || yeuCau.pham_vi_duyet || 'DEN_DIEM_DUNG_KE_TIEP';
    if (!PHAM_VI_HOP_LE.includes(phamViChon)) {
      throw taoLoi(400, 'Phạm vi duyệt không hợp lệ.');
    }
    let den = hieuLucDen || yeuCau.hieu_luc_den || null;
    if (phamViChon === 'DEN_THOI_DIEM') {
      const parsed = den ? new Date(den) : null;
      if (!parsed || Number.isNaN(parsed.getTime()) || parsed.getTime() <= Date.now()) {
        throw taoLoi(400, 'Cần nhập thời điểm hết hiệu lực trong tương lai.');
      }
      den = parsed.toISOString();
    } else {
      den = null;
    }
    const phienBanKq = await query(
      'SELECT * FROM phien_ban_tuyen WHERE id = $1 LIMIT 1',
      [yeuCau.phien_ban_de_xuat_id],
    );
    const phienBan = phienBanKq.rows?.[0];
    if (!phienBan) throw taoLoi(409, 'Không tìm thấy tuyến đường đề xuất để duyệt.');
    const diemDungKetThucId = phamViChon === 'DEN_DIEM_DUNG_KE_TIEP'
      ? await chonDiemDungKetThuc(phienBan, yeuCau, db)
      : null;
    const capNhatPhienBan = await query(`
      UPDATE phien_ban_tuyen
      SET loai = 'THAY_THE_DA_DUYET',
          trang_thai = 'HIEU_LUC',
          pham_vi_duyet = $1,
          diem_dung_ket_thuc_id = $2,
          hieu_luc_tu = NOW(),
          hieu_luc_den = $3,
          tao_boi = $4
      WHERE id = $5
      RETURNING *
    `, [phamViChon, diemDungKetThucId, den, adminId, phienBan.id]);
    await query(`
      UPDATE phien_ban_tuyen
      SET trang_thai = 'HET_HIEU_LUC', hieu_luc_den = COALESCE(hieu_luc_den, NOW())
      WHERE chuyen_di_id = $1 AND trang_thai = 'HIEU_LUC' AND id <> $2
    `, [yeuCau.chuyen_di_id, phienBan.id]);
    const yeuCauKq = await query(`
      UPDATE yeu_cau_tuyen_thay_the
      SET trang_thai = 'DA_DUYET',
          pham_vi_duyet = $1,
          hieu_luc_den = $2,
          cap_nhat_luc = NOW()
      WHERE id = $3
      RETURNING *
    `, [phamViChon, den, yeuCauId]);
    if (yeuCau.su_vu_id) {
      await query(`
        UPDATE su_vu_lech_tuyen
        SET trang_thai = 'DA_DONG',
            muc_do = 'THONG_TIN',
            ket_thuc_luc = COALESCE(ket_thuc_luc, NOW()),
            cap_nhat_luc = NOW(),
            ly_do_dong = 'DA_PHE_DUYET',
            du_lieu = du_lieu || $1::jsonb
        WHERE id = $2
      `, [
        JSON.stringify({
          outcome: 'DA_PHE_DUYET',
          routeVersionId: phienBan.id,
          phamViDuyet: phamViChon,
        }),
        yeuCau.su_vu_id,
      ]);
    }
    await query(`
      UPDATE su_vu_lech_tuyen
      SET trang_thai = 'DA_DONG',
          muc_do = 'THONG_TIN',
          ket_thuc_luc = COALESCE(ket_thuc_luc, NOW()),
          cap_nhat_luc = NOW(),
          ly_do_dong = COALESCE(ly_do_dong, 'DA_PHE_DUYET')
      WHERE chuyen_di_id = $1
        AND loai = 'LECH_TUYEN'
        AND trang_thai::text <> ALL($2::text[])
    `, [yeuCau.chuyen_di_id, TRANG_THAI_SU_VU_DONG]);
    const kq = await query(`
      INSERT INTO quyet_dinh_tuyen
        (yeu_cau_id, admin_id, hanh_dong, pham_vi, hieu_luc_den, ly_do, idempotency_key)
      VALUES ($1, $2, 'DUYET', $3, $4, $5, $6)
      RETURNING *
    `, [yeuCauId, adminId, phamViChon, den, lyDo, idempotencyKey]);
    await ghiKiemToan(db, {
      actorId: adminId,
      actorVaiTro: adminVaiTro,
      hanhDong: 'DUYET_YEU_CAU_THAY_THE',
      entityType: 'yeu_cau_tuyen_thay_the',
      entityId: Number(yeuCauId),
      truoc: yeuCau,
      sau: {
        yeuCau: yeuCauKq.rows?.[0],
        quyetDinh: kq.rows?.[0],
        phienBan: capNhatPhienBan.rows?.[0],
      },
      lyDo,
      ip,
    });
    return {
      idempotent: false,
      quyetDinh: kq.rows?.[0],
      yeuCau: yeuCauKq.rows?.[0],
      phienBan: capNhatPhienBan.rows?.[0],
    };
  }

  const yeuCauKq = await query(`
    UPDATE yeu_cau_tuyen_thay_the
    SET trang_thai = 'TU_CHOI', cap_nhat_luc = NOW()
    WHERE id = $1
    RETURNING *
  `, [yeuCauId]);
  await query(`
    UPDATE phien_ban_tuyen SET trang_thai = 'TU_CHOI'
    WHERE id = $1 AND trang_thai = 'DE_XUAT'
  `, [yeuCau.phien_ban_de_xuat_id]);
  if (yeuCau.su_vu_id) {
    await query(`
      UPDATE su_vu_lech_tuyen
      SET trang_thai = 'TU_CHOI', muc_do = 'CANH_BAO', cap_nhat_luc = NOW(),
          du_lieu = du_lieu || $1::jsonb
      WHERE id = $2
    `, [JSON.stringify({ outcome: 'TU_CHOI' }), yeuCau.su_vu_id]);
  }
  const kq = await query(`
    INSERT INTO quyet_dinh_tuyen
      (yeu_cau_id, admin_id, hanh_dong, ly_do, idempotency_key)
    VALUES ($1, $2, 'TU_CHOI', $3, $4)
    RETURNING *
  `, [yeuCauId, adminId, lyDo, idempotencyKey]);
  await ghiKiemToan(db, {
    actorId: adminId,
    actorVaiTro: adminVaiTro,
    hanhDong: 'TU_CHOI_YEU_CAU_THAY_THE',
    entityType: 'yeu_cau_tuyen_thay_the',
    entityId: Number(yeuCauId),
    truoc: yeuCau,
    sau: { yeuCau: yeuCauKq.rows?.[0], quyetDinh: kq.rows?.[0] },
    lyDo,
    ip,
  });
  return {
    idempotent: false,
    quyetDinh: kq.rows?.[0],
    yeuCau: yeuCauKq.rows?.[0],
  };
}

module.exports = {
  HANH_DONG_HOP_LE,
  PHAM_VI_HOP_LE,
  laIdHopLe,
  ghiKiemToan,
  xuLyQuyetDinh,
};
