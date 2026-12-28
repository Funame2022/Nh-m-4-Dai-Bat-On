const express = require('express');
const { trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { guiLoi, guiLoiTuException } = require('../apiErrors');
const {
  MAX_FILE_BYTES,
  taoObjectKey,
  taoSignedUploadUrl,
  taoSignedViewUrl,
  xoaObject,
  hopLeContentType,
} = require('../staffCredentialStorage');

const router = express.Router();
router.use(xacThuc, choPhep('QUAN_LY'));

const LOAI_TAI_LIEU = new Set([
  'CCCD_TREN',
  'CCCD_DUOI',
  'GPLX_TREN',
  'GPLX_DUOI',
  'KHAM_SUCKHOE',
  'NGHIEPVU_VANTAI',
  'HOPDONG',
  'DAO_TAO',
  'SO_CAP_CUU',
]);

function laId(giaTri) {
  return /^[1-9]\d*$/.test(String(giaTri)) && Number.isSafeInteger(Number(giaTri));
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
        SELECT id, loai_tai_lieu, ten_goc, content_type, kich_thuoc,
          so_tai_lieu, ngay_cap, han_su_dung, trang_thai,
          ly_do_tu_choi, tai_len_luc, xac_minh_luc
        FROM tai_xe_ho_so_tai_lieu
        WHERE tai_xe_id = $1
        ORDER BY loai_tai_lieu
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

router.post('/:id/ho-so-tai-lieu/upload-url', async (req, res) => {
  if (!laId(req.params.id)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài xế không hợp lệ.');
  }
  const { loaiTaiLieu, contentType, kichThuoc, tenGoc, ext } = req.body || {};
  if (!LOAI_TAI_LIEU.has(loaiTaiLieu)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Loại tài liệu không hợp lệ.');
  }
  if (!hopLeContentType(contentType)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Định dạng tài liệu không được hỗ trợ.');
  }
  if (!Number.isInteger(kichThuoc) || kichThuoc <= 0 || kichThuoc > MAX_FILE_BYTES) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Dung lượng file phải từ 1 byte đến 10 MB.');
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
  } = req.body || {};
  if (!LOAI_TAI_LIEU.has(loaiTaiLieu) || !hopLeContentType(contentType)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Thông tin tài liệu không hợp lệ.');
  }
  if (
    typeof objectKey !== 'string' ||
    objectKey.includes('..') ||
    !objectKey.startsWith(`staff-documents/${req.params.id}/${loaiTaiLieu}/`)
  ) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Object key không thuộc tài liệu này.');
  }
  if (tenGoc != null && (typeof tenGoc !== 'string' || tenGoc.length > 255)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Tên file gốc không hợp lệ.');
  }
  if (!Number.isInteger(kichThuoc) || kichThuoc <= 0 || kichThuoc > MAX_FILE_BYTES) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Dung lượng file không hợp lệ.');
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const taiXe = await client.query(
        'SELECT id FROM tai_xe WHERE id = $1',
        [req.params.id],
      );
      if (!taiXe.rows[0]) {
        const loi = new Error('Không tìm thấy tài xế.');
        loi.trangThai = 404;
        throw loi;
      }
      const existing = await client.query(
        'SELECT id, duong_dan_luu_tru FROM tai_xe_ho_so_tai_lieu WHERE tai_xe_id = $1 AND loai_tai_lieu = $2',
        [req.params.id, loaiTaiLieu],
      );
      let taiLieu;
      if (existing.rows[0]) {
        const oldPath = existing.rows[0].duong_dan_luu_tru;
        taiLieu = await client.query(`
          UPDATE tai_xe_ho_so_tai_lieu
          SET ten_goc = $1, duong_dan_luu_tru = $2, content_type = $3, kich_thuoc = $4,
              so_tai_lieu = $5, ngay_cap = $6, han_su_dung = $7,
              trang_thai = 'CHO_XAC_MINH', ly_do_tu_choi = NULL,
              nguoi_tai_len_id = $8, tai_len_luc = NOW(), nguoi_xac_minh_id = NULL,
              xac_minh_luc = NULL, cap_nhat_luc = NOW()
          WHERE id = $9
          RETURNING *
        `, [
          tenGoc || null,
          objectKey,
          contentType,
          kichThuoc,
          soTaiLieu || null,
          ngayCap || null,
          hanSuDung || null,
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
             kich_thuoc, so_tai_lieu, ngay_cap, han_su_dung, nguoi_tai_len_id)
          VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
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
          hanSuDung || null,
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
      await client.query(
        `UPDATE tai_xe
         SET trang_thai_ho_so = 'CHO_DUYET',
             ho_so_ly_do = NULL
         WHERE id = $1`,
        [req.params.id],
      );
      const safeRow = { ...taiLieu.rows[0] };
      delete safeRow.duong_dan_luu_tru;
      return safeRow;
    });
    return res.status(201).json(kq);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

router.get('/:id/ho-so-tai-lieu/:taiLieuId/view-url', async (req, res) => {
  if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
    return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
  }
  try {
    const kq = await trongGiaoDich(async (client) => {
      const taiLieu = await client.query(`
        SELECT id, duong_dan_luu_tru
        FROM tai_xe_ho_so_tai_lieu
        WHERE id = $1 AND tai_xe_id = $2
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
      const safeRow = { ...taiLieu.rows[0] };
      delete safeRow.duong_dan_luu_tru;
      return safeRow;
    });

    router.delete('/:id/ho-so-tai-lieu/:taiLieuId', async (req, res) => {
      if (!laId(req.params.id) || !laId(req.params.taiLieuId)) {
        return guiLoi(res, 400, 'DU_LIEU_KHONG_HOP_LE', 'Mã tài liệu không hợp lệ.');
      }
      try {
        const kq = await trongGiaoDich(async (client) => {
          const taiLieu = await client.query(`
            SELECT id, loai_tai_lieu, duong_dan_luu_tru
            FROM tai_xe_ho_so_tai_lieu
            WHERE id = $1 AND tai_xe_id = $2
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
            VALUES ($1, $2, $3, 'XOA', $4, $5, 'Xóa tài liệu khỏi hồ sơ')
          `, [
            req.params.taiLieuId,
            req.params.id,
            taiLieu.rows[0].loai_tai_lieu,
            taiLieu.rows[0].duong_dan_luu_tru,
            req.nguoiDung.id,
          ]);
          await client.query(
            'DELETE FROM tai_xe_ho_so_tai_lieu WHERE id = $1',
            [req.params.taiLieuId],
          );
          const safeRow = { ...taiLieu.rows[0] };
      delete safeRow.duong_dan_luu_tru;
      return safeRow;
        });
        await xoaObject(kq.duong_dan_luu_tru);
        return res.json({ thongBao: 'Đã xóa tài liệu khỏi hồ sơ.' });
      } catch (e) {
        if (e.maStorage) return guiLoi(res, e.trangThai || 502, e.maStorage, e.message);
        return guiLoiTuException(res, e);
      }
    });
    const signed = await taoSignedViewUrl(kq.duong_dan_luu_tru);
    return res.json({ signedUrl: signed.signedURL || signed.signedUrl || null });
  } catch (e) {
    if (e.maStorage) return guiLoi(res, e.trangThai || 502, e.maStorage, e.message);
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
        SELECT id, loai_tai_lieu
        FROM tai_xe_ho_so_tai_lieu
        WHERE id = $1 AND tai_xe_id = $2
        FOR UPDATE
      `, [req.params.taiLieuId, req.params.id]);
      if (!taiLieu.rows[0]) {
        const loi = new Error('Không tìm thấy tài liệu.');
        loi.trangThai = 404;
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
      return capNhat.rows[0];
    });
    return res.json(kq);
  } catch (e) {
    return guiLoiTuException(res, e);
  }
});

module.exports = router;
