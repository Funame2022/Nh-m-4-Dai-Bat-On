const CAC_LOAI = Object.freeze({
  TRIP_STARTED: {
    title: 'Chuyến xe đã bắt đầu',
    body: (name, route) => `Xe buýt tuyến ${route} đã bắt đầu chuyến.`,
    pushTitle: 'Có cập nhật chuyến xe',
    pushBody: 'Một chuyến xe được phân công vừa bắt đầu.',
  },
  STUDENT_BOARDED: {
    title: 'Học sinh đã lên xe',
    body: (name, route) => `${name} đã lên xe buýt tuyến ${route}.`,
    pushTitle: 'Có cập nhật điểm danh',
    pushBody: 'Trạng thái điểm danh trên chuyến xe đã được cập nhật.',
  },
  STUDENT_DROPPED_OFF: {
    title: 'Học sinh đã xuống xe',
    body: (name, route) => `${name} đã xuống xe buýt tuyến ${route}.`,
    pushTitle: 'Có cập nhật điểm danh',
    pushBody: 'Trạng thái điểm danh trên chuyến xe đã được cập nhật.',
  },
  TRIP_COMPLETED: {
    title: 'Chuyến xe đã hoàn tất',
    body: (name, route) => `Chuyến xe tuyến ${route} đã hoàn tất.`,
    pushTitle: 'Chuyến xe đã hoàn tất',
    pushBody: 'Một chuyến xe được phân công đã kết thúc.',
  },
  ROUTE_ASSIGNED: {
    title: 'Có thay đổi phân công tuyến',
    body: (name, route) => `Bạn được phân công trên tuyến ${route}.`,
    pushTitle: 'Có thay đổi phân công',
    pushBody: 'Hãy mở ứng dụng để xem tuyến được phân công.',
  },
  ATTENDANCE_RECORDED: {
    title: 'Có cập nhật điểm danh',
    body: (name, route) => `${name} vừa được điểm danh trên tuyến ${route}.`,
    pushTitle: 'Có cập nhật điểm danh',
    pushBody: 'Một lượt điểm danh mới được ghi nhận.',
  },
  TRIP_ALERT: {
    title: 'Cần kiểm tra chuyến xe',
    body: (name, route) => `Chuyến tuyến ${route} cần được kiểm tra.`,
    pushTitle: 'Cần kiểm tra chuyến xe',
    pushBody: 'Mở ứng dụng quản lý để xem chi tiết.',
  },
  PROFILE_EXPIRING: {
    title: 'Hồ sơ sắp đến hạn',
    body: (name, route) => `${name} có giấy tờ hoặc chứng chỉ sắp đến hạn.`,
    pushTitle: 'Hồ sơ sắp đến hạn',
    pushBody: 'Có hồ sơ nhân sự cần được kiểm tra.',
  },
});

const CAC_LOAI_THONG_BAO = Object.freeze(Object.keys(CAC_LOAI));

async function taoThongBaoChoNguoiDung(db, {
  nguoiNhanId,
  loai,
  tieuDe,
  noiDung,
  khoaChongTrung,
  hocSinhId = null,
  chuyenDiId = null,
  loaiDoiTuong,
  doiTuongId,
}) {
  const mau = CAC_LOAI[loai];
  if (!mau) throw new TypeError('Loại thông báo không hợp lệ');

  const tao = await db.query(`
    INSERT INTO thong_bao (
      nguoi_nhan_id, hoc_sinh_id, chuyen_di_id, loai_su_kien,
      loai_doi_tuong, doi_tuong_id, muc_do, tieu_de, noi_dung, khoa_chong_trung
    ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
    ON CONFLICT (khoa_chong_trung) DO NOTHING
    RETURNING id
  `, [
    nguoiNhanId,
    hocSinhId,
    chuyenDiId,
    loai,
    loaiDoiTuong,
    doiTuongId,
    loai === 'TRIP_ALERT' ? 'KHAN' : 'THUONG',
    tieuDe ?? mau.title,
    noiDung,
    khoaChongTrung,
  ]);
  if (!tao.rows[0]) return null;

  const preference = await db.query(`
    SELECT bat FROM thong_bao_cai_dat
    WHERE nguoi_dung_id = $1 AND loai_su_kien = $2
  `, [nguoiNhanId, loai]);
  if (preference.rows[0]?.bat === false) return tao.rows[0].id;

  await db.query(`
    INSERT INTO thong_bao_outbox (thong_bao_id)
    VALUES ($1)
    ON CONFLICT (thong_bao_id) DO NOTHING
  `, [tao.rows[0].id]);
  return tao.rows[0].id;
}

async function taoThongBaoChoChuyen(db, { chuyenId, loai, hocSinhId = null }) {
  const mau = CAC_LOAI[loai];
  if (!mau) throw new TypeError('Loại thông báo không hợp lệ');

  const nguoiNhan = await db.query(`
    SELECT DISTINCT phhs.phu_huynh_id, hs.id AS hoc_sinh_id,
      hs.ho_ten, t.ten_tuyen
    FROM chuyen_di cd
    JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
    JOIN hoc_sinh hs ON hs.id = dk.hoc_sinh_id
    JOIN phu_huynh_hoc_sinh phhs ON phhs.hoc_sinh_id = hs.id
    JOIN tuyen t ON t.id = cd.tuyen_id
    WHERE cd.id = $1
      AND ($2::INTEGER IS NULL OR hs.id = $2)
      AND (
        $3 <> 'TRIP_STARTED' OR NOT EXISTS (
          SELECT 1 FROM bao_nghi bn
          WHERE bn.hoc_sinh_id = hs.id AND bn.ngay = cd.ngay
        )
      )
      AND (
        $3 <> 'TRIP_COMPLETED' OR EXISTS (
          SELECT 1 FROM diem_danh dd
          WHERE dd.chuyen_di_id = cd.id
            AND dd.hoc_sinh_id = hs.id
            AND dd.su_kien = 'XUONG_XE'
        )
      )
  `, [chuyenId, hocSinhId, loai]);

  for (const nguoi of nguoiNhan.rows) {
    await taoThongBaoChoNguoiDung(db, {
      nguoiNhanId: nguoi.phu_huynh_id,
      hocSinhId: nguoi.hoc_sinh_id,
      chuyenDiId: chuyenId,
      loai,
      noiDung: mau.body(nguoi.ho_ten, nguoi.ten_tuyen),
      loaiDoiTuong: 'HOC_SINH',
      doiTuongId: nguoi.hoc_sinh_id,
      khoaChongTrung: `${nguoi.phu_huynh_id}:${chuyenId}:${nguoi.hoc_sinh_id}:${loai}`,
    });
  }

  const vanHanh = await db.query(`
    SELECT DISTINCT nd.id AS nguoi_dung_id, t.ten_tuyen, 'BAO_MAU' AS vai_tro
    FROM chuyen_di cd
    JOIN tuyen t ON t.id = cd.tuyen_id
    JOIN bao_mau bm ON bm.id = t.bao_mau_id
    JOIN nguoi_dung nd ON nd.id = bm.nguoi_dung_id
    WHERE cd.id = $1
      AND $2 IN ('TRIP_STARTED', 'TRIP_COMPLETED')
      AND bm.trang_thai = 'DANG_HOAT_DONG'
    UNION
    SELECT nd.id, t.ten_tuyen, 'QUAN_LY'
    FROM chuyen_di cd
    JOIN tuyen t ON t.id = cd.tuyen_id
    JOIN nguoi_dung nd ON nd.vai_tro = 'QUAN_LY'
    WHERE cd.id = $1
      AND $2 IN ('TRIP_STARTED', 'TRIP_COMPLETED', 'STUDENT_BOARDED', 'STUDENT_DROPPED_OFF')
  `, [chuyenId, loai]);

  const suKienNhanVien = loai === 'STUDENT_BOARDED' || loai === 'STUDENT_DROPPED_OFF'
    ? 'ATTENDANCE_RECORDED'
    : loai;
  const student = suKienNhanVien === 'ATTENDANCE_RECORDED' && hocSinhId != null
    ? await db.query('SELECT ho_ten FROM hoc_sinh WHERE id = $1', [hocSinhId])
    : null;
  for (const nguoi of vanHanh.rows) {
    const isAttendance = suKienNhanVien === 'ATTENDANCE_RECORDED';
    await taoThongBaoChoNguoiDung(db, {
      nguoiNhanId: nguoi.nguoi_dung_id,
      loai: suKienNhanVien,
      noiDung: isAttendance
        ? mau.body(student?.rows[0]?.ho_ten ?? 'Học sinh', nguoi.ten_tuyen)
        : mau.body('', nguoi.ten_tuyen),
      chuyenDiId: chuyenId,
      hocSinhId: isAttendance ? hocSinhId : null,
      loaiDoiTuong: isAttendance ? 'HOC_SINH' : 'CHUYEN',
      doiTuongId: isAttendance ? hocSinhId : chuyenId,
      khoaChongTrung: `${nguoi.nguoi_dung_id}:${chuyenId}:${hocSinhId ?? 0}:${suKienNhanVien}`,
    });
  }
}

async function taoThongBaoPhanCongTuyen(db, { tuyenId }) {
  const kq = await db.query(`
    SELECT DISTINCT nd.id AS nguoi_dung_id, t.id AS tuyen_id,
      t.ten_tuyen, t.tai_xe_id, t.bao_mau_id
    FROM tuyen t
    JOIN tai_xe tx ON tx.id = t.tai_xe_id
    JOIN nguoi_dung nd ON nd.id = tx.nguoi_dung_id
    WHERE t.id = $1
    UNION
    SELECT nd.id, t.id, t.ten_tuyen, t.tai_xe_id, t.bao_mau_id
    FROM tuyen t
    JOIN bao_mau bm ON bm.id = t.bao_mau_id
    JOIN nguoi_dung nd ON nd.id = bm.nguoi_dung_id
    WHERE t.id = $1
    UNION
    SELECT nd.id, t.id, t.ten_tuyen, t.tai_xe_id, t.bao_mau_id
    FROM tuyen t
    JOIN nguoi_dung nd ON nd.vai_tro = 'QUAN_LY'
    WHERE t.id = $1
  `, [tuyenId]);

  for (const nguoi of kq.rows) {
    await taoThongBaoChoNguoiDung(db, {
      nguoiNhanId: nguoi.nguoi_dung_id,
      loai: 'ROUTE_ASSIGNED',
      noiDung: `Bạn được phân công trên tuyến ${nguoi.ten_tuyen}.`,
      loaiDoiTuong: 'PHAN_CONG',
      doiTuongId: tuyenId,
      khoaChongTrung: `${nguoi.nguoi_dung_id}:tuyen:${tuyenId}:${nguoi.tai_xe_id}:${nguoi.bao_mau_id}`,
    });
  }
}

module.exports = {
  CAC_LOAI,
  CAC_LOAI_THONG_BAO,
  taoThongBaoChoChuyen,
  taoThongBaoChoNguoiDung,
  taoThongBaoPhanCongTuyen,
};
