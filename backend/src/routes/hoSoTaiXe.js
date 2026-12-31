const express = require('express');
const { randomUUID } = require('node:crypto');
const { trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { guiLoi, guiLoiTuException } = require('../apiErrors');
const {
  MAX_FILE_BYTES,
  MAX_PDF_FILE_BYTES,
  gioiHanFile,
  taoObjectKey,
  taoSignedUploadUrl,
  taoSignedViewUrl,
  xacMinhObject,
  hopLeContentType,
  contentTypeThucTe,
  taiLenObject,
} = require('../staffCredentialStorage');
const {
  DRIVER_DOCUMENT_LABELS,
  REQUIRED_DRIVER_DOCUMENTS,
  danhSachGiayToThieu,
  kiemTraThongTinBatBuoc,
  laNgayIso,
  ngayHienTaiIso,
  tinhHanSuDung,
} = require('../driverDocumentWorkflow');

const router = express.Router();
router.use(xacThuc, choPhep('QUAN_LY'));

router.post(
  '/:id/ho-so-tai-lieu/upload-object',
  express.raw({ type: 'application/octet-stream', limit: '21mb' }),
  async (req, res) => {
    if (!laId(req.params.id)) {
      return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
    }
    const loaiTaiLieu = req.header('x-document-type');
    const contentType = req.header('x-content-type');
    const ext = req.header('x-extension');
    const chuyenDiId = req.header('x-trip-id');
    if (!LOAI_TAI_LIEU.has(loaiTaiLieu)) {
      return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Loại tài liệu không hợp lệ.');
    }
    if (!hopLeContentType(contentType)) {
      return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Định dạng tài liệu không được hỗ trợ.');
    }
    const bytes = req.body;
    if (
      !Buffer.isBuffer(bytes) ||
      bytes.length === 0 ||
      bytes.length > gioiHanFile(contentType) ||
      contentTypeThucTe(bytes) !== contentType
    ) {
      return guiLoi(
        res,
        400,
        'DU_LIEU_KHONG_HOP_LE',
        'Nội dung hoặc dung lượng tài liệu không hợp lệ.',
      );
    }
    if (
      (loaiTaiLieu === 'BIEN_BAN_NONG_DO_CON' && !laId(String(chuyenDiId ?? ''))) ||
      (loaiTaiLieu !== 'BIEN_BAN_NONG_DO_CON' && chuyenDiId)
    ) {
      return guiLoi(
        res,
        400,
        'DU_LIEU_KHONG_HOP_LE',
        'Biên bản nồng độ cồn phải gắn với đúng chuyến; giấy tờ khác không gắn chuyến.',
      );
    }
    try {
      const taiXe = await trongGiaoDich(async (client) => {
        const kq = await client.query(
          'SELECT id FROM tai_xe WHERE id = $1',
          [req.params.id],
        );
        if (!kq.rows[0]) {
          const loi = new Error('Không tìm thấy tài xế.');
          loi.trangThai = 404;
          throw loi;
        }
        if (loaiTaiLieu === 'BIEN_BAN_NONG_DO_CON') {
          const trip = await client.query(`
            SELECT trip.id
            FROM chuyen_di trip
            JOIN tuyen route ON route.id = trip.tuyen_id
            WHERE trip.id = $1
              AND route.tai_xe_id = $2
              AND trip.trang_thai = 'CHUA_CHAY'
          `, [chuyenDiId, kq.rows[0].id]);
          if (!trip.rows[0]) {
            const loi = new Error('Chuyến chưa được gán cho tài xế này hoặc đã bắt đầu.');
            loi.trangThai = 409;
            throw loi;
          }
        }
        return kq.rows[0];
      });
      const objectKey = taoObjectKey(taiXe.id, loaiTaiLieu, ext);
      await taiLenObject(objectKey, bytes, contentType);
      return res.json({ objectKey });
    } catch (e) {
      if (e.maStorage) {
        return guiLoi(res, e.trangThai || 502, e.maStorage, e.message);
      }
      return guiLoiTuException(res, e);
    }
  },
);

router.get('/cau-hinh-han', async (req, res) => {
  try {
    const result = await trongGiaoDich((client) => client.query(`
      SELECT ma_cau_hinh, so_ngay_hieu_luc, moc_ngay,
        nguoi_xac_nhan_id, xac_nhan_luc, cap_nhat_luc
      FROM tai_xe_ho_so_cau_hinh
      ORDER BY ma_cau_hinh
    `));
    return res.json(result.rows);
  } catch (error) {
    return guiLoiTuException(res, error);
  }
});

router.put('/cau-hinh-han', async (req, res) => {
  const { maCauHinh, soNgayHieuLuc, mocNgay, xacNhan } = req.body || {};
  const allowedAnchors = maCauHinh === 'KHOE_NGAY_HIEU_LUC'
    ? new Set(['NGAY_KHAM'])
    : maCauHinh === 'MA_TUY_NGAY_HIEU_LUC'
      ? new Set(['NGAY_LAY_MAU', 'NGAY_KY'])
      : null;
  if (
    !allowedAnchors ||
    !Number.isInteger(soNgayHieuLuc) ||
    soNgayHieuLuc < 1 ||
    soNgayHieuLuc > 3650 ||
    !allowedAnchors.has(mocNgay) ||
    xacNhan !== true
  ) {
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Cấu hình cần loại giấy tờ, mốc ngày và thời hạn hợp lệ; Admin phải xác nhận.',
    );
  }
  try {
    const config = await trongGiaoDich(async (client) => {
      const current = await client.query(
        'SELECT * FROM tai_xe_ho_so_cau_hinh WHERE ma_cau_hinh = $1 FOR UPDATE',
        [maCauHinh],
      );
      const updated = await client.query(`
        INSERT INTO tai_xe_ho_so_cau_hinh
          (ma_cau_hinh, so_ngay_hieu_luc, moc_ngay, nguoi_xac_nhan_id,
           xac_nhan_luc, cap_nhat_luc)
        VALUES ($1, $2, $3, $4, NOW(), NOW())
        ON CONFLICT (ma_cau_hinh) DO UPDATE
        SET so_ngay_hieu_luc = EXCLUDED.so_ngay_hieu_luc,
            moc_ngay = EXCLUDED.moc_ngay,
            nguoi_xac_nhan_id = EXCLUDED.nguoi_xac_nhan_id,
            xac_nhan_luc = NOW(),
            cap_nhat_luc = NOW()
        RETURNING ma_cau_hinh, so_ngay_hieu_luc, moc_ngay,
          nguoi_xac_nhan_id, xac_nhan_luc
      `, [maCauHinh, soNgayHieuLuc, mocNgay, req.nguoiDung.id]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_cau_hinh_lich_su
          (ma_cau_hinh, gia_tri_cu, gia_tri_moi, nguoi_thuc_hien_id)
        VALUES ($1, $2::jsonb, $3::jsonb, $4)
      `, [
        maCauHinh,
        current.rows[0]
          ? JSON.stringify({
            soNgayHieuLuc: current.rows[0].so_ngay_hieu_luc,
            mocNgay: current.rows[0].moc_ngay,
            nguoiXacNhanId: current.rows[0].nguoi_xac_nhan_id,
          })
          : null,
        JSON.stringify({
          soNgayHieuLuc,
          mocNgay,
          nguoiXacNhanId: req.nguoiDung.id,
        }),
        req.nguoiDung.id,
      ]);
      return updated.rows[0];
    });
    return res.json(config);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

const LOAI_TAI_LIEU = new Set([
  'CCCD_TREN',
  'CCCD_DUOI',
  'GPLX_TREN',
  'GPLX_DUOI',
  'KHAM_SUCKHOE',
  'XET_NGHIEM_MA_TUY',
  'BIEN_BAN_NONG_DO_CON',
  'ANH_CHAN_DUNG',
  'NGHIEPVU_VANTAI',
  'HOPDONG',
  'DAO_TAO',
  'SO_CAP_CUU',
]);
const TRUONG_HO_SO = Object.freeze({
  ho_ten: { table: 'nguoi_dung', column: 'ho_ten', max: 120 },
  ma_cccd: { table: 'tai_xe', column: 'ma_cccd', max: 12 },
  ngay_cap_cccd: { table: 'tai_xe', column: 'ngay_cap_cccd', date: true },
  ngay_sinh: { table: 'tai_xe', column: 'ngay_sinh', date: true },
  que_quan: { table: 'tai_xe', column: 'que_quan', max: 500 },
  dia_chi_thuong_tru: { table: 'tai_xe', column: 'dia_chi_thuong_tru', max: 500 },
  han_cccd: { table: 'tai_xe', column: 'han_cccd', date: true },
  so_gplx: { table: 'tai_xe', column: 'so_gplx', max: 50 },
  hang_gplx: { table: 'tai_xe', column: 'hang_gplx', max: 8 },
  ngay_cap_gplx: { table: 'tai_xe', column: 'ngay_cap_gplx', date: true },
  han_gplx: { table: 'tai_xe', column: 'han_gplx', date: true },
  nguoi_lien_he_khan_cap: {
    table: 'tai_xe',
    column: 'nguoi_lien_he_khan_cap',
    max: 120,
  },
  sdt_lien_he_khan_cap: {
    table: 'tai_xe',
    column: 'sdt_lien_he_khan_cap',
    max: 20,
  },
});
const TRUONG_TAI_LIEU = Object.freeze({
  ngay_kham_suc_khoe: { column: 'ngay_cap', types: ['KHAM_SUCKHOE'] },
  han_kham_suc_khoe: { column: 'han_su_dung', types: ['KHAM_SUCKHOE'] },
  ngay_lay_mau: { column: 'ngay_lay_mau', types: ['XET_NGHIEM_MA_TUY'] },
  ngay_ky_xet_nghiem: {
    column: 'ngay_ky',
    types: ['XET_NGHIEM_MA_TUY', 'BIEN_BAN_NONG_DO_CON'],
  },
  han_xet_nghiem: { column: 'han_su_dung', types: ['XET_NGHIEM_MA_TUY'] },
});
const HANG_GPLX = new Set([
  'B', 'C1', 'C', 'D1', 'D2', 'D', 'BE', 'C1E', 'CE', 'D1E', 'D2E', 'DE',
]);

function laId(giaTri) {
  return /^[1-9]\d*$/.test(String(giaTri)) && Number.isSafeInteger(Number(giaTri));
}

function loiTruongHoSo(field, value) {
  const definition = TRUONG_HO_SO[field];
  if (!definition) return 'Có trường dữ liệu không được hỗ trợ.';
  if (typeof value !== 'string' || value.trim() === '') return 'Giá trị không được để trống.';
  if (definition.date && !laNgayIso(value)) return 'Ngày phải đúng định dạng YYYY-MM-DD.';
  if (definition.max && value.length > definition.max) return 'Giá trị vượt quá độ dài cho phép.';
  if (field === 'ma_cccd' && !/^\d{9,12}$/.test(value)) {
    return 'Số CCCD phải có từ 9 đến 12 chữ số.';
  }
  if (field === 'hang_gplx' && !HANG_GPLX.has(value)) return 'Hạng GPLX không hợp lệ.';
  if (
    field === 'sdt_lien_he_khan_cap' &&
    !/^[+0-9 ()-]{7,20}$/.test(value)
  ) {
    return 'Số liên hệ khẩn cấp không hợp lệ.';
  }
  return null;
}

async function docKiemTraHoSo(client, driverId, today) {
  const [profileResult, documentsResult, manualResult] = await Promise.all([
    client.query(`
      SELECT driver.*, account.ho_ten, account.dang_hoat_dong
      FROM tai_xe driver
      JOIN nguoi_dung account ON account.id = driver.nguoi_dung_id
      WHERE driver.id = $1
    `, [driverId]),
    client.query(`
      SELECT document.loai_tai_lieu, document.trang_thai,
        document.han_su_dung, document.da_xoa_luc,
        version.trang_thai_chat_luong
      FROM tai_xe_ho_so_tai_lieu document
      LEFT JOIN tai_xe_ho_so_tai_lieu_phien_ban version
        ON version.id = document.phien_ban_hien_tai_id
      WHERE document.tai_xe_id = $1 AND document.da_xoa_luc IS NULL
    `, [driverId]),
    client.query(`
      SELECT EXISTS (
        SELECT 1
        FROM tai_xe_ho_so_truong_nguon
        WHERE tai_xe_id = $1 AND nguon = 'MANUAL'
      ) AS co_truong_nhap_tay
    `, [driverId]),
  ]);
  const profile = profileResult.rows[0];
  if (!profile) {
    const loi = new Error('Không tìm thấy tài xế.');
    loi.trangThai = 404;
    throw loi;
  }
  const missingFields = kiemTraThongTinBatBuoc(profile);
  const missingDocuments = danhSachGiayToThieu(documentsResult.rows, today);
  return {
    profile,
    missingFields,
    missingDocuments,
    requiresTwoReviews: Boolean(manualResult.rows[0]?.co_truong_nhap_tay),
  };
}

router.get('/:id/ho-so-tai-lieu', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const taiXe = await client.query(
        'SELECT id, trang_thai_ho_so FROM tai_xe WHERE id = $1',
        [req.params.id],
      );
      if (!taiXe.rows[0]) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      const taiLieu = await client.query(`
        SELECT document.id, document.loai_tai_lieu, document.ten_goc,
          document.content_type, document.kich_thuoc, document.so_tai_lieu,
          document.ngay_cap, document.han_su_dung, document.chuyen_di_id,
          document.ngay_lay_mau, document.ngay_ky, document.trang_thai,
          document.ly_do_tu_choi, document.tai_len_luc, document.xac_minh_luc,
          version.phien_ban AS phien_ban_tai_lieu,
          version.trang_thai_chat_luong,
          job.id AS ocr_job_id,
          job.trang_thai AS ocr_trang_thai
        FROM tai_xe_ho_so_tai_lieu document
        LEFT JOIN tai_xe_ho_so_tai_lieu_phien_ban version
          ON version.id = document.phien_ban_hien_tai_id
        LEFT JOIN tai_xe_ho_so_ocr_job job
          ON job.phien_ban_tai_lieu_id = version.id
        WHERE document.tai_xe_id = $1
          AND document.da_xoa_luc IS NULL
        ORDER BY document.loai_tai_lieu
      `, [req.params.id]);
      return {
        trangThaiHoSo: taiXe.rows[0].trang_thai_ho_so,
        taiLieu: taiLieu.rows,
      };
    });

    return res.json(kq);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/yeu-cau-bo-sung', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  const noiDung = typeof req.body?.noiDung === 'string'
    ? req.body.noiDung.trim()
    : '';
  if (noiDung.length < 3 || noiDung.length > 1000) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Nội dung yêu cầu phải từ 3 đến 1000 ký tự.');
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const driver = await client.query(`
        SELECT nguoi_dung_id
        FROM tai_xe
        WHERE id = $1
        FOR UPDATE
      `, [req.params.id]);
      if (!driver.rows[0]?.nguoi_dung_id) {
        const loi = new Error('Không tìm thấy tài khoản tài xế.');
        loi.statusCode = 404;
        loi.code = 'KHONG_TIM_THAY';
        throw loi;
      }
      const notification = await client.query(`
        INSERT INTO thong_bao_nhan_vien (
          nguoi_nhan_id, tuyen_id, loai_su_kien, tieu_de, noi_dung, khoa_chong_trung
        ) VALUES ($1, NULL, 'DRIVER_SUPPLEMENT_REQUEST', $2, $3, $4)
        RETURNING id
      `, [
        driver.rows[0].nguoi_dung_id,
        'Admin yêu cầu bổ sung hồ sơ',
        noiDung,
        `driver-supplement:${req.params.id}:${Date.now()}`,
      ]);
      return notification.rows[0];
    });
    res.json({ ok: true, notificationId: result.id });
  } catch (error) {
    guiLoiTuException(res, error);
  }
});

router.put('/:id/ho-so-truong', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  const fields = req.body?.fields;
  const sourceDocumentId = req.body?.documentId;
  if (
    !fields ||
    typeof fields !== 'object' ||
    Array.isArray(fields) ||
    Object.keys(fields).length === 0 ||
    Object.keys(fields).some((field) => !TRUONG_HO_SO[field])
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Danh sách trường hồ sơ không hợp lệ.');
  }
  if (
    sourceDocumentId != null &&
    (!laId(String(sourceDocumentId)))
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã file nguồn không hợp lệ.');
  }
  for (const [field, input] of Object.entries(fields)) {
    const validation = loiTruongHoSo(field, input?.value);
    if (
      validation ||
      typeof input?.reason !== 'string' ||
      input.reason.trim().length < 3 ||
      input.reason.length > 500
    ) {
      return guiLoi(
        res,
        400,
        'DU_LIEU_KHONG_HOP_LE',
        validation || 'Lý do nhập tay phải có từ 3 đến 500 ký tự.',
      );
    }
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const driver = await client.query(`
        SELECT id, nguoi_dung_id, trang_thai_ho_so
        FROM tai_xe
        WHERE id = $1
        FOR UPDATE
      `, [req.params.id]);
      if (!driver.rows[0]) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      if (sourceDocumentId != null) {
        const source = await client.query(`
          SELECT id FROM tai_xe_ho_so_tai_lieu
          WHERE id = $1 AND tai_xe_id = $2 AND da_xoa_luc IS NULL
        `, [sourceDocumentId, req.params.id]);
        if (!source.rows[0]) {
          const loi = new Error('File gốc không thuộc hồ sơ tài xế này.');
          loi.trangThai = 400;
          throw loi;
        }
      }
      const grouped = new Map();
      for (const [field, input] of Object.entries(fields)) {
        const definition = TRUONG_HO_SO[field];
        const group = grouped.get(definition.table) || [];
        group.push({ column: definition.column, value: input.value.trim() });
        grouped.set(definition.table, group);
        await client.query(`
          INSERT INTO tai_xe_ho_so_truong_nguon
            (tai_xe_id, ten_truong, nguon, source_type,
             is_manual_override, phien_ban_tai_lieu_id,
             ly_do_nhap_tay, fallback_reason, confidence_score,
             cap_nhat_boi_id)
          VALUES ($1, $2, 'MANUAL', 'MANUAL', TRUE, (
            SELECT phien_ban_hien_tai_id
            FROM tai_xe_ho_so_tai_lieu
            WHERE id = $3 AND tai_xe_id = $1
          ), $4, $4, NULL, $5)
          ON CONFLICT (tai_xe_id, ten_truong) DO UPDATE
          SET nguon = 'MANUAL',
              source_type = 'MANUAL',
              is_manual_override = TRUE,
              do_tin_cay = NULL,
              confidence_score = NULL,
              phien_ban_tai_lieu_id = EXCLUDED.phien_ban_tai_lieu_id,
              ly_do_nhap_tay = EXCLUDED.ly_do_nhap_tay,
              fallback_reason = EXCLUDED.fallback_reason,
              cap_nhat_boi_id = EXCLUDED.cap_nhat_boi_id,
              cap_nhat_luc = NOW()
        `, [
          req.params.id,
          field,
          sourceDocumentId ?? null,
          input.reason.trim(),
          req.nguoiDung.id,
        ]);
      }
      for (const [table, updates] of grouped) {
        const isUser = table === 'nguoi_dung';
        const idColumn = isUser ? 'id' : 'id';
        const values = updates.map((entry) => entry.value);
        const setSql = updates.map((entry, index) =>
          `${entry.column} = $${index + 1}`,
        ).join(', ');
        const params = isUser
          ? [...values, driver.rows[0].nguoi_dung_id]
          : [...values, req.params.id];
        await client.query(
          `UPDATE ${table} SET ${setSql} WHERE ${idColumn} = $${params.length}`,
          params,
        );
      }
      await client.query(`
        UPDATE tai_xe
        SET trang_thai_ho_so = CASE
              WHEN trang_thai_ho_so IN ('ACTIVE', 'DAT') THEN 'SUSPENDED'
              ELSE 'DRAFT'
            END,
            ho_so_ly_do = 'Có trường nhập tay cần duyệt độc lập.',
            ho_so_phien_ban = ho_so_phien_ban + 1,
            ho_so_cap_nhat_boi_id = $2,
            ho_so_cap_nhat_luc = NOW(),
            ho_so_can_duyet_hai_cap = TRUE,
            ho_so_gui_duyet_luc = NULL
        WHERE id = $1
      `, [req.params.id, req.nguoiDung.id]);
      await client.query(`
        UPDATE nguoi_dung
        SET dang_hoat_dong = FALSE,
            auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
        WHERE id = $1
      `, [driver.rows[0].nguoi_dung_id]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'SUA_TRUONG', jsonb_build_object('truong', $2), $3)
      `, [req.params.id, Object.keys(fields), req.nguoiDung.id]);
      return { trangThaiHoSo: 'DRAFT', canDuyetHaiCap: true };
    });
    return res.json(result);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/ho-so-tai-lieu/:taiLieuId/truong-manual', async (req, res) => {
  if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
  }
  const fields = req.body?.fields;
  if (
    !fields ||
    typeof fields !== 'object' ||
    Array.isArray(fields) ||
    Object.keys(fields).length === 0 ||
    Object.keys(fields).some((field) => !TRUONG_TAI_LIEU[field])
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Danh sách trường giấy tờ không hợp lệ.');
  }
  for (const [field, input] of Object.entries(fields)) {
    if (
      !laNgayIso(input?.value) ||
      typeof input?.reason !== 'string' ||
      input.reason.trim().length < 3 ||
      input.reason.length > 500
    ) {
      return guiLoi(
        res,
        400,
        'DU_LIEU_KHONG_HOP_LE',
        'Ngày hoặc lý do nhập tay không hợp lệ.',
      );
    }
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const document = await client.query(`
        SELECT document.id, document.loai_tai_lieu, driver.nguoi_dung_id
        FROM tai_xe_ho_so_tai_lieu document
        JOIN tai_xe driver ON driver.id = document.tai_xe_id
        WHERE document.id = $1 AND document.tai_xe_id = $2
          AND document.da_xoa_luc IS NULL
        FOR UPDATE OF document, driver
      `, [req.params.taiLieuId, req.params.id]);
      const current = document.rows[0];
      if (!current) {
        const loi = new Error('Không tìm thấy tài liệu.');
        loi.trangThai = 404;
        throw loi;
      }
      const updates = [];
      for (const [field, input] of Object.entries(fields)) {
        const definition = TRUONG_TAI_LIEU[field];
        if (!definition.types.includes(current.loai_tai_lieu)) {
          const loi = new Error(`Trường ${field} không áp dụng cho loại tài liệu này.`);
          loi.trangThai = 400;
          throw loi;
        }
        updates.push({ field, column: definition.column, input });
      }
      const assignments = updates.map((item, index) =>
        `${item.column} = $${index + 1}`,
      ).join(', ');
      await client.query(
        `UPDATE tai_xe_ho_so_tai_lieu
         SET ${assignments},
             han_su_dung_nguon = CASE
               WHEN $${updates.length + 1} THEN 'IN_DOCUMENT'
               ELSE han_su_dung_nguon
             END,
             cau_hinh_han_su_dung = CASE
               WHEN $${updates.length + 1} THEN NULL
               ELSE cau_hinh_han_su_dung
             END,
             cap_nhat_luc = NOW()
         WHERE id = $${updates.length + 2}`,
        [
          ...updates.map((item) => item.input.value),
          updates.some((item) => item.column === 'han_su_dung'),
          req.params.taiLieuId,
        ],
      );
      for (const update of updates) {
        await client.query(`
          INSERT INTO tai_xe_ho_so_truong_nguon
            (tai_xe_id, ten_truong, nguon, source_type,
             is_manual_override, phien_ban_tai_lieu_id,
             ly_do_nhap_tay, fallback_reason, confidence_score,
             cap_nhat_boi_id)
          VALUES ($1, $2, 'MANUAL', 'MANUAL', TRUE, (
            SELECT phien_ban_hien_tai_id
            FROM tai_xe_ho_so_tai_lieu WHERE id = $3
          ), $4, $4, NULL, $5)
          ON CONFLICT (tai_xe_id, ten_truong) DO UPDATE
          SET nguon = 'MANUAL',
              source_type = 'MANUAL',
              is_manual_override = TRUE,
              do_tin_cay = NULL,
              confidence_score = NULL,
              phien_ban_tai_lieu_id = EXCLUDED.phien_ban_tai_lieu_id,
              ly_do_nhap_tay = EXCLUDED.ly_do_nhap_tay,
              fallback_reason = EXCLUDED.fallback_reason,
              cap_nhat_boi_id = EXCLUDED.cap_nhat_boi_id,
              cap_nhat_luc = NOW()
        `, [
          req.params.id,
          update.field,
          req.params.taiLieuId,
          update.input.reason.trim(),
          req.nguoiDung.id,
        ]);
      }
      await client.query(`
        UPDATE tai_xe
        SET trang_thai_ho_so = CASE
              WHEN trang_thai_ho_so IN ('ACTIVE', 'DAT') THEN 'SUSPENDED'
              ELSE 'DRAFT'
            END,
            ho_so_ly_do = 'Có ngày giấy tờ nhập tay cần duyệt độc lập.',
            ho_so_phien_ban = ho_so_phien_ban + 1,
            ho_so_cap_nhat_boi_id = $2,
            ho_so_cap_nhat_luc = NOW(),
            ho_so_can_duyet_hai_cap = TRUE,
            ho_so_gui_duyet_luc = NULL
        WHERE id = $1
      `, [req.params.id, req.nguoiDung.id]);
      await client.query(`
        UPDATE nguoi_dung
        SET dang_hoat_dong = FALSE,
            auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
        WHERE id = $1
      `, [current.nguoi_dung_id]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'SUA_TRUONG', jsonb_build_object(
          'taiLieuId', $2, 'truong', $3
        ), $4)
      `, [req.params.id, req.params.taiLieuId, updates.map((item) => item.field), req.nguoiDung.id]);
      return { trangThaiHoSo: 'DRAFT', canDuyetHaiCap: true };
    });
    return res.json(result);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/gui-duyet-ho-so', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const driver = await client.query(
        'SELECT id FROM tai_xe WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!driver.rows[0]) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      const check = await docKiemTraHoSo(
        client,
        req.params.id,
        ngayHienTaiIso(),
      );
      const missingFields = [...check.missingFields];
      if (
        check.profile.trang_thai_gplx !== 'DAT' ||
        !check.profile.han_gplx ||
        String(check.profile.han_gplx).slice(0, 10) < ngayHienTaiIso()
      ) {
        missingFields.push('GPLX đã được xác minh và còn hạn');
      }
      if (check.profile.han_cccd &&
          String(check.profile.han_cccd).slice(0, 10) < ngayHienTaiIso()) {
        missingFields.push('CCCD còn hạn');
      }
      if (check.missingDocuments.length > 0 || missingFields.length > 0) {
        const loi = new Error('Hồ sơ còn thiếu hoặc có giấy tờ không hợp lệ.');
        loi.trangThai = 409;
        loi.chiTiet = {
          truongThieu: [...new Set(missingFields)],
          giayToThieu: check.missingDocuments.map(
            (type) => DRIVER_DOCUMENT_LABELS[type] || type,
          ),
        };
        throw loi;
      }
      await client.query(`
        UPDATE tai_xe
        SET trang_thai_ho_so = 'PENDING_REVIEW',
            ho_so_gui_duyet_luc = NOW(),
            ho_so_ly_do = NULL,
            ho_so_can_duyet_hai_cap = $2
        WHERE id = $1
      `, [req.params.id, check.requiresTwoReviews]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'GUI_DUYET', jsonb_build_object(
          'phienBan', $2, 'canDuyetHaiCap', $3
        ), $4)
      `, [
        req.params.id,
        check.profile.ho_so_phien_ban,
        check.requiresTwoReviews,
        req.nguoiDung.id,
      ]);
      return {
        trangThaiHoSo: 'PENDING_REVIEW',
        canDuyetHaiCap: check.requiresTwoReviews,
      };
    });
    return res.status(202).json(result);
  } catch (e) {
    if (e.chiTiet) {
      return res.status(e.trangThai || 409).json({
        loi: e.message,
        maLoi: 'HO_SO_CHUA_DU_DIEU_KIEN',
        chiTiet: e.chiTiet,
      });
    }
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/duyet-ho-so', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  const { quyetDinh, lyDo } = req.body || {};
  if (
    !['DUYET', 'TRA_BO_SUNG'].includes(quyetDinh) ||
    (quyetDinh === 'TRA_BO_SUNG' &&
      (typeof lyDo !== 'string' || lyDo.trim().length < 10 || lyDo.length > 1000))
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Quyết định hoặc lý do không hợp lệ.');
  }
  try {
    const result = await trongGiaoDich(async (client) => {
      const driver = await client.query(`
        SELECT id, nguoi_dung_id, trang_thai_ho_so, ho_so_phien_ban,
          ho_so_tao_boi_id, ho_so_cap_nhat_boi_id, ho_so_can_duyet_hai_cap
        FROM tai_xe
        WHERE id = $1
        FOR UPDATE
      `, [req.params.id]);
      const profile = driver.rows[0];
      if (!profile) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      if (profile.trang_thai_ho_so !== 'PENDING_REVIEW') {
        const loi = new Error('Hồ sơ chưa ở trạng thái chờ duyệt.');
        loi.trangThai = 409;
        throw loi;
      }
      if (
        Number(profile.ho_so_tao_boi_id) === Number(req.nguoiDung.id) ||
        Number(profile.ho_so_cap_nhat_boi_id) === Number(req.nguoiDung.id)
      ) {
        const loi = new Error('Người tạo hoặc sửa hồ sơ không được tự duyệt.');
        loi.trangThai = 403;
        throw loi;
      }
      const reviews = await client.query(`
        SELECT cap_duyet, quyet_dinh, nguoi_duyet_id
        FROM tai_xe_ho_so_duyet
        WHERE tai_xe_id = $1 AND phien_ban_ho_so = $2
        ORDER BY cap_duyet
      `, [req.params.id, profile.ho_so_phien_ban]);
      const stageOne = reviews.rows.find((review) => Number(review.cap_duyet) === 1);
      let stage;
      if (!stageOne) stage = 1;
      else if (
        stageOne.quyet_dinh === 'DUYET' &&
        profile.ho_so_can_duyet_hai_cap &&
        !reviews.rows.some((review) => Number(review.cap_duyet) === 2)
      ) {
        stage = 2;
        if (Number(stageOne.nguoi_duyet_id) === Number(req.nguoiDung.id)) {
          const loi = new Error('Lượt duyệt thứ hai phải do Admin độc lập thực hiện.');
          loi.trangThai = 403;
          throw loi;
        }
      } else {
        const loi = new Error('Hồ sơ đã có quyết định ở bước duyệt hiện tại.');
        loi.trangThai = 409;
        throw loi;
      }
      if (quyetDinh === 'DUYET') {
        const check = await docKiemTraHoSo(
          client,
          req.params.id,
          ngayHienTaiIso(),
        );
        const today = ngayHienTaiIso();
        const missingFields = [...check.missingFields];
        if (
          check.profile.trang_thai_gplx !== 'DAT' ||
          !check.profile.han_gplx ||
          String(check.profile.han_gplx).slice(0, 10) < today
        ) {
          missingFields.push('GPLX đã xác minh và còn hạn');
        }
        if (
          !check.profile.han_cccd ||
          String(check.profile.han_cccd).slice(0, 10) < today
        ) {
          missingFields.push('CCCD còn hạn');
        }
        const missingDocuments = check.missingDocuments;
        if (missingFields.length || missingDocuments.length) {
          const loi = new Error('Hồ sơ không còn đủ điều kiện duyệt.');
          loi.trangThai = 409;
          loi.chiTiet = {
            truongThieu: [...new Set(missingFields)],
            giayToThieu: missingDocuments.map(
              (type) => DRIVER_DOCUMENT_LABELS[type] || type,
            ),
          };
          throw loi;
        }
      }
      await client.query(`
        INSERT INTO tai_xe_ho_so_duyet
          (tai_xe_id, phien_ban_ho_so, cap_duyet, quyet_dinh,
           nguoi_duyet_id, ly_do)
        VALUES ($1, $2, $3, $4, $5, $6)
      `, [
        req.params.id,
        profile.ho_so_phien_ban,
        stage,
        quyetDinh,
        req.nguoiDung.id,
        quyetDinh === 'TRA_BO_SUNG' ? lyDo.trim() : null,
      ]);
      if (quyetDinh === 'TRA_BO_SUNG') {
        await client.query(`
          UPDATE tai_xe
          SET trang_thai_ho_so = 'DRAFT',
              ho_so_ly_do = $2,
              ho_so_phien_ban = ho_so_phien_ban + 1,
              ho_so_cap_nhat_boi_id = $3,
              ho_so_cap_nhat_luc = NOW(),
              ho_so_gui_duyet_luc = NULL
          WHERE id = $1
        `, [req.params.id, lyDo.trim(), req.nguoiDung.id]);
        await client.query(`
          INSERT INTO tai_xe_ho_so_audit
            (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
          VALUES ($1, 'TRA_BO_SUNG', jsonb_build_object('capDuyet', $2), $3)
        `, [req.params.id, stage, req.nguoiDung.id]);
        return { trangThaiHoSo: 'DRAFT', capDuyet: stage };
      }
      if (stage === 1 && profile.ho_so_can_duyet_hai_cap) {
        await client.query(`
          INSERT INTO tai_xe_ho_so_audit
            (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
          VALUES ($1, 'DUYET', jsonb_build_object('capDuyet', 1), $2)
        `, [req.params.id, req.nguoiDung.id]);
        return { trangThaiHoSo: 'PENDING_REVIEW', capDuyet: 1 };
      }
      await client.query(`
        UPDATE tai_xe
        SET trang_thai_ho_so = 'ACTIVE',
            ho_so_xac_minh_luc = NOW(),
            ho_so_xac_minh_boi_id = $2,
            ho_so_ly_do = NULL
        WHERE id = $1
      `, [req.params.id, req.nguoiDung.id]);
      await client.query(`
        UPDATE nguoi_dung
        SET dang_hoat_dong = TRUE, auth_version = auth_version + 1
        WHERE id = $1
      `, [profile.nguoi_dung_id]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'KICH_HOAT', jsonb_build_object('capDuyet', $2), $3)
      `, [req.params.id, stage, req.nguoiDung.id]);
      return { trangThaiHoSo: 'ACTIVE', capDuyet: stage };
    });
    return res.json(result);
  } catch (e) {
    if (e.chiTiet) {
      return res.status(e.trangThai || 409).json({
        loi: e.message,
        maLoi: 'HO_SO_CHUA_DU_DIEU_KIEN',
        chiTiet: e.chiTiet,
      });
    }
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/ho-so-tai-lieu/upload-url', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  const {
    loaiTaiLieu, contentType, kichThuoc, tenGoc, ext, chuyenDiId,
  } = req.body || {};
  if (!LOAI_TAI_LIEU.has(loaiTaiLieu)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Loại tài liệu không hợp lệ.');
  }
  if (
    (loaiTaiLieu === 'BIEN_BAN_NONG_DO_CON' && !laId(String(chuyenDiId ?? ''))) ||
    (loaiTaiLieu !== 'BIEN_BAN_NONG_DO_CON' && chuyenDiId != null)
  ) {
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Biên bản nồng độ cồn phải gắn với đúng chuyến; giấy tờ khác không gắn chuyến.',
    );
  }
  if (!hopLeContentType(contentType)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Định dạng tài liệu không được hỗ trợ.');
  }
  if (
    !Number.isInteger(kichThuoc) ||
    kichThuoc <= 0 ||
    kichThuoc > gioiHanFile(contentType)
  ) {
    const gioiHan = contentType === 'application/pdf' ? MAX_PDF_FILE_BYTES : MAX_FILE_BYTES;
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      `Dung lượng file vượt quá giới hạn ${Math.round(gioiHan / 1024 / 1024)} MB.`,
    );
  }
  if (typeof tenGoc !== 'string' || tenGoc.length > 255) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Tên file gốc không hợp lệ.');
  }
  try {
    const taiXe = await trongGiaoDich(async (client) => {
      const kq = await client.query(
        'SELECT id FROM tai_xe WHERE id = $1',
        [req.params.id],
      );
      if (!kq.rows[0]) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      if (loaiTaiLieu === 'BIEN_BAN_NONG_DO_CON') {
        const trip = await client.query(`
          SELECT trip.id
          FROM chuyen_di trip
          JOIN tuyen route ON route.id = trip.tuyen_id
          WHERE trip.id = $1
            AND route.tai_xe_id = $2
            AND trip.trang_thai = 'CHUA_CHAY'
        `, [chuyenDiId, kq.rows[0].id]);
        if (!trip.rows[0]) {
          const loi = new Error('Chuyến chưa được gán cho tài xế này hoặc đã bắt đầu.');
          loi.trangThai = 409;
          throw loi;
        }
      }
      return kq.rows[0];
    });
    const objectKey = taoObjectKey(taiXe.id, loaiTaiLieu, ext);
    const signed = await taoSignedUploadUrl(objectKey);
    return res.json({
      objectKey,
      signed,
    });
  } catch (e) {
    if (e.maStorage) {
      return guiLoi(res, e.trangThai || 502, e.maStorage, e.message);
    }
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/ho-so-tai-lieu', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  const {
    loaiTaiLieu,
    objectKey,
    tenGoc,
    contentType,
    kichThuoc,
    soTaiLieu,
    ngayCap,
    hanSuDung,
    ngayLayMau,
    ngayKy,
    chuyenDiId,
    xacNhanHanTheoCauHinh = false,
  } = req.body || {};
  if (!LOAI_TAI_LIEU.has(loaiTaiLieu) || !hopLeContentType(contentType)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Thông tin tài liệu không hợp lệ.');
  }
  if (
    (loaiTaiLieu === 'BIEN_BAN_NONG_DO_CON' && !laId(String(chuyenDiId ?? ''))) ||
    (loaiTaiLieu !== 'BIEN_BAN_NONG_DO_CON' && chuyenDiId != null)
  ) {
    return guiLoi(
      res,
      400,
      'DU_LIEU_KHONG_HOP_LE',
      'Biên bản nồng độ cồn phải gắn với đúng chuyến; giấy tờ khác không gắn chuyến.',
    );
  }
  if (
    typeof objectKey !== 'string' ||
    !new RegExp(
      `^staff-documents/${req.params.id}/${loaiTaiLieu}/[0-9a-f-]{36}(?:\\.[a-z0-9]{1,10})?$`,
      'i',
    ).test(objectKey)
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Object key không thuộc tài liệu này.');
  }
  if (tenGoc != null && (typeof tenGoc !== 'string' || tenGoc.length > 255)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Tên file gốc không hợp lệ.');
  }
  if (
    [ngayCap, hanSuDung, ngayLayMau, ngayKy].some(
      (ngay) => ngay != null && ngay !== '' && !laNgayIso(ngay),
    ) ||
    typeof xacNhanHanTheoCauHinh !== 'boolean'
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Ngày hoặc xác nhận hạn dùng không hợp lệ.');
  }
  if (
    !Number.isInteger(kichThuoc) ||
    kichThuoc <= 0 ||
    kichThuoc > gioiHanFile(contentType)
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Dung lượng file không hợp lệ.');
  }
  let fileDaXacMinh;
  try {
    fileDaXacMinh = await xacMinhObject(objectKey, contentType, kichThuoc);
  } catch (e) {
    if (e.maStorage) return guiLoi(res, e.trangThai || 502, e.maStorage, e.message);
    return guiLoiTuException(res, e);
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const taiXe = await client.query(
        'SELECT id FROM tai_xe WHERE id = $1 FOR UPDATE',
        [req.params.id],
      );
      if (!taiXe.rows[0]) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      const configCode = loaiTaiLieu === 'KHAM_SUCKHOE'
        ? 'KHOE_NGAY_HIEU_LUC'
        : loaiTaiLieu === 'XET_NGHIEM_MA_TUY'
          ? 'MA_TUY_NGAY_HIEU_LUC'
          : null;
      let config = null;
      if (configCode) {
        const configResult = await client.query(
          'SELECT * FROM tai_xe_ho_so_cau_hinh WHERE ma_cau_hinh = $1',
          [configCode],
        );
        config = configResult.rows[0] || null;
      }
      const expiry = tinhHanSuDung({
        loaiTaiLieu,
        hanSuDung: hanSuDung || null,
        ngayCap: ngayCap || null,
        ngayLayMau: ngayLayMau || null,
        ngayKy: ngayKy || null,
        xacNhanHanTheoCauHinh,
        cauHinh: config,
      });
      if (expiry.loi) {
        const loi = new Error(expiry.loi);
        loi.trangThai = 409;
        throw loi;
      }
      const existing = await client.query(
        `SELECT id, duong_dan_luu_tru
         FROM tai_xe_ho_so_tai_lieu
         WHERE tai_xe_id = $1 AND loai_tai_lieu = $2
           AND chuyen_di_id IS NOT DISTINCT FROM $3
         FOR UPDATE`,
        [req.params.id, loaiTaiLieu, chuyenDiId ?? null],
      );
      let taiLieu;
      if (existing.rows[0]) {
        const oldPath = existing.rows[0].duong_dan_luu_tru;
        taiLieu = await client.query(`
          UPDATE tai_xe_ho_so_tai_lieu
          SET ten_goc = $1, duong_dan_luu_tru = $2, content_type = $3, kich_thuoc = $4,
              so_tai_lieu = $5, ngay_cap = $6, han_su_dung = $7,
              ngay_lay_mau = $8, ngay_ky = $9, han_su_dung_nguon = $10,
              cau_hinh_han_su_dung = $11::jsonb,
              chuyen_di_id = $12,
              trang_thai = 'CHO_XAC_MINH', ly_do_tu_choi = NULL,
              nguoi_tai_len_id = $13, tai_len_luc = NOW(), nguoi_xac_minh_id = NULL,
              xac_minh_luc = NULL, da_xoa_luc = NULL, cap_nhat_luc = NOW()
          WHERE id = $14
          RETURNING *
        `, [
          tenGoc || null,
          objectKey,
          contentType,
          kichThuoc,
          soTaiLieu || null,
          ngayCap || null,
          expiry.hanSuDung,
          ngayLayMau || null,
          ngayKy || null,
          expiry.nguon,
          expiry.cauHinh ? JSON.stringify(expiry.cauHinh) : null,
          chuyenDiId ?? null,
          req.nguoiDung.id,
          existing.rows[0].id,
        ]);
        await client.query(`
          INSERT INTO tai_xe_ho_so_tai_lieu_lich_su
            (tai_lieu_id, tai_xe_id, loai_tai_lieu, hanh_dong, duong_dan_cu,
             duong_dan_moi, nguoi_thuc_hien_id, ghi_chu)
          VALUES ($1, $2, $3, 'THAY_THE', $4, $5, $6, 'Thay tài liệu bằng phiên bản mới')
        `, [
          existing.rows[0].id,
          req.params.id,
          loaiTaiLieu,
          oldPath,
          objectKey,
          req.nguoiDung.id,
        ]);
      } else {
        taiLieu = await client.query(`
          INSERT INTO tai_xe_ho_so_tai_lieu
            (tai_xe_id, loai_tai_lieu, ten_goc, duong_dan_luu_tru, content_type,
             kich_thuoc, so_tai_lieu, ngay_cap, han_su_dung, ngay_lay_mau,
             ngay_ky, han_su_dung_nguon, cau_hinh_han_su_dung, chuyen_di_id,
             nguoi_tai_len_id)
          VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13::jsonb, $14, $15)
          RETURNING *
        `, [
          req.params.id,
          loaiTaiLieu,
          tenGoc || null,
          objectKey,
          contentType,
          kichThuoc,
          soTaiLieu || null,
          ngayCap || null,
          expiry.hanSuDung,
          ngayLayMau || null,
          ngayKy || null,
          expiry.nguon,
          expiry.cauHinh ? JSON.stringify(expiry.cauHinh) : null,
          chuyenDiId ?? null,
          req.nguoiDung.id,
        ]);
        await client.query(`
          INSERT INTO tai_xe_ho_so_tai_lieu_lich_su
            (tai_lieu_id, tai_xe_id, loai_tai_lieu, hanh_dong, duong_dan_moi,
             nguoi_thuc_hien_id, ghi_chu)
          VALUES ($1, $2, $3, 'TAI_LEN', $4, $5, 'Tải tài liệu mới')
        `, [
          taiLieu.rows[0].id,
          req.params.id,
          loaiTaiLieu,
          objectKey,
          req.nguoiDung.id,
        ]);
      }
      const phienBan = await client.query(`
        INSERT INTO tai_xe_ho_so_tai_lieu_phien_ban
          (tai_lieu_id, tai_xe_id, phien_ban, object_key, content_type,
           kich_thuoc, sha256, nguoi_tai_len_id)
        SELECT $1, $2, COALESCE(MAX(phien_ban), 0) + 1, $3, $4, $5, $6, $7
        FROM tai_xe_ho_so_tai_lieu_phien_ban
        WHERE tai_lieu_id = $1
        RETURNING id, phien_ban
      `, [
        taiLieu.rows[0].id,
        req.params.id,
        objectKey,
        contentType,
        fileDaXacMinh.kichThuoc,
        fileDaXacMinh.sha256,
        req.nguoiDung.id,
      ]);
      await client.query(`
        UPDATE tai_xe_ho_so_tai_lieu
        SET phien_ban_hien_tai_id = $1
        WHERE id = $2
      `, [phienBan.rows[0].id, taiLieu.rows[0].id]);
      await client.query(
        `UPDATE tai_xe
         SET trang_thai_ho_so = CASE
               WHEN trang_thai_ho_so = 'DRAFT' THEN 'DRAFT'
               ELSE 'SUSPENDED'
             END,
             ho_so_ly_do = 'Tài liệu mới cần kiểm tra và duyệt lại.',
             ho_so_phien_ban = ho_so_phien_ban + 1,
             ho_so_cap_nhat_boi_id = $2,
             ho_so_cap_nhat_luc = NOW(),
             ho_so_can_duyet_hai_cap = FALSE,
             ho_so_gui_duyet_luc = NULL
         WHERE id = $1`,
        [req.params.id, req.nguoiDung.id],
      );
      await client.query(`
        UPDATE nguoi_dung
        SET dang_hoat_dong = FALSE, auth_version = auth_version + 1
        WHERE id = (SELECT nguoi_dung_id FROM tai_xe WHERE id = $1)
          AND dang_hoat_dong = TRUE
      `, [req.params.id]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'SUA_TRUONG', jsonb_build_object(
          'loaiTaiLieu', $2, 'phienBan', $3
        ), $4)
      `, [req.params.id, loaiTaiLieu, phienBan.rows[0].phien_ban, req.nguoiDung.id]);
      const safeRow = { ...taiLieu.rows[0] };
      delete safeRow.duong_dan_luu_tru;
      return safeRow;
    });
    return res.status(201).json(kq);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/ho-so-tai-lieu/:taiLieuId/ocr', async (req, res) => {
  if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
  }
  try {
    const job = await trongGiaoDich(async (client) => {
      const taiLieu = await client.query(`
        SELECT document.id, document.phien_ban_hien_tai_id,
          document.loai_tai_lieu
        FROM tai_xe_ho_so_tai_lieu document
        WHERE document.id = $1
          AND document.tai_xe_id = $2
          AND document.da_xoa_luc IS NULL
          AND document.phien_ban_hien_tai_id IS NOT NULL
        FOR UPDATE
      `, [req.params.taiLieuId, req.params.id]);
      if (!taiLieu.rows[0]) {
        const loi = new Error('Không tìm thấy phiên bản tài liệu cần OCR.');
        loi.trangThai = 404;
        throw loi;
      }
      const queued = await client.query(`
        INSERT INTO tai_xe_ho_so_ocr_job
          (id, tai_xe_id, tai_lieu_id, phien_ban_tai_lieu_id, tao_boi_id)
        VALUES ($1, $2, $3, $4, $5)
        ON CONFLICT (phien_ban_tai_lieu_id) DO UPDATE
        SET trang_thai = CASE
              WHEN tai_xe_ho_so_ocr_job.trang_thai = 'FAILED' THEN 'QUEUED'
              ELSE tai_xe_ho_so_ocr_job.trang_thai
            END,
            so_lan_thu = CASE
              WHEN tai_xe_ho_so_ocr_job.trang_thai = 'FAILED' THEN 0
              ELSE tai_xe_ho_so_ocr_job.so_lan_thu
            END,
            ma_loi = CASE
              WHEN tai_xe_ho_so_ocr_job.trang_thai = 'FAILED' THEN NULL
              ELSE tai_xe_ho_so_ocr_job.ma_loi
            END,
            worker_id = NULL,
            worker_lease_until = NULL,
            cap_nhat_luc = NOW()
        RETURNING id, trang_thai
      `, [
        randomUUID(),
        req.params.id,
        taiLieu.rows[0].id,
        taiLieu.rows[0].phien_ban_hien_tai_id,
        req.nguoiDung.id,
      ]);
      return queued.rows[0];
    });
    return res.status(202).json(job);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.get('/:id/ho-so-tai-lieu/ocr-jobs/:jobId', async (req, res) => {
  if (!laId(req.params.id) || !/^[0-9a-f-]{36}$/i.test(req.params.jobId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã job OCR không hợp lệ.');
  }
  try {
    const result = await trongGiaoDich((client) => client.query(`
      SELECT id, trang_thai, so_lan_thu, ket_qua_chat_luong,
        ket_qua_truong, ma_loi, tao_luc, bat_dau_luc, hoan_tat_luc
      FROM tai_xe_ho_so_ocr_job
      WHERE id = $1 AND tai_xe_id = $2
    `, [req.params.jobId, req.params.id]));
    if (!result.rows[0]) {
      return guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy job OCR.');
    }
    return res.json(result.rows[0]);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/ocr-jobs/:jobId/xac-nhan', async (req, res) => {
  if (!laId(req.params.id) || !/^[0-9a-f-]{36}$/i.test(req.params.jobId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã job OCR không hợp lệ.');
  }
  const fields = req.body?.fields;
  if (
    !Array.isArray(fields) ||
    fields.length === 0 ||
    fields.length > 32 ||
    fields.some((field) => typeof field !== 'string') ||
    new Set(fields).size !== fields.length
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Danh sách trường OCR không hợp lệ.');
  }
  const ocrDocumentFields = {
    ngay_kham_suc_khoe: { column: 'ngay_cap', type: 'KHAM_SUCKHOE' },
    han_kham_suc_khoe: { column: 'han_su_dung', type: 'KHAM_SUCKHOE' },
    ngay_lay_mau: { column: 'ngay_lay_mau', type: 'XET_NGHIEM_MA_TUY' },
    ngay_ky_xet_nghiem: { column: 'ngay_ky', types: [
      'XET_NGHIEM_MA_TUY',
      'BIEN_BAN_NONG_DO_CON',
    ] },
    han_xet_nghiem: { column: 'han_su_dung', type: 'XET_NGHIEM_MA_TUY' },
  };
  try {
    const result = await trongGiaoDich(async (client) => {
      const jobResult = await client.query(`
        SELECT job.id, job.tai_xe_id, job.tai_lieu_id,
          job.phien_ban_tai_lieu_id, job.trang_thai, job.ket_qua_truong,
          document.loai_tai_lieu, driver.nguoi_dung_id,
          driver.trang_thai_ho_so
        FROM tai_xe_ho_so_ocr_job job
        JOIN tai_xe_ho_so_tai_lieu document ON document.id = job.tai_lieu_id
        JOIN tai_xe driver ON driver.id = job.tai_xe_id
        WHERE job.id = $1 AND job.tai_xe_id = $2
        FOR UPDATE OF job, driver
      `, [req.params.jobId, req.params.id]);
      const job = jobResult.rows[0];
      if (!job) {
        const loi = new Error('Không tìm thấy job OCR.');
        loi.trangThai = 404;
        throw loi;
      }
      if (!['READY_FOR_REVIEW', 'NEEDS_MANUAL_INPUT'].includes(job.trang_thai)) {
        const loi = new Error('Job OCR chưa có kết quả cần xác nhận.');
        loi.trangThai = 409;
        throw loi;
      }
      const ocrFields = job.ket_qua_truong || {};
      const profileUpdates = new Map();
      const documentUpdates = [];
      for (const field of fields) {
        const candidate = ocrFields[field];
        if (
          candidate?.status !== 'OCR_REVIEW_REQUIRED' ||
          typeof candidate.value !== 'string'
        ) {
          const loi = new Error(`Trường ${field} không có kết quả OCR đạt ngưỡng để xác nhận.`);
          loi.trangThai = 400;
          throw loi;
        }
        const value = candidate.value;
        if (TRUONG_HO_SO[field]) {
          const validation = loiTruongHoSo(field, value);
          if (validation) {
            const loi = new Error(`Kết quả OCR ${field} cần kiểm tra thủ công: ${validation}`);
            loi.trangThai = 409;
            throw loi;
          }
          const definition = TRUONG_HO_SO[field];
          const entries = profileUpdates.get(definition.table) || [];
          entries.push({ field, column: definition.column, value, confidence: candidate.confidence });
          profileUpdates.set(definition.table, entries);
        } else {
          const definition = ocrDocumentFields[field];
          if (
            !definition ||
            (definition.type && definition.type !== job.loai_tai_lieu) ||
            (definition.types && !definition.types.includes(job.loai_tai_lieu)) ||
            !laNgayIso(value)
          ) {
            const loi = new Error(`Trường OCR ${field} không áp dụng cho tài liệu này.`);
            loi.trangThai = 400;
            throw loi;
          }
          documentUpdates.push({
            field,
            column: definition.column,
            value,
            confidence: candidate.confidence,
          });
        }
      }
      for (const [table, updates] of profileUpdates) {
        const parameters = updates.map((entry) => entry.value);
        const assignments = updates.map((entry, index) =>
          `${entry.column} = $${index + 1}`,
        ).join(', ');
        const id = table === 'nguoi_dung' ? job.nguoi_dung_id : job.tai_xe_id;
        await client.query(
          `UPDATE ${table} SET ${assignments} WHERE id = $${parameters.length + 1}`,
          [...parameters, id],
        );
        for (const update of updates) {
          await client.query(`
            INSERT INTO tai_xe_ho_so_truong_nguon
              (tai_xe_id, ten_truong, nguon, source_type,
               is_manual_override, do_tin_cay, confidence_score,
               phien_ban_tai_lieu_id, cap_nhat_boi_id)
            VALUES ($1, $2, 'OCR', 'OCR', FALSE, $3, $3, $4, $5)
            ON CONFLICT (tai_xe_id, ten_truong) DO UPDATE
            SET nguon = 'OCR',
                source_type = 'OCR',
                is_manual_override = FALSE,
                do_tin_cay = EXCLUDED.do_tin_cay,
                confidence_score = EXCLUDED.confidence_score,
                phien_ban_tai_lieu_id = EXCLUDED.phien_ban_tai_lieu_id,
                ly_do_nhap_tay = NULL,
                cap_nhat_boi_id = EXCLUDED.cap_nhat_boi_id,
                cap_nhat_luc = NOW()
          `, [
            req.params.id,
            update.field,
            update.confidence,
            job.phien_ban_tai_lieu_id,
            req.nguoiDung.id,
          ]);
        }
      }
      for (const update of documentUpdates) {
        const column = update.column;
        const isExpiry = column === 'han_su_dung';
        await client.query(
          `UPDATE tai_xe_ho_so_tai_lieu
           SET ${column} = $1,
               han_su_dung_nguon = CASE WHEN $2 THEN 'IN_DOCUMENT' ELSE han_su_dung_nguon END,
               cau_hinh_han_su_dung = CASE WHEN $2 THEN NULL ELSE cau_hinh_han_su_dung END,
               cap_nhat_luc = NOW()
           WHERE id = $3 AND tai_xe_id = $4`,
          [update.value, isExpiry, job.tai_lieu_id, req.params.id],
        );
        await client.query(`
          INSERT INTO tai_xe_ho_so_truong_nguon
            (tai_xe_id, ten_truong, nguon, source_type,
             is_manual_override, do_tin_cay, confidence_score,
             phien_ban_tai_lieu_id, cap_nhat_boi_id)
          VALUES ($1, $2, 'OCR', 'OCR', FALSE, $3, $3, $4, $5)
          ON CONFLICT (tai_xe_id, ten_truong) DO UPDATE
          SET nguon = 'OCR',
              source_type = 'OCR',
              is_manual_override = FALSE,
              do_tin_cay = EXCLUDED.do_tin_cay,
              confidence_score = EXCLUDED.confidence_score,
              phien_ban_tai_lieu_id = EXCLUDED.phien_ban_tai_lieu_id,
              ly_do_nhap_tay = NULL,
              cap_nhat_boi_id = EXCLUDED.cap_nhat_boi_id,
              cap_nhat_luc = NOW()
        `, [
          req.params.id,
          update.field,
          update.confidence,
          job.phien_ban_tai_lieu_id,
          req.nguoiDung.id,
        ]);
      }
      const twoReview = await client.query(`
        SELECT EXISTS (
          SELECT 1 FROM tai_xe_ho_so_truong_nguon
          WHERE tai_xe_id = $1 AND nguon = 'MANUAL'
        ) AS required
      `, [req.params.id]);
      await client.query(`
        UPDATE tai_xe
        SET trang_thai_ho_so = CASE
              WHEN trang_thai_ho_so = 'ACTIVE' THEN 'SUSPENDED'
              ELSE 'DRAFT'
            END,
            ho_so_ly_do = 'Kết quả OCR đã được xác nhận; cần duyệt hồ sơ.',
            ho_so_phien_ban = ho_so_phien_ban + 1,
            ho_so_cap_nhat_boi_id = $2,
            ho_so_cap_nhat_luc = NOW(),
            ho_so_can_duyet_hai_cap = $3,
            ho_so_gui_duyet_luc = NULL
        WHERE id = $1
      `, [req.params.id, req.nguoiDung.id, twoReview.rows[0].required]);
      await client.query(`
        UPDATE nguoi_dung
        SET dang_hoat_dong = FALSE,
            auth_version = auth_version + CASE WHEN dang_hoat_dong THEN 1 ELSE 0 END
        WHERE id = $1
      `, [job.nguoi_dung_id]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'OCR_XAC_NHAN', jsonb_build_object('truong', $2), $3)
      `, [req.params.id, fields, req.nguoiDung.id]);
      return {
        trangThaiHoSo: 'DRAFT',
        canDuyetHaiCap: Boolean(twoReview.rows[0].required),
        soTruongDaXacNhan: fields.length,
      };
    });
    return res.json(result);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.get('/:id/ho-so-tai-lieu/:taiLieuId/view-url', async (req, res) => {
  if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
  }
  try {
    const objectKey = await trongGiaoDich(async (client) => {
      const taiLieu = await client.query(`
        SELECT id, duong_dan_luu_tru
        FROM tai_xe_ho_so_tai_lieu
        WHERE id = $1 AND tai_xe_id = $2 AND da_xoa_luc IS NULL
      `, [req.params.taiLieuId, req.params.id]);
      if (!taiLieu.rows[0]) {
        const loi = new Error('Không tìm thấy tài liệu.');
        loi.trangThai = 404;
        throw loi;
      }
      await client.query(`
        INSERT INTO tai_xe_ho_so_tai_lieu_lich_su
          (tai_lieu_id, tai_xe_id, loai_tai_lieu, hanh_dong,
           duong_dan_moi, nguoi_thuc_hien_id, ghi_chu)
        SELECT id, tai_xe_id, loai_tai_lieu, 'XEM',
               duong_dan_luu_tru, $2, 'Tạo link xem tài liệu có thời hạn'
        FROM tai_xe_ho_so_tai_lieu
        WHERE id = $1
      `, [req.params.taiLieuId, req.nguoiDung.id]);
      return taiLieu.rows[0].duong_dan_luu_tru;
    });
    const signed = await taoSignedViewUrl(objectKey);
    return res.json({ signedUrl: signed.signedURL || signed.signedUrl || null });
  } catch (e) {
    if (e.maStorage) return guiLoi(res, e.trangThai || 502, e.maStorage, e.message);
    return guiLoiTuException(res, e);
  }
});

router.delete('/:id/ho-so-tai-lieu/:taiLieuId', async (req, res) => {
  if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
  }
  try {
    await trongGiaoDich(async (client) => {
      const taiLieu = await client.query(`
        SELECT id, loai_tai_lieu, duong_dan_luu_tru
        FROM tai_xe_ho_so_tai_lieu
        WHERE id = $1 AND tai_xe_id = $2 AND da_xoa_luc IS NULL
        FOR UPDATE
      `, [req.params.taiLieuId, req.params.id]);
      if (!taiLieu.rows[0]) {
        const loi = new Error('Không tìm thấy tài liệu.');
        loi.trangThai = 404;
        throw loi;
      }
      await client.query(`
        INSERT INTO tai_xe_ho_so_tai_lieu_lich_su
          (tai_lieu_id, tai_xe_id, loai_tai_lieu, hanh_dong,
           duong_dan_cu, nguoi_thuc_hien_id, ghi_chu)
        VALUES ($1, $2, $3, 'XOA', $4, $5, 'Ẩn tài liệu; giữ bản gốc theo chính sách lưu trữ')
      `, [
        req.params.taiLieuId,
        req.params.id,
        taiLieu.rows[0].loai_tai_lieu,
        taiLieu.rows[0].duong_dan_luu_tru,
        req.nguoiDung.id,
      ]);
      await client.query(`
        UPDATE tai_xe_ho_so_tai_lieu
        SET trang_thai = 'DA_XOA', da_xoa_luc = NOW(), cap_nhat_luc = NOW()
        WHERE id = $1
      `, [req.params.taiLieuId]);
      await client.query(`
        UPDATE tai_xe
        SET trang_thai_ho_so = 'SUSPENDED',
            ho_so_ly_do = 'Tài liệu đã bị gỡ khỏi hồ sơ.',
            ho_so_phien_ban = ho_so_phien_ban + 1,
            ho_so_cap_nhat_boi_id = $2,
            ho_so_cap_nhat_luc = NOW(),
            ho_so_can_duyet_hai_cap = FALSE,
            ho_so_gui_duyet_luc = NULL
        WHERE id = $1
      `, [req.params.id, req.nguoiDung.id]);
      await client.query(`
        UPDATE nguoi_dung
        SET dang_hoat_dong = FALSE, auth_version = auth_version + 1
        WHERE id = (SELECT nguoi_dung_id FROM tai_xe WHERE id = $1)
          AND dang_hoat_dong = TRUE
      `, [req.params.id]);
    });
    return res.json({ thongBao: 'Đã ẩn tài liệu; bản gốc được giữ theo chính sách lưu trữ.' });
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.post('/:id/ho-so-tai-lieu/:taiLieuId/:hanhDong', async (req, res) => {
  if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
  }
  const allowed = new Set(['xac-minh', 'tu-choi', 'thu-hoi']);
  if (!allowed.has(req.params.hanhDong)) {
    return guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy thao tác.');
  }
  const ghiChu = typeof req.body?.ghiChu === 'string' ? req.body.ghiChu.trim() : '';
  if (req.params.hanhDong !== 'xac-minh' && ghiChu.length < 10) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Lý do phải có ít nhất 10 ký tự.');
  }
  const trangThai = req.params.hanhDong === 'xac-minh'
    ? 'DAT'
    : req.params.hanhDong === 'tu-choi'
      ? 'TU_CHOI'
      : 'BI_THU_HOI';
  const hanhDongLichSu = req.params.hanhDong === 'xac-minh'
    ? 'XAC_MINH'
    : req.params.hanhDong === 'tu-choi'
      ? 'TU_CHOI'
      : 'THU_HOI';
  try {
    const kq = await trongGiaoDich(async (client) => {
      const taiLieu = await client.query(`
        SELECT document.id, document.loai_tai_lieu,
          version.trang_thai_chat_luong
        FROM tai_xe_ho_so_tai_lieu document
        LEFT JOIN tai_xe_ho_so_tai_lieu_phien_ban version
          ON version.id = document.phien_ban_hien_tai_id
        WHERE document.id = $1 AND document.tai_xe_id = $2
          AND document.da_xoa_luc IS NULL
        FOR UPDATE OF document
      `, [req.params.taiLieuId, req.params.id]);
      if (!taiLieu.rows[0]) {
        const loi = new Error('Không tìm thấy tài liệu.');
        loi.trangThai = 404;
        throw loi;
      }
      if (
        req.params.hanhDong === 'xac-minh' &&
        taiLieu.rows[0].trang_thai_chat_luong !== 'DAT'
      ) {
        const loi = new Error('Chỉ được xác minh tài liệu sau khi kiểm tra chất lượng ảnh đạt.');
        loi.trangThai = 409;
        throw loi;
      }
      const capNhat = await client.query(`
        UPDATE tai_xe_ho_so_tai_lieu
        SET trang_thai = $1,
            ly_do_tu_choi = $2,
            nguoi_xac_minh_id = $3,
            xac_minh_luc = NOW(),
            cap_nhat_luc = NOW()
        WHERE id = $4
        RETURNING *
      `, [
        trangThai,
        trangThai === 'DAT' ? null : ghiChu,
        req.nguoiDung.id,
        req.params.taiLieuId,
      ]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_tai_lieu_lich_su
          (tai_lieu_id, tai_xe_id, loai_tai_lieu, hanh_dong,
           nguoi_thuc_hien_id, ghi_chu)
        VALUES ($1, $2, $3, $4, $5, $6)
      `, [
        req.params.taiLieuId,
        req.params.id,
        taiLieu.rows[0].loai_tai_lieu,
        hanhDongLichSu,
        req.nguoiDung.id,
        ghiChu || null,
      ]);
      await client.query(`
        INSERT INTO tai_xe_ho_so_audit
          (tai_xe_id, su_kien, chi_tiet, nguoi_thuc_hien_id)
        VALUES ($1, 'SUA_TRUONG', jsonb_build_object(
          'loaiTaiLieu', $2, 'trangThai', $3
        ), $4)
      `, [
        req.params.id,
        taiLieu.rows[0].loai_tai_lieu,
        trangThai,
        req.nguoiDung.id,
      ]);
      return capNhat.rows[0];
    });
    return res.json(kq);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

module.exports = router;
