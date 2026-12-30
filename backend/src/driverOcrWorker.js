const { randomUUID } = require('node:crypto');
const {
  taiObjectDaXacMinh,
} = require('./staffCredentialStorage');

const POLL_INTERVAL_MS = 1500;
const LEASE_SECONDS = 180;
const MAX_ATTEMPTS = 5;
const ALLOWED_FIELDS = new Set([
  'ho_ten',
  'ngay_sinh',
  'que_quan',
  'dia_chi_thuong_tru',
  'ma_cccd',
  'han_cccd',
  'ngay_cap_cccd',
  'so_gplx',
  'hang_gplx',
  'ngay_cap_gplx',
  'han_gplx',
  'ngay_kham_suc_khoe',
  'han_kham_suc_khoe',
  'ngay_lay_mau',
  'ngay_ky_xet_nghiem',
  'han_xet_nghiem',
]);
const REQUIRED_FIELDS_BY_DOCUMENT = Object.freeze({
  CCCD_TREN: ['ho_ten', 'ngay_sinh', 'ma_cccd', 'han_cccd'],
  CCCD_DUOI: ['que_quan', 'dia_chi_thuong_tru'],
  GPLX_TREN: ['so_gplx', 'hang_gplx', 'ngay_cap_gplx', 'han_gplx'],
  GPLX_DUOI: ['so_gplx', 'hang_gplx', 'han_gplx'],
  KHAM_SUCKHOE: ['ngay_kham_suc_khoe', 'han_kham_suc_khoe'],
  XET_NGHIEM_MA_TUY: ['ngay_lay_mau', 'ngay_ky_xet_nghiem'],
  BIEN_BAN_NONG_DO_CON: ['ngay_ky_xet_nghiem'],
});
const HIGH_RISK_FIELDS = new Set([
  'ma_cccd',
  'so_gplx',
  'ngay_sinh',
  'han_cccd',
  'ngay_cap_cccd',
  'ngay_kham_suc_khoe',
  'ngay_cap_gplx',
  'han_gplx',
  'han_kham_suc_khoe',
  'ngay_lay_mau',
  'ngay_ky_xet_nghiem',
  'han_xet_nghiem',
]);
const QUALITY_ISSUES = new Set([
  'BLUR',
  'GLARE',
  'CROPPED',
  'LOW_RESOLUTION',
  'ROTATED',
  'MISSING_SIDE',
  'UNREADABLE',
  'UNSUPPORTED',
]);

function qualityStatusForIssues(issues) {
  const codes = new Set((issues || []).map((issue) => issue?.code));
  if (codes.has('BLUR')) return 'BLURRY';
  if (codes.has('GLARE')) return 'GLARE';
  if (codes.has('CROPPED') || codes.has('MISSING_SIDE')) return 'CROP_MISSING';
  if (codes.has('UNREADABLE') || codes.has('UNSUPPORTED')) return 'OCR_FAILED';
  return 'OUT_OF_FOCUS';
}

async function luuExtractionFields(client, job, fields, qualityStatus, providerModel = null) {
  for (const [fieldName, candidate] of Object.entries(fields || {})) {
    const status = candidate?.status;
    const manualRequired = status === 'MANUAL_REQUIRED';
    await client.query(`
      INSERT INTO tai_xe_ho_so_ocr_extraction
        (ocr_job_id, tai_xe_id, tai_lieu_id, phien_ban_tai_lieu_id,
         ten_truong, gia_tri_tho, gia_tri_chuan_hoa, source_type,
         is_manual_override, confidence_score, quality_status,
         fallback_required, fallback_reason, provider_model)
      VALUES ($1, $2, $3, $4, $5, $6, NULL, 'OCR', FALSE,
              $7, $8, $9, $10, $11)
    `, [
      job.id,
      job.tai_xe_id,
      job.tai_lieu_id,
      job.phien_ban_tai_lieu_id,
      fieldName,
      typeof candidate?.value === 'string' ? candidate.value : null,
      Number.isFinite(candidate?.confidence) ? candidate.confidence : null,
      manualRequired ? 'MANUAL_REQUIRED' : qualityStatus,
      manualRequired,
      manualRequired
        ? 'Độ tin cậy hoặc dữ liệu OCR không đạt ngưỡng; cần nhập tay.'
        : null,
      providerModel,
    ]);
  }
}

function cauHinhOcr(env = process.env) {
  const rawUrl = (env.DRIVER_OCR_PRIVATE_URL || '').trim();
  const token = (env.DRIVER_OCR_PRIVATE_TOKEN || '').trim();
  if (!rawUrl || !token) {
    throw new Error('Thiếu cấu hình private OCR worker service.');
  }
  let url;
  try {
    url = new URL(rawUrl);
  } catch (_) {
    throw new Error('DRIVER_OCR_PRIVATE_URL không phải URL hợp lệ.');
  }
  const localHost = ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname);
  if (
    (url.protocol !== 'https:' && !(env.NODE_ENV !== 'production' && localHost && url.protocol === 'http:')) ||
    url.username ||
    url.password ||
    url.search ||
    url.hash
  ) {
    throw new Error('Private OCR endpoint phải là HTTPS, không có thông tin đăng nhập hoặc query.');
  }
  url.pathname = url.pathname.replace(/\/+$/, '');
  return { url, token };
}

function chuanHoaKetQuaChatLuong(data) {
  if (!data || !['PASS', 'FAIL'].includes(data.status)) {
    throw new Error('OCR_QUALITY_RESPONSE_INVALID');
  }
  const issues = Array.isArray(data.issues)
    ? data.issues.slice(0, 32).map((item) => ({
      code: QUALITY_ISSUES.has(item?.code) ? item.code : 'UNREADABLE',
      page: Number.isInteger(item?.page) && item.page > 0 ? item.page : null,
    }))
    : [];
  if (data.status === 'FAIL' && issues.length === 0) {
    issues.push({ code: 'UNREADABLE', page: null });
  }
  return { status: data.status, issues };
}

function chuanHoaKetQuaTruong(data, documentType) {
  if (!data || typeof data.fields !== 'object' || Array.isArray(data.fields)) {
    throw new Error('OCR_FIELDS_RESPONSE_INVALID');
  }
  const result = {};
  let requiresManual = false;
  for (const [name, candidate] of Object.entries(data.fields)) {
    if (!ALLOWED_FIELDS.has(name)) continue;
    const confidence = candidate?.confidence;
    if (
      typeof confidence !== 'number' ||
      !Number.isFinite(confidence) ||
      confidence < 0 ||
      confidence > 1
    ) {
      requiresManual = true;
      result[name] = { status: 'MANUAL_REQUIRED', confidence: null };
      continue;
    }
    const threshold = HIGH_RISK_FIELDS.has(name) ? 0.95 : 0.9;
    if (
      confidence < threshold ||
      typeof candidate.value !== 'string' ||
      candidate.value.trim().length === 0 ||
      candidate.value.length > 500
    ) {
      requiresManual = true;
      result[name] = { status: 'MANUAL_REQUIRED', confidence };
      continue;
    }
    result[name] = {
      status: 'OCR_REVIEW_REQUIRED',
      confidence,
      value: candidate.value.trim(),
    };
  }
  for (const required of REQUIRED_FIELDS_BY_DOCUMENT[documentType] || []) {
    if (!result[required]) {
      requiresManual = true;
      result[required] = { status: 'MANUAL_REQUIRED', confidence: null };
    }
  }
  return { fields: result, requiresManual };
}

async function guiYeuCauOcr(path, file, contentType, documentType, config) {
  const url = new URL(`${config.url.pathname}${path}`, config.url.origin);
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 60_000);
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${config.token}`,
        'Content-Type': contentType,
        'X-Document-Type': documentType,
      },
      body: file,
      signal: controller.signal,
    });
    if (!response.ok) throw new Error(`OCR_SERVICE_HTTP_${response.status}`);
    return await response.json();
  } catch (error) {
    if (error.name === 'AbortError') throw new Error('OCR_SERVICE_TIMEOUT');
    throw error;
  } finally {
    clearTimeout(timeout);
  }
}

async function layCongViec(client, workerId) {
  await client.query('BEGIN');
  try {
    const result = await client.query(`
      WITH candidate AS (
        SELECT id
        FROM tai_xe_ho_so_ocr_job
        WHERE trang_thai = 'QUEUED'
          OR (
            trang_thai IN ('QUALITY_CHECKING', 'OCR_PROCESSING')
            AND worker_lease_until < NOW()
          )
        ORDER BY tao_luc, id
        FOR UPDATE SKIP LOCKED
        LIMIT 1
      )
      UPDATE tai_xe_ho_so_ocr_job job
      SET trang_thai = 'QUALITY_CHECKING',
          so_lan_thu = so_lan_thu + 1,
          worker_id = $1,
          worker_lease_until = NOW() + ($2 * INTERVAL '1 second'),
          bat_dau_luc = COALESCE(bat_dau_luc, NOW()),
          cap_nhat_luc = NOW()
      FROM candidate
      WHERE job.id = candidate.id
      RETURNING job.id
    `, [workerId, LEASE_SECONDS]);
    await client.query('COMMIT');
    return result.rows[0]?.id || null;
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  }
}

async function capNhatCongViec(client, jobId, workerId, sql, params) {
  const result = await client.query(sql, [...params, jobId, workerId]);
  if (result.rowCount !== 1) {
    throw new Error('OCR_JOB_LEASE_LOST');
  }
}

async function xuLyCongViec(client, jobId, workerId, config) {
  const jobResult = await client.query(`
    SELECT job.id, job.tai_xe_id, job.tai_lieu_id,
      version.object_key, version.content_type, version.kich_thuoc,
      version.sha256, document.loai_tai_lieu
    FROM tai_xe_ho_so_ocr_job job
    JOIN tai_xe_ho_so_tai_lieu_phien_ban version
      ON version.id = job.phien_ban_tai_lieu_id
    JOIN tai_xe_ho_so_tai_lieu document
      ON document.id = job.tai_lieu_id
    WHERE job.id = $1
      AND job.worker_id = $2
      AND job.worker_lease_until > NOW()
  `, [jobId, workerId]);
  if (!jobResult.rows[0]) throw new Error('OCR_JOB_LEASE_LOST');
  const job = jobResult.rows[0];
  const file = await taiObjectDaXacMinh(
    job.object_key,
    job.content_type,
    Number(job.kich_thuoc),
    job.sha256,
  );

  const qualityResponse = await guiYeuCauOcr(
    '/v1/quality-check',
    file,
    job.content_type,
    job.loai_tai_lieu,
    config,
  );
  const quality = chuanHoaKetQuaChatLuong(qualityResponse);
  if (quality.status !== 'PASS') {
    const qualityStatus = qualityStatusForIssues(quality.issues);
    const requiredFields = REQUIRED_FIELDS_BY_DOCUMENT[job.loai_tai_lieu] || [];
    await client.query('BEGIN');
    try {
      await capNhatCongViec(client, jobId, workerId, `
        UPDATE tai_xe_ho_so_ocr_job
        SET trang_thai = 'QUALITY_FAILED',
            ket_qua_chat_luong = $1,
            ket_qua_truong = NULL,
            ma_loi = NULL,
            worker_id = NULL,
            worker_lease_until = NULL,
            hoan_tat_luc = NOW(),
            cap_nhat_luc = NOW()
        WHERE id = $2 AND worker_id = $3
        RETURNING id
      `, [quality]);
      await client.query(`
        UPDATE tai_xe_ho_so_tai_lieu_phien_ban
        SET trang_thai_chat_luong = 'KHONG_DAT', ket_qua_chat_luong = $1
        WHERE id = $2
      `, [quality, job.phien_ban_tai_lieu_id]);
      await luuExtractionFields(
        client,
        job,
        Object.fromEntries(requiredFields.map((field) => [
          field,
          { status: 'MANUAL_REQUIRED', confidence: null },
        ])),
        qualityStatus,
      );
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    }
    return;
  }

  if (job.loai_tai_lieu === 'ANH_CHAN_DUNG') {
    await client.query('BEGIN');
    try {
      await client.query(`
        UPDATE tai_xe_ho_so_tai_lieu_phien_ban
        SET trang_thai_chat_luong = 'DAT', ket_qua_chat_luong = $1
        WHERE id = $2
      `, [quality, job.phien_ban_tai_lieu_id]);
      await capNhatCongViec(client, jobId, workerId, `
        UPDATE tai_xe_ho_so_ocr_job
        SET trang_thai = 'READY_FOR_REVIEW',
            ket_qua_chat_luong = $1,
            ket_qua_truong = '{}'::jsonb,
            ma_loi = NULL,
            worker_id = NULL,
            worker_lease_until = NULL,
            hoan_tat_luc = NOW(),
            cap_nhat_luc = NOW()
        WHERE id = $2 AND worker_id = $3
        RETURNING id
      `, [quality]);
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    }
    return;
  }

  await client.query(`
    UPDATE tai_xe_ho_so_tai_lieu_phien_ban
    SET trang_thai_chat_luong = 'DAT', ket_qua_chat_luong = $1
    WHERE id = $2
  `, [quality, job.phien_ban_tai_lieu_id]);
  await client.query(`
    UPDATE tai_xe_ho_so_ocr_job
    SET trang_thai = 'OCR_PROCESSING', ket_qua_chat_luong = $1,
        cap_nhat_luc = NOW()
    WHERE id = $2 AND worker_id = $3 AND worker_lease_until > NOW()
  `, [quality, jobId, workerId]);

  const ocrResponse = await guiYeuCauOcr(
    '/v1/recognize',
    file,
    job.content_type,
    job.loai_tai_lieu,
    config,
  );
  const parsed = chuanHoaKetQuaTruong(ocrResponse, job.loai_tai_lieu);
  const status = parsed.requiresManual ? 'NEEDS_MANUAL_INPUT' : 'READY_FOR_REVIEW';
  await client.query('BEGIN');
  try {
    await luuExtractionFields(client, job, parsed.fields, 'PASSED');
    await capNhatCongViec(client, jobId, workerId, `
      UPDATE tai_xe_ho_so_ocr_job
      SET trang_thai = $1,
          ket_qua_truong = $2,
          ma_loi = NULL,
          worker_id = NULL,
          worker_lease_until = NULL,
          hoan_tat_luc = NOW(),
          cap_nhat_luc = NOW()
      WHERE id = $3 AND worker_id = $4
      RETURNING id
    `, [status, parsed.fields]);
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  }
}

async function ghiLoiCongViec(client, jobId, workerId, error) {
  await client.query(`
    UPDATE tai_xe_ho_so_ocr_job
    SET trang_thai = CASE WHEN so_lan_thu >= $1 THEN 'FAILED' ELSE 'QUEUED' END,
        ma_loi = $2,
        worker_id = NULL,
        worker_lease_until = NULL,
        cap_nhat_luc = NOW()
    WHERE id = $3 AND worker_id = $4
  `, [
    MAX_ATTEMPTS,
    String(error.message || 'OCR_WORKER_ERROR').slice(0, 64),
    jobId,
    workerId,
  ]);
}

function doi(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function chayWorker({ pool: workerPool, config, workerId = randomUUID(), signal }) {
  while (!signal?.aborted) {
    const client = await workerPool.connect();
    let jobId;
    try {
      jobId = await layCongViec(client, workerId);
      if (jobId) {
        try {
          await xuLyCongViec(client, jobId, workerId, config);
        } catch (error) {
          console.error('Không xử lý được job OCR:', {
            jobId,
            code: String(error.message || 'OCR_WORKER_ERROR').slice(0, 64),
          });
          await ghiLoiCongViec(client, jobId, workerId, error);
        }
      }
    } finally {
      client.release();
    }
    if (!jobId) await doi(POLL_INTERVAL_MS);
  }
}

if (require.main === module) {
  const { pool } = require('./db');
  const { apDungMigrations } = require('./migrations');
  const controller = new AbortController();
  process.once('SIGINT', () => controller.abort());
  process.once('SIGTERM', () => controller.abort());
  (async () => {
    const config = cauHinhOcr();
    await apDungMigrations(pool);
    await chayWorker({ pool, config, signal: controller.signal });
    await pool.end();
  })().catch((error) => {
    console.error('Không khởi động được private OCR worker:', error.message);
    process.exitCode = 1;
  });
}

module.exports = {
  ALLOWED_FIELDS,
  HIGH_RISK_FIELDS,
  cauHinhOcr,
  chuanHoaKetQuaChatLuong,
  chuanHoaKetQuaTruong,
  qualityStatusForIssues,
  layCongViec,
  xuLyCongViec,
  ghiLoiCongViec,
  chayWorker,
};
