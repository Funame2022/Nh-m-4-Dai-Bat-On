const express = require('express');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc } = require('../middleware/auth');
const { guiLoiTuException } = require('../apiErrors');
const { loaiTheoVaiTro, taoTuyChonTheoVaiTro } = require('../thongBaoCatalog');

const router = express.Router();
router.use(xacThuc);

const UNG_DUNG_HOP_LE = ['ADMIN', 'CLIENT'];
const NEN_TANG_HOP_LE = ['ANDROID', 'IOS'];
const LOAI_DINH_DANH_HOP_LE = ['FID', 'TOKEN'];

function laIdDuong(giaTri) {
  return typeof giaTri === 'string' && /^[1-9]\d*$/.test(giaTri) &&
    Number.isSafeInteger(Number(giaTri));
}

function ungDungDuocPhep(vaiTro, ungDung) {
  if (ungDung === 'ADMIN') return vaiTro === 'QUAN_LY';
  if (ungDung === 'CLIENT') return vaiTro !== 'QUAN_LY';
  return false;
}

router.get('/', async (req, res) => {
  try {
    const [rows, count] = await Promise.all([
      truyVan(`
        SELECT id, nguoi_nhan_id, loai_su_kien, tieu_de, noi_dung,
          du_lieu, tao_luc, da_doc_luc
        FROM thong_bao_he_thong
        WHERE nguoi_nhan_id = $1
        ORDER BY id DESC
        LIMIT 50
      `, [req.nguoiDung.id]),
      truyVan(`
        SELECT COUNT(*)::INTEGER AS so_chua_doc
        FROM thong_bao_he_thong
        WHERE nguoi_nhan_id = $1 AND da_doc_luc IS NULL
      `, [req.nguoiDung.id]),
    ]);
    res.json({
      notifications: rows.rows,
      unreadCount: count.rows[0]?.so_chua_doc ?? 0,
    });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể tải hộp thư thông báo' });
  }
});

router.patch('/doc-tat-ca', async (req, res) => {
  try {
    const kq = await truyVan(`
      UPDATE thong_bao_he_thong SET da_doc_luc = NOW()
      WHERE nguoi_nhan_id = $1 AND da_doc_luc IS NULL
    `, [req.nguoiDung.id]);
    res.json({ updatedCount: kq.rowCount ?? 0 });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể đánh dấu thông báo đã đọc' });
  }
});

router.patch('/:id/doc', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã thông báo không hợp lệ' });
  }
  try {
    const kq = await truyVan(`
      UPDATE thong_bao_he_thong
      SET da_doc_luc = COALESCE(da_doc_luc, NOW())
      WHERE id = $1 AND nguoi_nhan_id = $2
      RETURNING id, da_doc_luc
    `, [req.params.id, req.nguoiDung.id]);
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy thông báo' });
    res.json(kq.rows[0]);
  } catch (_) {
    res.status(500).json({ loi: 'Không thể đánh dấu thông báo đã đọc' });
  }
});

router.post('/thiet-bi', async (req, res) => {
  const body = req.body || {};
  const fid = typeof body.fid === 'string' ? body.fid.trim() : '';
  const ungDung = body.ungDung;
  const nenTang = body.nenTang ?? 'ANDROID';
  const loaiDinhDanh = body.loaiDinhDanh ?? 'FID';
  if (
    !fid || fid.length > 512 ||
    !UNG_DUNG_HOP_LE.includes(ungDung) ||
    !NEN_TANG_HOP_LE.includes(nenTang) ||
    !LOAI_DINH_DANH_HOP_LE.includes(loaiDinhDanh) ||
    !ungDungDuocPhep(req.nguoiDung.vaiTro, ungDung)
  ) {
    return res.status(400).json({ loi: 'Thông tin thiết bị thông báo không hợp lệ' });
  }
  try {
    await truyVan(`
      INSERT INTO thiet_bi_thong_bao (
        nguoi_dung_id, fid, ung_dung, nen_tang, loai_dinh_danh,
        dang_hoat_dong, cap_nhat_luc
      ) VALUES ($1, $2, $3, $4, $5, TRUE, NOW())
      ON CONFLICT (fid, ung_dung) DO UPDATE SET
        nguoi_dung_id = EXCLUDED.nguoi_dung_id,
        nen_tang = EXCLUDED.nen_tang,
        loai_dinh_danh = EXCLUDED.loai_dinh_danh,
        dang_hoat_dong = TRUE,
        cap_nhat_luc = NOW()
      RETURNING id
    `, [req.nguoiDung.id, fid, ungDung, nenTang, loaiDinhDanh]);
    res.json({ ok: true });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể đăng ký thiết bị thông báo' });
  }
});

router.delete('/thiet-bi', async (req, res) => {
  const body = req.body || {};
  const fid = typeof body.fid === 'string' ? body.fid.trim() : '';
  const ungDung = body.ungDung;
  if (
    !fid || fid.length > 512 || !UNG_DUNG_HOP_LE.includes(ungDung) ||
    !ungDungDuocPhep(req.nguoiDung.vaiTro, ungDung)
  ) {
    return res.status(400).json({ loi: 'Thông tin thiết bị thông báo không hợp lệ' });
  }
  try {
    await truyVan(`
      UPDATE thiet_bi_thong_bao
      SET dang_hoat_dong = FALSE, cap_nhat_luc = NOW()
      WHERE nguoi_dung_id = $1 AND fid = $2 AND ung_dung = $3
    `, [req.nguoiDung.id, fid, ungDung]);
    res.json({ ok: true });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể hủy đăng ký thiết bị thông báo' });
  }
});

router.get('/cai-dat', async (req, res) => {
  try {
    const kq = await truyVan(
      'SELECT loai_su_kien, bat FROM thong_bao_cai_dat WHERE nguoi_dung_id = $1',
      [req.nguoiDung.id],
    );
    res.json({
      preferences: taoTuyChonTheoVaiTro(req.nguoiDung.vaiTro, kq.rows ?? []),
    });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể tải cài đặt thông báo' });
  }
});

router.get('/van-hanh', async (req, res) => {
  if (req.nguoiDung.vaiTro !== 'QUAN_LY') {
    return res.status(403).json({ loi: 'Chỉ quản lý được xem tình trạng gửi push' });
  }
  try {
    const [summary, failures] = await Promise.all([
      truyVan(`
        SELECT trang_thai, COUNT(*)::INTEGER AS so_luong
        FROM thong_bao_outbox
        WHERE COALESCE(cap_nhat_luc, lan_thu_tiep_luc) >= NOW() - INTERVAL '7 days'
        GROUP BY trang_thai
        ORDER BY trang_thai
      `),
      truyVan(`
        SELECT o.id, o.nguoi_nhan_id, nd.ho_ten AS ten_nguoi_nhan,
          o.ung_dung, o.payload #>> '{data,loaiSuKien}' AS loai_su_kien,
          o.trang_thai, o.lan_thu_tiep_luc AS tao_luc, o.cap_nhat_luc,
          COUNT(g.id)::INTEGER AS tong_thiet_bi,
          COUNT(g.id) FILTER (WHERE g.trang_thai = 'SENT')::INTEGER AS da_gui,
          COUNT(g.id) FILTER (WHERE g.trang_thai = 'FAILED')::INTEGER AS that_bai,
          o.loi_cuoi
        FROM thong_bao_outbox o
        JOIN nguoi_dung nd ON nd.id = o.nguoi_nhan_id
        LEFT JOIN thong_bao_gui g ON g.outbox_id = o.id
        WHERE o.trang_thai IN ('PARTIAL', 'FAILED')
          AND COALESCE(o.cap_nhat_luc, o.lan_thu_tiep_luc) >= NOW() - INTERVAL '30 days'
        GROUP BY o.id, nd.ho_ten
        ORDER BY o.cap_nhat_luc DESC, o.id DESC
        LIMIT 50
      `),
    ]);
    res.json({
      summary: summary.rows ?? [],
      failures: failures.rows ?? [],
    });
  } catch (error) {
    guiLoiTuException(res, error);
  }
});

router.put('/cai-dat', async (req, res) => {
  const preferences = req.body?.preferences;
  const choPhep = new Set(loaiTheoVaiTro(req.nguoiDung.vaiTro));
  if (
    !preferences || typeof preferences !== 'object' || Array.isArray(preferences) ||
    Object.keys(preferences).length === 0 ||
    Object.entries(preferences).some(([loai, bat]) =>
      !choPhep.has(loai) || typeof bat !== 'boolean')
  ) {
    return res.status(400).json({ loi: 'Cài đặt thông báo không hợp lệ' });
  }
  try {
    const rows = await trongGiaoDich(async (client) => {
      for (const [loai, bat] of Object.entries(preferences)) {
        await client.query(`
          INSERT INTO thong_bao_cai_dat (nguoi_dung_id, loai_su_kien, bat)
          VALUES ($1, $2, $3)
          ON CONFLICT (nguoi_dung_id, loai_su_kien)
          DO UPDATE SET bat = EXCLUDED.bat, cap_nhat_luc = NOW()
        `, [req.nguoiDung.id, loai, bat]);
      }
      const kq = await client.query(
        'SELECT loai_su_kien, bat FROM thong_bao_cai_dat WHERE nguoi_dung_id = $1',
        [req.nguoiDung.id],
      );
      return kq.rows ?? [];
    });
    res.json({
      preferences: taoTuyChonTheoVaiTro(req.nguoiDung.vaiTro, rows),
    });
  } catch (_) {
    res.status(500).json({ loi: 'Không thể lưu cài đặt thông báo' });
  }
});

router.get('/:id', async (req, res) => {
  if (!laIdDuong(req.params.id)) {
    return res.status(400).json({ loi: 'Mã thông báo không hợp lệ' });
  }
  try {
    const kq = await truyVan(`
      SELECT id, nguoi_nhan_id, loai_su_kien, tieu_de, noi_dung,
        du_lieu, tao_luc, da_doc_luc
      FROM thong_bao_he_thong
      WHERE id = $1 AND nguoi_nhan_id = $2
    `, [req.params.id, req.nguoiDung.id]);
    if (!kq.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy thông báo' });
    res.json(kq.rows[0]);
  } catch (error) {
    guiLoiTuException(res, error);
  }
});

module.exports = router;
