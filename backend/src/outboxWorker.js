const { guiThongBao } = require('./firebaseMessaging');

const LOI_FID_VINH_VIEN = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/invalid-recipient',
  'UNREGISTERED',
  'NotRegistered',
  'NOT_REGISTERED',
  'InvalidRegistration',
  'MismatchSenderId',
]);

function laLoiVinhVien(error) {
  const code = String(error?.code || error?.errorInfo?.code || '').trim();
  if (LOI_FID_VINH_VIEN.has(code)) return true;
  const message = String(error?.message || '').trim();
  return LOI_FID_VINH_VIEN.has(message) || /\b(NotRegistered|UNREGISTERED)\b/i.test(message);
}

function tinhThoiGianCho(soLanThu) {
  const lan = Math.max(1, Number(soLanThu) || 1);
  return Math.min(60 * 2 ** (lan - 1), 3600);
}

function taoOutboxWorker({
  pool,
  gui = guiThongBao,
  intervalMs = 5000,
  maxAttempts = 5,
  logger = console,
}) {
  let timer = null;
  let running = false;

  async function xuLyMotLo() {
    await pool.query(`
      UPDATE thong_bao_outbox SET trang_thai = 'PENDING', cap_nhat_luc = NOW()
      WHERE trang_thai = 'PROCESSING' AND cap_nhat_luc < NOW() - INTERVAL '5 minutes'
    `);
    await pool.query(`
      UPDATE thong_bao_gui SET trang_thai = 'PENDING', cap_nhat_luc = NOW()
      WHERE trang_thai = 'PROCESSING' AND cap_nhat_luc < NOW() - INTERVAL '5 minutes'
    `);

    const outbox = await pool.query(`
      WITH picked AS (
        SELECT id FROM thong_bao_outbox
        WHERE trang_thai = 'PENDING' AND lan_thu_tiep_luc <= NOW()
        ORDER BY id
        LIMIT 20
        FOR UPDATE SKIP LOCKED
      )
      UPDATE thong_bao_outbox o
      SET trang_thai = 'DISPATCHED', cap_nhat_luc = NOW()
      FROM picked
      WHERE o.id = picked.id
      RETURNING o.id, o.nguoi_nhan_id, o.ung_dung
    `);

    for (const row of outbox.rows ?? []) {
      await pool.query(`
        INSERT INTO thong_bao_gui (outbox_id, thiet_bi_id, trang_thai, lan_thu_tiep_luc)
        SELECT $1, id, 'PENDING', NOW()
        FROM thiet_bi_thong_bao
        WHERE nguoi_dung_id = $2 AND ung_dung = $3 AND dang_hoat_dong = TRUE
        ON CONFLICT (outbox_id, thiet_bi_id) DO NOTHING
      `, [row.id, row.nguoi_nhan_id, row.ung_dung]);
      await pool.query(`
        UPDATE thong_bao_outbox o
        SET trang_thai = 'SENT', gui_luc = NOW(), cap_nhat_luc = NOW()
        WHERE o.id = $1
          AND NOT EXISTS (
            SELECT 1 FROM thong_bao_gui g WHERE g.outbox_id = o.id
          )
      `, [row.id]);
    }

    const deliveries = await pool.query(`
      WITH picked AS (
        SELECT id FROM thong_bao_gui
        WHERE trang_thai = 'PENDING' AND lan_thu_tiep_luc <= NOW()
        ORDER BY id
        LIMIT 100
        FOR UPDATE SKIP LOCKED
      )
      UPDATE thong_bao_gui g
      SET trang_thai = 'PROCESSING', cap_nhat_luc = NOW()
      FROM picked
      WHERE g.id = picked.id
      RETURNING g.id, g.so_lan_thu,
        (SELECT payload FROM thong_bao_outbox o WHERE o.id = g.outbox_id) AS payload,
        (SELECT fid FROM thiet_bi_thong_bao d WHERE d.id = g.thiet_bi_id) AS fid,
        (SELECT loai_dinh_danh FROM thiet_bi_thong_bao d WHERE d.id = g.thiet_bi_id) AS loai_dinh_danh
    `);

    for (const delivery of deliveries.rows ?? []) {
      try {
        await gui({
          fid: delivery.fid,
          loaiDinhDanh: delivery.loai_dinh_danh,
          payload: delivery.payload,
        });
        await pool.query(`
          UPDATE thong_bao_gui
          SET trang_thai = 'SENT', gui_luc = NOW(), loi_cuoi = NULL, cap_nhat_luc = NOW()
          WHERE id = $1
        `, [delivery.id]);
      } catch (error) {
        const attempts = Number(delivery.so_lan_thu || 0) + 1;
        const message = String(error?.message || error).slice(0, 500);
        if (laLoiVinhVien(error)) {
          await pool.query(`
            UPDATE thong_bao_gui
            SET trang_thai = 'FAILED', so_lan_thu = $2, loi_cuoi = $3, cap_nhat_luc = NOW()
            WHERE id = $1
          `, [delivery.id, attempts, message]);
          await pool.query(`
            UPDATE thiet_bi_thong_bao SET dang_hoat_dong = FALSE, cap_nhat_luc = NOW()
            WHERE fid = $1
          `, [delivery.fid]);
        } else if (attempts >= maxAttempts) {
          await pool.query(`
            UPDATE thong_bao_gui
            SET trang_thai = 'FAILED', so_lan_thu = $2, loi_cuoi = $3, cap_nhat_luc = NOW()
            WHERE id = $1
          `, [delivery.id, attempts, message]);
        } else {
          const delay = tinhThoiGianCho(attempts);
          await pool.query(`
            UPDATE thong_bao_gui
            SET trang_thai = 'PENDING', so_lan_thu = $2, loi_cuoi = $3,
                lan_thu_tiep_luc = NOW() + ($4 * INTERVAL '1 second'),
                cap_nhat_luc = NOW()
            WHERE id = $1
          `, [delivery.id, attempts, message, delay]);
        }
      }
    }

    await pool.query(`
      UPDATE thong_bao_outbox o
      SET trang_thai = CASE
            WHEN NOT EXISTS (
              SELECT 1 FROM thong_bao_gui g
              WHERE g.outbox_id = o.id AND g.trang_thai IN ('PENDING', 'PROCESSING')
            ) THEN CASE
              WHEN EXISTS (
                SELECT 1 FROM thong_bao_gui g WHERE g.outbox_id = o.id AND g.trang_thai = 'SENT'
              ) AND EXISTS (
                SELECT 1 FROM thong_bao_gui g
                WHERE g.outbox_id = o.id AND g.trang_thai = 'FAILED'
              ) THEN 'PARTIAL'
              WHEN EXISTS (
                SELECT 1 FROM thong_bao_gui g WHERE g.outbox_id = o.id AND g.trang_thai = 'SENT'
              ) THEN 'SENT'
              WHEN NOT EXISTS (
                SELECT 1 FROM thong_bao_gui g WHERE g.outbox_id = o.id
              ) THEN 'SENT'
              ELSE 'FAILED'
            END
            ELSE 'DISPATCHED'
          END,
          loi_cuoi = (
            SELECT LEFT(string_agg(DISTINCT g.loi_cuoi, '; '), 500)
            FROM thong_bao_gui g
            WHERE g.outbox_id = o.id
              AND g.trang_thai = 'FAILED'
              AND g.loi_cuoi IS NOT NULL
          ),
          gui_luc = CASE
            WHEN NOT EXISTS (
              SELECT 1 FROM thong_bao_gui g
              WHERE g.outbox_id = o.id AND g.trang_thai IN ('PENDING', 'PROCESSING')
            ) THEN COALESCE(gui_luc, NOW())
            ELSE gui_luc
          END,
          cap_nhat_luc = NOW()
      WHERE o.trang_thai = 'DISPATCHED'
    `);
  }

  async function pollOnce() {
    if (running) return false;
    running = true;
    try {
      await xuLyMotLo();
      return true;
    } catch (error) {
      logger.error?.('Outbox worker error:', error?.message || error);
      return false;
    } finally {
      running = false;
    }
  }

  return {
    pollOnce,
    start() {
      if (timer) return;
      timer = setInterval(() => {
        void pollOnce();
      }, intervalMs);
      timer.unref?.();
      void pollOnce();
    },
    stop() {
      if (timer) clearInterval(timer);
      timer = null;
    },
  };
}

function batDauOutboxNeuCauHinh(pool, env = process.env, options = {}) {
  const { docCauHinhFirebase } = require('./firebaseMessaging');
  const cfg = docCauHinhFirebase(env);
  if (!cfg) {
    console.warn('Thong bao day: chua cau hinh Firebase, outbox worker khong chay.');
    return null;
  }
  const worker = taoOutboxWorker({ pool, ...options });
  worker.start();
  return worker;
}

module.exports = {
  laLoiVinhVien,
  tinhThoiGianCho,
  taoOutboxWorker,
  batDauOutboxNeuCauHinh,
};
