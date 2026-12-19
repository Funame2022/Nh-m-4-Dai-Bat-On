require('dotenv').config();
const express = require('express');
const cors = require('cors');
const http = require('node:http');
const { truyVan, pool } = require('./db');
const { ganKenhGiamSat } = require('./giamSatSocket');
const { apDungMigrations } = require('./migrations');
const { ganMaLoiChoPhanHoi, guiLoi } = require('./apiErrors');
const { batDauOutboxNeuCauHinh } = require('./outboxWorker');
const { taoGpsMatWorker } = require('./canhBaoGps');

const app = express();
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
const server = http.createServer(app);
ganKenhGiamSat(server);
const gpsMatWorker = taoGpsMatWorker({ dbPool: pool });
server.on('close', () => gpsMatWorker.stop());
apDungMigrations(pool)
  .then(() => {
    batDauOutboxNeuCauHinh(pool);
    gpsMatWorker.start();
    server.listen(PORT, () => console.log('Server dang chay tai cong ' + PORT));
  })
  .catch(async (error) => {
    console.error('Khong the cap nhat co so du lieu:', error.message);
    await pool.end();
    process.exitCode = 1;
  });
