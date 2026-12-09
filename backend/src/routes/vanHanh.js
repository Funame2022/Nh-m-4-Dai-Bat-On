const express = require('express');
const { truyVan, trongGiaoDich } = require('../db');
const { xacThuc, choPhep } = require('../middleware/auth');
const { phatCapNhatGps } = require('../giamSatSocket');
const { taoThongBaoChoChuyen } = require('../thongBao');

const router = express.Router();
router.use(xacThuc, choPhep('TAI_XE', 'BAO_MAU', 'QUAN_LY'));
const KHOA_TAO_CHUYEN = 731082146;

// Hàm kiểm tra người dùng có quyền thao tác trên chuyến đi này không
async function kiemTraQuyenChuyen(chuyenId, nguoiDung) {
  if (nguoiDung.vaiTro === 'QUAN_LY') return true;
  const kq = await truyVan(`
    SELECT 1 FROM chuyen_di cd
    JOIN tuyen t ON cd.tuyen_id = t.id
    LEFT JOIN tai_xe tx ON t.tai_xe_id = tx.id
    LEFT JOIN bao_mau bm ON t.bao_mau_id = bm.id
    WHERE cd.id = $1 AND (tx.nguoi_dung_id = $2 OR bm.nguoi_dung_id = $2)
  `, [chuyenId, nguoiDung.id]);
  return kq.rows.length > 0;
}

function ngayIsoHopLe(ngay) {
  if (typeof ngay !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(ngay)) {
    return false;
  }
  const parsed = new Date(`${ngay}T00:00:00.000Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === ngay;
}

router.get('/chuyen-hom-nay', async (req, res) => {
  const ngay = req.query.ngay;
  if (ngay !== undefined && !ngayIsoHopLe(ngay)) {
    return res.status(400).json({ loi: 'Ngày phải theo định dạng YYYY-MM-DD hợp lệ.' });
  }

  try {
    await trongGiaoDich(async (client) => {
      await client.query('SELECT pg_advisory_xact_lock($1)', [KHOA_TAO_CHUYEN]);
      await client.query(`
        INSERT INTO chuyen_di (tuyen_id, ngay, chieu, trang_thai)
        SELECT t.id, COALESCE($3::date, CURRENT_DATE), ca.chieu, 'CHUA_CHAY'
        FROM tuyen t
        LEFT JOIN tai_xe tx ON t.tai_xe_id = tx.id
        LEFT JOIN bao_mau bm ON t.bao_mau_id = bm.id
        CROSS JOIN (VALUES ('DON_SANG'), ('TRA_CHIEU')) AS ca(chieu)
        WHERE ($2 = 'QUAN_LY' OR tx.nguoi_dung_id = $1 OR bm.nguoi_dung_id = $1)
          AND COALESCE($3::date, CURRENT_DATE) >= CURRENT_DATE
          AND NOT EXISTS (
            SELECT 1
            FROM chuyen_di da_co
            WHERE da_co.tuyen_id = t.id
              AND da_co.ngay = COALESCE($3::date, CURRENT_DATE)
              AND da_co.chieu = ca.chieu
          )
      `, [req.nguoiDung.id, req.nguoiDung.vaiTro, ngay || null]);
    });

    const kq = await truyVan(`
      SELECT cd.*, t.ten_tuyen, x.bien_so
      FROM chuyen_di cd
      JOIN tuyen t ON cd.tuyen_id = t.id
      JOIN xe x ON t.xe_id = x.id
      LEFT JOIN tai_xe tx ON t.tai_xe_id = tx.id
      LEFT JOIN bao_mau bm ON t.bao_mau_id = bm.id
      WHERE cd.ngay = COALESCE($3::date, CURRENT_DATE)
        AND (tx.nguoi_dung_id = $1 OR bm.nguoi_dung_id = $1 OR $2 = 'QUAN_LY')
      ORDER BY cd.chieu ASC
    `, [req.nguoiDung.id, req.nguoiDung.vaiTro, ngay || null]);
    return res.json(kq.rows);
  } catch (error) {
    console.error('Không thể tải ca xe hôm nay:', error.code || error.name);
    return res.status(503).json({
      loi: 'Không thể tải danh sách chuyến đi. Vui lòng thử lại.',
    });
  }
});

router.get('/chuyen/:id', async (req, res) => {
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Bạn không được phân công trên chuyến đi này!' });
  }
  const cd = await truyVan(`
    SELECT cd.*, t.ten_tuyen, x.bien_so
    FROM chuyen_di cd JOIN tuyen t ON cd.tuyen_id = t.id JOIN xe x ON t.xe_id = x.id
    WHERE cd.id = $1
  `, [req.params.id]);
  if (!cd.rows[0]) return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });

  const diemDung = await truyVan('SELECT * FROM diem_dung WHERE tuyen_id = $1 ORDER BY thu_tu ASC', [cd.rows[0].tuyen_id]);
  const hocSinh = await truyVan(`
    SELECT hs.id, hs.ma_hs, hs.ho_ten, hs.anh_url, l.ten_lop, dk.diem_dung_id,
      (SELECT ly_do FROM bao_nghi WHERE hoc_sinh_id = hs.id AND ngay = cd.ngay) AS ly_do_nghi,
      EXISTS(SELECT 1 FROM diem_danh WHERE chuyen_di_id = cd.id AND hoc_sinh_id = hs.id AND su_kien = 'LEN_XE') AS da_len_xe,
      EXISTS(SELECT 1 FROM diem_danh WHERE chuyen_di_id = cd.id AND hoc_sinh_id = hs.id AND su_kien = 'XUONG_XE') AS da_xuong_xe
    FROM dang_ky_tuyen dk
    JOIN hoc_sinh hs ON dk.hoc_sinh_id = hs.id
    JOIN lop l ON hs.lop_id = l.id
    JOIN chuyen_di cd ON cd.id = $1
    WHERE dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
    ORDER BY hs.ho_ten ASC
  `, [req.params.id]);

  res.json({ chuyenDi: cd.rows[0], diemDung: diemDung.rows, hocSinh: hocSinh.rows });
});

router.post('/chuyen/:id/bat-dau', async (req, res) => {
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Không có quyền bắt đầu chuyến này' });
  }
  try {
    const chuyen = await trongGiaoDich(async (client) => {
      const kq = await client.query(
        "UPDATE chuyen_di SET trang_thai = 'DANG_CHAY', bat_dau_luc = NOW() WHERE id = $1 RETURNING *",
        [req.params.id],
      );
      if (kq.rows[0]) {
        await taoThongBaoChoChuyen(client, {
          chuyenId: Number(req.params.id),
          loai: 'TRIP_STARTED',
        });
      }
      return kq.rows[0];
    });
    if (!chuyen) return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });
    res.json(chuyen);
  } catch (e) {
    res.status(500).json({ loi: 'Không thể bắt đầu chuyến đi' });
  }
});

router.post('/chuyen/:id/ket-thuc', async (req, res) => {
  if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
    return res.status(403).json({ loi: 'Không có quyền kết thúc chuyến này' });
  }

  // Kiểm tra TẤT CẢ học sinh đăng ký trên chuyến: phải (Đã lên & Đã xuống) HOẶC (Có đơn báo nghỉ)
  const chuaHoanTat = await truyVan(`
    SELECT hs.ho_ten,
      EXISTS(SELECT 1 FROM diem_danh dd1 WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id AND dd1.su_kien = 'LEN_XE') AS da_len,
      EXISTS(SELECT 1 FROM diem_danh dd2 WHERE dd2.chuyen_di_id = cd.id AND dd2.hoc_sinh_id = hs.id AND dd2.su_kien = 'XUONG_XE') AS da_xuong
    FROM chuyen_di cd
    JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
    JOIN hoc_sinh hs ON dk.hoc_sinh_id = hs.id
    WHERE cd.id = $1
      AND NOT EXISTS (SELECT 1 FROM bao_nghi bn WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay)
      AND NOT (
        EXISTS(SELECT 1 FROM diem_danh dd1 WHERE dd1.chuyen_di_id = cd.id AND dd1.hoc_sinh_id = hs.id AND dd1.su_kien = 'LEN_XE')
        AND
        EXISTS(SELECT 1 FROM diem_danh dd2 WHERE dd2.chuyen_di_id = cd.id AND dd2.hoc_sinh_id = hs.id AND dd2.su_kien = 'XUONG_XE')
      )
  `, [req.params.id]);

  if (chuaHoanTat.rows.length > 0) {
    const chiTiet = chuaHoanTat.rows.map(
      (r) => `${r.ho_ten} (${r.da_len ? 'chưa xuống xe' : 'chưa điểm danh lên xe'})`
    );
    return res.status(409).json({
      canhBao: 'Không thể kết thúc chuyến vì còn học sinh chưa hoàn tất điểm danh!',
      danhSachChuaHoanTat: chiTiet,
    });
  }

  try {
    const chuyen = await trongGiaoDich(async (client) => {
      const kq = await client.query(
        "UPDATE chuyen_di SET trang_thai = 'HOAN_THANH', ket_thuc_luc = NOW() WHERE id = $1 RETURNING *",
        [req.params.id],
      );
      if (kq.rows[0]) {
        await taoThongBaoChoChuyen(client, {
          chuyenId: Number(req.params.id),
          loai: 'TRIP_COMPLETED',
        });
      }
      return kq.rows[0];
    });
    if (!chuyen) return res.status(404).json({ loi: 'Không tìm thấy chuyến đi' });
    res.json(chuyen);
  } catch (e) {
    res.status(500).json({ loi: 'Không thể hoàn tất chuyến đi' });
  }
});

router.post('/chuyen/:id/diem-danh', async (req, res) => {
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Không có quyền điểm danh chuyến này' });
    }
    const { hocSinhId, diemDungId, suKien } = req.body || {};
    if (
      !Number.isSafeInteger(hocSinhId) || hocSinhId < 1 ||
      !['LEN_XE', 'XUONG_XE'].includes(suKien) ||
      (diemDungId != null && (!Number.isSafeInteger(diemDungId) || diemDungId < 1))
    ) {
      return res.status(400).json({ loi: 'Thông tin điểm danh không hợp lệ' });
    }
    const kq = await trongGiaoDich(async (client) => {
      const phanCong = await client.query(`
        SELECT 1
        FROM chuyen_di cd
        JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
        WHERE cd.id = $1 AND dk.hoc_sinh_id = $2
      `, [req.params.id, hocSinhId]);
      if (phanCong.rows.length === 0) return null;

      let diemDanh = await client.query(`
        INSERT INTO diem_danh (chuyen_di_id, hoc_sinh_id, diem_dung_id, su_kien)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (chuyen_di_id, hoc_sinh_id, su_kien) DO NOTHING
        RETURNING *
      `, [req.params.id, hocSinhId, diemDungId ?? null, suKien]);
      const laSuKienMoi = diemDanh.rows.length > 0;
      if (!laSuKienMoi) {
        diemDanh = await client.query(`
          UPDATE diem_danh SET thoi_diem = NOW()
          WHERE chuyen_di_id = $1 AND hoc_sinh_id = $2 AND su_kien = $3
          RETURNING *
        `, [req.params.id, hocSinhId, suKien]);
      } else {
        await taoThongBaoChoChuyen(client, {
          chuyenId: Number(req.params.id),
          hocSinhId,
          loai: suKien === 'LEN_XE' ? 'STUDENT_BOARDED' : 'STUDENT_DROPPED_OFF',
        });
      }
      return diemDanh.rows[0];
    });
    if (!kq) return res.status(400).json({ loi: 'Học sinh không thuộc chuyến này' });
    res.status(201).json(kq);
  } catch (_) {
    res.status(500).json({ loi: 'Không thể ghi nhận điểm danh' });
  }
});

router.post('/chuyen/:id/vi-tri', async (req, res) => {
  try {
    if (!(await kiemTraQuyenChuyen(req.params.id, req.nguoiDung))) {
      return res.status(403).json({ loi: 'Không có quyền cập nhật vị trí chuyến này' });
    }
    const { viDo, kinhDo } = req.body || {};
    if (
      !Number.isFinite(viDo) ||
      !Number.isFinite(kinhDo) ||
      viDo < -90 || viDo > 90 ||
      kinhDo < -180 || kinhDo > 180
    ) {
      return res.status(400).json({ loi: 'Tọa độ GPS không hợp lệ' });
    }

    const chuyen = await truyVan(
      "SELECT id FROM chuyen_di WHERE id = $1 AND trang_thai = 'DANG_CHAY'",
      [req.params.id],
    );
    if (!chuyen.rows[0]) {
      return res.status(409).json({ loi: 'Chỉ có thể gửi GPS khi chuyến đang chạy' });
    }

    const kq = await truyVan(
      'INSERT INTO vi_tri_xe (chuyen_di_id, vi_do, kinh_do) VALUES ($1, $2, $3) RETURNING *',
      [req.params.id, viDo, kinhDo]
    );
    const viTri = kq.rows[0];
    await phatCapNhatGps({
      chuyen_di_id: viTri.chuyen_di_id,
      vi_do: viTri.vi_do,
      kinh_do: viTri.kinh_do,
      thoi_diem: viTri.thoi_diem,
    });
    res.status(201).json(viTri);
  } catch (e) { res.status(400).json({ loi: e.message }); }
});

module.exports = router;
