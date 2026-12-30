const {
  DRIVER_DOCUMENT_LABELS,
} = require('./driverDocumentWorkflow');
const { SU_KIEN } = require('./thongBaoCatalog');
const { taoThongBaoHeThong } = require('./thongBaoHeThong');

const POLL_INTERVAL_MS = 6 * 60 * 60 * 1000;

function mocCanhBao(soNgayConLai) {
  if (!Number.isInteger(soNgayConLai)) return null;
  if (soNgayConLai <= 0) return 0;
  if (soNgayConLai <= 7) return 7;
  if (soNgayConLai <= 30) return 30;
  if (soNgayConLai <= 60) return 60;
  return null;
}

async function xuLyCanhBaoHetHan({ pool, notify = taoThongBaoHeThong }) {
  const client = await pool.connect();
  const afterCommit = [];
  client.sauCommit = afterCommit;
  try {
    await client.query('BEGIN');
    const candidates = await client.query(`
      SELECT driver.id AS tai_xe_id, driver.nguoi_dung_id,
        driver.trang_thai_ho_so, document.id AS tai_lieu_id,
        document.loai_tai_lieu, version.id AS phien_ban_tai_lieu_id,
        (CASE document.loai_tai_lieu
          WHEN 'CCCD_TREN' THEN driver.han_cccd
          WHEN 'GPLX_TREN' THEN driver.han_gplx
          ELSE document.han_su_dung
        END)::text AS han_su_dung,
        (
          CASE document.loai_tai_lieu
            WHEN 'CCCD_TREN' THEN driver.han_cccd
            WHEN 'GPLX_TREN' THEN driver.han_gplx
            ELSE document.han_su_dung
          END
          - (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
        )::int AS so_ngay_con_lai
      FROM tai_xe driver
      JOIN tai_xe_ho_so_tai_lieu document
        ON document.tai_xe_id = driver.id
      JOIN tai_xe_ho_so_tai_lieu_phien_ban version
        ON version.id = document.phien_ban_hien_tai_id
      WHERE driver.trang_thai_ho_so IN ('ACTIVE', 'DAT')
        AND document.da_xoa_luc IS NULL
        AND document.loai_tai_lieu IN (
          'CCCD_TREN', 'GPLX_TREN', 'KHAM_SUCKHOE', 'XET_NGHIEM_MA_TUY'
        )
        AND CASE document.loai_tai_lieu
          WHEN 'CCCD_TREN' THEN driver.han_cccd
          WHEN 'GPLX_TREN' THEN driver.han_gplx
          ELSE document.han_su_dung
        END IS NOT NULL
        AND CASE document.loai_tai_lieu
          WHEN 'CCCD_TREN' THEN driver.han_cccd
          WHEN 'GPLX_TREN' THEN driver.han_gplx
          ELSE document.han_su_dung
        END <= (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date + 60
      ORDER BY driver.id, document.id
    `);

    let createdCount = 0;
    for (const candidate of candidates.rows) {
      const days = Number(candidate.so_ngay_con_lai);
      const milestone = mocCanhBao(days);
      if (milestone == null) continue;
      const inserted = await client.query(`
        INSERT INTO tai_xe_ho_so_canh_bao (
          tai_xe_id, tai_lieu_id, phien_ban_tai_lieu_id,
          han_su_dung, moc_canh_bao
        ) VALUES ($1, $2, $3, $4, $5)
        ON CONFLICT (phien_ban_tai_lieu_id, han_su_dung, moc_canh_bao)
        DO NOTHING
        RETURNING id
      `, [
        candidate.tai_xe_id,
        candidate.tai_lieu_id,
        candidate.phien_ban_tai_lieu_id,
        candidate.han_su_dung,
        milestone,
      ]);
      const alert = inserted.rows[0];
      if (!alert) continue;
      createdCount += 1;

      const managers = await client.query(`
        SELECT id FROM nguoi_dung
        WHERE vai_tro = 'QUAN_LY' AND dang_hoat_dong = TRUE
      `);
      const daysText = days <= 0
        ? 'đã hết hạn'
        : `còn hạn ${days} ngày`;
      await notify(client, {
        nguoiNhanIds: [
          candidate.nguoi_dung_id,
          ...managers.rows.map((row) => row.id),
        ],
        loaiSuKien: SU_KIEN.DRIVER_DOCUMENT_EXPIRING,
        tieuDe: days <= 0
          ? 'Giấy tờ tài xế đã hết hạn'
          : 'Giấy tờ tài xế sắp hết hạn',
        noiDung: `${DRIVER_DOCUMENT_LABELS[candidate.loai_tai_lieu] || candidate.loai_tai_lieu} ${daysText}.`,
        duLieu: {
          taiXeId: Number(candidate.tai_xe_id),
          taiLieuId: Number(candidate.tai_lieu_id),
          loaiTaiLieu: candidate.loai_tai_lieu,
          hanSuDung: String(candidate.han_su_dung).slice(0, 10),
          soNgayConLai: days,
        },
        khoaChongTrung: `driver-document-expiry:${alert.id}`,
      });

      if (
        days <= 0 &&
        ['ACTIVE', 'DAT'].includes(candidate.trang_thai_ho_so)
      ) {
        const suspended = await client.query(`
          UPDATE tai_xe
          SET trang_thai_ho_so = 'SUSPENDED',
              ho_so_ly_do = 'Giấy tờ bắt buộc đã hết hạn.',
              ho_so_phien_ban = ho_so_phien_ban + 1,
              ho_so_cap_nhat_luc = NOW()
          WHERE id = $1 AND trang_thai_ho_so IN ('ACTIVE', 'DAT')
          RETURNING nguoi_dung_id
        `, [candidate.tai_xe_id]);
        if (suspended.rows[0]) {
          await client.query(`
            UPDATE nguoi_dung
            SET dang_hoat_dong = FALSE,
                auth_version = auth_version + 1
            WHERE id = $1 AND dang_hoat_dong = TRUE
          `, [suspended.rows[0].nguoi_dung_id]);
          await client.query(`
            INSERT INTO tai_xe_ho_so_audit
              (tai_xe_id, su_kien, chi_tiet)
            VALUES ($1, 'TAM_KHOA', jsonb_build_object(
              'lyDo', 'Giấy tờ bắt buộc đã hết hạn.',
              'loaiTaiLieu', $2,
              'hanSuDung', $3
            ))
          `, [
            candidate.tai_xe_id,
            candidate.loai_tai_lieu,
            String(candidate.han_su_dung).slice(0, 10),
          ]);
        }
      }
    }
    await client.query('COMMIT');
    for (const callback of afterCommit.splice(0)) {
      try {
        callback();
      } catch (error) {
        console.error('Lỗi phát thay đổi hộp thư sau commit:', error.message);
      }
    }
    return createdCount;
  } catch (error) {
    afterCommit.length = 0;
    await client.query('ROLLBACK');
    throw error;
  } finally {
    delete client.sauCommit;
    client.release();
  }
}

function doi(ms, signal) {
  return new Promise((resolve) => {
    if (signal?.aborted) return resolve();
    const timer = setTimeout(done, ms);
    function done() {
      clearTimeout(timer);
      signal?.removeEventListener('abort', done);
      resolve();
    }
    signal?.addEventListener('abort', done, { once: true });
  });
}

async function chayWorker({ pool, signal, interval = POLL_INTERVAL_MS }) {
  while (!signal?.aborted) {
    try {
      const created = await xuLyCanhBaoHetHan({ pool });
      if (created > 0) console.info(`Đã tạo ${created} cảnh báo hồ sơ tài xế.`);
    } catch (error) {
      console.error('Không chạy được kiểm tra hạn giấy tờ tài xế:', error.message);
    }
    await doi(interval, signal);
  }
}

if (require.main === module) {
  const { pool } = require('./db');
  const { apDungMigrations } = require('./migrations');
  const controller = new AbortController();
  process.once('SIGINT', () => controller.abort());
  process.once('SIGTERM', () => controller.abort());
  (async () => {
    await apDungMigrations(pool);
    await chayWorker({ pool, signal: controller.signal });
    await pool.end();
  })().catch((error) => {
    console.error('Không khởi động được worker cảnh báo hạn hồ sơ:', error.message);
    process.exitCode = 1;
  });
}

module.exports = { mocCanhBao, xuLyCanhBaoHetHan, chayWorker };
