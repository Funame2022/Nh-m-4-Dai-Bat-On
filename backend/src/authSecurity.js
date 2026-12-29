const crypto = require('node:crypto');
const { truyVan } = require('./db');

const WINDOW_MINUTES = 15;
const MAX_FAILURES = 5;
const BLOCK_MINUTES = 15;
const HISTORY_DAYS = 90;

function bamGiaTri(value) {
  return crypto
    .createHmac('sha256', process.env.JWT_SECRET)
    .update(value)
    .digest('hex');
}

function thongTinDangNhap(req, email) {
  const ip = req.ip || req.socket?.remoteAddress || 'unknown';
  return {
    ipHash: bamGiaTri(`ip:${ip}`),
    accountKey: bamGiaTri(`account:${email}`),
    ipKey: bamGiaTri(`ip:${ip}`),
  };
}

async function kiemTraGioiHan(keys) {
  const result = await truyVan(
    `SELECT MAX(bi_chan_den) AS bi_chan_den
     FROM gioi_han_dang_nhap
     WHERE khoa_bam = ANY($1::text[]) AND bi_chan_den > NOW()`,
    [keys],
  );
  const blockedUntil = result.rows[0]?.bi_chan_den;
  return blockedUntil ? new Date(blockedUntil) : null;
}

async function ghiNhanDangNhapThatBai({
  keys,
  userId,
  app,
  ipHash,
}) {
  await truyVan(
    `INSERT INTO gioi_han_dang_nhap
       (khoa_bam, so_lan_that_bai, cua_so_bat_dau_luc, cap_nhat_luc)
     SELECT khoa_bam, 1, NOW(), NOW()
     FROM unnest($1::text[]) AS rate_keys(khoa_bam)
     ON CONFLICT (khoa_bam) DO UPDATE SET
       so_lan_that_bai = CASE
         WHEN gioi_han_dang_nhap.cua_so_bat_dau_luc
           <= NOW() - ($2::int * INTERVAL '1 minute') THEN 1
         ELSE gioi_han_dang_nhap.so_lan_that_bai + 1
       END,
       cua_so_bat_dau_luc = CASE
         WHEN gioi_han_dang_nhap.cua_so_bat_dau_luc
           <= NOW() - ($2::int * INTERVAL '1 minute') THEN NOW()
         ELSE gioi_han_dang_nhap.cua_so_bat_dau_luc
       END,
       bi_chan_den = CASE
         WHEN gioi_han_dang_nhap.cua_so_bat_dau_luc
           <= NOW() - ($2::int * INTERVAL '1 minute') THEN NULL
         WHEN gioi_han_dang_nhap.so_lan_that_bai + 1 >= $3
           THEN NOW() + ($4::int * INTERVAL '1 minute')
         ELSE gioi_han_dang_nhap.bi_chan_den
       END,
       cap_nhat_luc = NOW()`,
    [keys, WINDOW_MINUTES, MAX_FAILURES, BLOCK_MINUTES],
  );
  await truyVan(
    `INSERT INTO su_kien_bao_mat
       (nguoi_dung_id, loai, trang_thai, ung_dung, ip_bam,
        phuong_thuc_xac_thuc, muc_rui_ro, ma_loi)
     VALUES ($1, 'DANG_NHAP_THAT_BAI', 'THAT_BAI', $2, $3,
             'MAT_KHAU', 'TRUNG_BINH', 'SAI_THONG_TIN_DANG_NHAP')`,
    [userId ?? null, app ?? null, ipHash],
  );
}

async function xoaGioiHanTheoTaiKhoan(accountKey) {
  await truyVan(
    'DELETE FROM gioi_han_dang_nhap WHERE khoa_bam = $1',
    [accountKey],
  );
}

async function donDepDuLieuBaoMat() {
  await truyVan(
    `DELETE FROM su_kien_bao_mat
     WHERE id IN (
       SELECT id FROM su_kien_bao_mat
       WHERE tao_luc < NOW() - ($1::int * INTERVAL '1 day')
       ORDER BY id
       LIMIT 1000
     )`,
    [HISTORY_DAYS],
  );
  await truyVan(
    `DELETE FROM phien_dang_nhap
     WHERE id IN (
       SELECT id FROM phien_dang_nhap
       WHERE tao_luc < NOW() - ($1::int * INTERVAL '1 day')
       ORDER BY tao_luc
       LIMIT 1000
     )`,
    [HISTORY_DAYS],
  );
  await truyVan(
    `DELETE FROM gioi_han_dang_nhap
     WHERE khoa_bam IN (
       SELECT khoa_bam FROM gioi_han_dang_nhap
       WHERE cap_nhat_luc < NOW() - INTERVAL '1 day'
       LIMIT 1000
     )`,
    [],
  );
}

function khoiDongDonDepBaoMat() {
  let running = false;
  const run = async () => {
    if (running) return;
    running = true;
    try {
      await donDepDuLieuBaoMat();
    } catch (error) {
      console.error('Auth data cleanup failed:', {
        code: error?.code ?? null,
        name: error?.name ?? 'Error',
      });
    } finally {
      running = false;
    }
  };
  void run();
  const timer = setInterval(run, 24 * 60 * 60 * 1000);
  timer.unref();
  return timer;
}

module.exports = {
  thongTinDangNhap,
  kiemTraGioiHan,
  ghiNhanDangNhapThatBai,
  xoaGioiHanTheoTaiKhoan,
  khoiDongDonDepBaoMat,
};
