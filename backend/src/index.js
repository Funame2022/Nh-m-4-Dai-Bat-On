require('dotenv').config();
const express = require('express');
const cors = require('cors');
const http = require('node:http');
const { truyVan, pool } = require('./db');
const { ganKenhGiamSat } = require('./giamSatSocket');
const { apDungMigrations } = require('./migrations');
const { ganMaLoiChoPhanHoi, guiLoi } = require('./apiErrors');
const { batDauOutboxNeuCauHinh } = require('./outboxWorker');
const { batDauWorkerCanhBao } = require('./routeAlertWorker');
const { khoiDongDonDepBaoMat } = require('./authSecurity');
const { khoiTaoDatabaseDemo } = require('./demoDatabaseBootstrap');

const app = express();
const trustProxyHops = process.env.TRUST_PROXY_HOPS === undefined
  ? (process.env.NODE_ENV === 'production' ? 1 : 0)
  : Number(process.env.TRUST_PROXY_HOPS);
if (
  !Number.isInteger(trustProxyHops) ||
  trustProxyHops < 0 ||
  trustProxyHops > 5
) {
  throw new Error('TRUST_PROXY_HOPS phải là số nguyên từ 0 đến 5');
}
app.set('trust proxy', trustProxyHops);
app.disable('x-powered-by');
app.use(cors());
app.use(express.json());
app.use(ganMaLoiChoPhanHoi);

app.get('/health', async (req, res) => {
  try {
    await truyVan('SELECT 1');
    res.status(200).json({ status: 'OK', db: 'Connected', project: 'De 7 - Xe Truong - Nhom 4' });
  } catch (err) {
    console.error('Health check database failed:', {
      code: err?.code ?? null,
      name: err?.name ?? 'Error',
    });
    res.status(500).json({
      status: 'ERROR',
      maLoi: 'LOI_HE_THONG',
      loi: 'Không thể kiểm tra trạng thái máy chủ.',
    });
  }
});

app.use('/api/auth', require('./routes/auth'));
app.use('/api/quan-ly/dia-diem', require('./routes/goongMaps'));
app.use('/api/quan-ly', require('./routes/quanLy'));
app.use('/api/quan-ly/tai-xe', require('./routes/hoSoTaiXe'));
app.use('/api/van-hanh', require('./routes/vanHanh'));
app.use('/api/phu-huynh', require('./routes/phuHuynh'));
app.use('/api/phu-huynh', require('./routes/thongBao'));
app.use('/api/thong-bao', require('./routes/thongBaoChung'));
app.get('/', (req, res) => {
  res.json({
    name: 'BusCare API - De 07 (Nhom Tu Dai Bat On)',
    version: '1.0.0',
    status: 'Live'
  });
});
app.use('/api', (req, res) =>
  guiLoi(res, 404, 'KHONG_TIM_THAY', 'Không tìm thấy API được yêu cầu.'),
);
app.use((error, req, res, next) => {
  if (res.headersSent) return next(error);
  const laLoiDuLieu = error?.type === 'entity.parse.failed';
  const trangThai = laLoiDuLieu ? 400 : 500;
  console.error('Request failed:', error?.message);
  return guiLoi(
    res,
    trangThai,
    laLoiDuLieu ? 'DU_LIEU_KHONG_HOP_LE' : 'LOI_HE_THONG',
    laLoiDuLieu
      ? 'Nội dung yêu cầu không phải JSON hợp lệ.'
      : 'Máy chủ gặp lỗi. Vui lòng thử lại sau.',
  );
});
const PORT = process.env.PORT || 3000;
const HOST = process.env.HOST || '0.0.0.0';
const server = http.createServer(app);
ganKenhGiamSat(server);
Promise.resolve()
  .then(() => khoiTaoDatabaseDemo())
  .then(() => apDungMigrations(pool))
  .then(() => {
    batDauOutboxNeuCauHinh(pool);
    batDauWorkerCanhBao(pool);
    khoiDongDonDepBaoMat();
    server.listen(PORT, HOST, () => console.log('Server dang chay tai ' + HOST + ':' + PORT));
  })
  .catch(async (error) => {
    console.error('Khong the cap nhat co so du lieu:', error.message);
    await pool.end();
    process.exitCode = 1;
  });
