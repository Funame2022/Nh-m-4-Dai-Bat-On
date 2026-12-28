const jwt = require('jsonwebtoken');
const { WebSocket, WebSocketServer } = require('ws');
const { truyVan } = require('./db');
const { DUONG_DAN_HOP_THU, datKenhHopThu } = require('./hopThuRealtime');

const DUONG_DAN_QUAN_LY = '/api/quan-ly/giam-sat/ws';
const DUONG_DAN_PHU_HUYNH = '/api/phu-huynh/theo-doi/ws';
let kenhDangHoatDong;

function guiTuChoi(socket) {
  socket.end(
    'HTTP/1.1 401 Unauthorized\r\nConnection: close\r\nContent-Length: 0\r\n\r\n',
  );
}

function guiLoiHeThong(socket) {
  socket.end(
    'HTTP/1.1 503 Service Unavailable\r\nConnection: close\r\nContent-Length: 0\r\n\r\n',
  );
}

function tuChoiDuongDan(socket) {
  socket.end(
    'HTTP/1.1 404 Not Found\r\nConnection: close\r\nContent-Length: 0\r\n\r\n',
  );
}

function ganKenhGiamSat(server) {
  if (kenhDangHoatDong) {
    throw new Error('Kenh giam sat da duoc gan vao may chu');
  }

  const webSocketServer = new WebSocketServer({ noServer: true, maxPayload: 1024 });
  const xuLyNangCap = async (request, socket, head) => {
    let path;
    let url;
    try {
      url = new URL(request.url, 'http://localhost');
      path = url.pathname;
    } catch (_) {
      socket.destroy();
      return;
    }
    if (
      path !== DUONG_DAN_QUAN_LY &&
      path !== DUONG_DAN_PHU_HUYNH &&
      path !== DUONG_DAN_HOP_THU
    ) {
      tuChoiDuongDan(socket);
      return;
    }

    const authorization = request.headers.authorization || '';
    const token = authorization.startsWith('Bearer ')
      ? authorization.slice(7)
      : null;
    let nguoiDung;
    try {
      if (!token) throw new Error('Thieu token');
      nguoiDung = jwt.verify(token, process.env.JWT_SECRET);
    } catch (_) {
      guiTuChoi(socket);
      return;
    }

    try {
      const current = await truyVan(`
        SELECT vai_tro, dang_hoat_dong, auth_version
        FROM nguoi_dung
        WHERE id = $1 AND vai_tro = $2 AND dang_hoat_dong = TRUE
      `, [nguoiDung.id, nguoiDung.vaiTro]);
      const account = current.rows[0];
      if (
        !account ||
        account.dang_hoat_dong !== true ||
        account.vai_tro !== nguoiDung.vaiTro ||
        Number(account.auth_version ?? 0) !== Number(nguoiDung.authVersion ?? 0)
      ) {
        guiTuChoi(socket);
        return;
      }
    } catch (_) {
      guiLoiHeThong(socket);
      return;
    }

    let phuHuynhScope;
    let hopThuScope;
    if (path === DUONG_DAN_HOP_THU) {
      if (!Number.isSafeInteger(Number(nguoiDung.id)) || Number(nguoiDung.id) < 1) {
        guiTuChoi(socket);
        return;
      }
      hopThuScope = Number(nguoiDung.id);
    } else if (path === DUONG_DAN_QUAN_LY) {
      if (nguoiDung.vaiTro !== 'QUAN_LY') {
        guiTuChoi(socket);
        return;
      }
    } else {
      const hocSinhId = url.searchParams.get('hocSinhId');
      if (
        nguoiDung.vaiTro !== 'PHU_HUYNH' ||
        !hocSinhId ||
        !/^[1-9]\d*$/.test(hocSinhId) ||
        !Number.isSafeInteger(Number(hocSinhId))
      ) {
        guiTuChoi(socket);
        return;
      }

      try {
        const ketQua = await truyVan(`
          SELECT cd.id AS chuyen_di_id
          FROM phu_huynh_hoc_sinh phhs
          LEFT JOIN dang_ky_tuyen dk ON dk.hoc_sinh_id = phhs.hoc_sinh_id
          LEFT JOIN chuyen_di cd
            ON cd.tuyen_id = dk.tuyen_id
            AND cd.chieu = dk.chieu
            AND cd.ngay = (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
          WHERE phhs.phu_huynh_id = $1 AND phhs.hoc_sinh_id = $2
        `, [nguoiDung.id, Number(hocSinhId)]);
        if (ketQua.rows.length === 0) {
          guiTuChoi(socket);
          return;
        }
        phuHuynhScope = {
          phuHuynhId: nguoiDung.id,
          hocSinhId: Number(hocSinhId),
          chuyenIds: new Set(
            ketQua.rows
              .map((row) => Number(row.chuyen_di_id))
              .filter(Number.isSafeInteger),
          ),
        };
      } catch (_) {
        guiLoiHeThong(socket);
        return;
      }
    }

    if (socket.destroyed) return;
    webSocketServer.handleUpgrade(request, socket, head, (client) => {
      webSocketServer.emit('connection', client, request, {
        phuHuynhScope,
        hopThuScope,
        sessionId: nguoiDung.sid,
        userId: Number(nguoiDung.id),
      });
    });
  };

  const ketNoiPhuHuynh = new Map();
  const ketNoiHopThu = new Map();
  const ketNoiPhien = new Map();
  webSocketServer.on('connection', (client, _request, scope) => {
    if (scope?.phuHuynhScope) ketNoiPhuHuynh.set(client, scope.phuHuynhScope);
    if (scope?.hopThuScope) ketNoiHopThu.set(client, scope.hopThuScope);
    if (Number.isSafeInteger(scope?.userId)) {
      ketNoiPhien.set(client, {
        sessionId: scope.sessionId,
        userId: scope.userId,
      });
    }
    client.send(JSON.stringify({ type: 'connected' }));
    client.on('close', () => {
      ketNoiPhuHuynh.delete(client);
      ketNoiHopThu.delete(client);
      ketNoiPhien.delete(client);
    });
  });
  server.on('upgrade', xuLyNangCap);

  const kenh = {
    phatCapNhatGps(viTri) {
      return _phatCapNhatGps(viTri, webSocketServer, ketNoiPhuHuynh, ketNoiHopThu);
    },
    phatSuKienAdmin(type, data) {
      if (!kenhDangHoatDong) return;
      const thongDiep = JSON.stringify({ type, data });
      for (const client of webSocketServer.clients) {
        if (
          client.readyState !== WebSocket.OPEN ||
          ketNoiPhuHuynh.has(client) ||
          ketNoiHopThu.has(client)
        ) continue;
        client.send(thongDiep, (error) => {
          if (error) client.terminate();
        });
      }
    },
    phatThayDoi(nguoiNhanIds) {
      if (!kenhDangHoatDong) return;
      const nhan = new Set(nguoiNhanIds.map(Number));
      const thongDiep = JSON.stringify({ type: 'inbox_changed' });
      for (const [client, nguoiDungId] of ketNoiHopThu) {
        if (client.readyState !== WebSocket.OPEN || !nhan.has(nguoiDungId)) continue;
        client.send(thongDiep, (error) => {
          if (error) client.terminate();
        });
      }
    },
    dongCacPhien(sessionIds) {
      const sessionSet = new Set(sessionIds);
      for (const [client, session] of ketNoiPhien) {
        if (sessionSet.has(session.sessionId)) client.close(4001, 'Session revoked');
      }
    },
    dongPhienNguoiDung(userId) {
      for (const [client, session] of ketNoiPhien) {
        if (session.userId === Number(userId)) {
          client.close(4001, 'Session revoked');
        }
      }
    },
    dong() {
      server.off('upgrade', xuLyNangCap);
      for (const client of webSocketServer.clients) client.terminate();
      return new Promise((resolve) => {
        webSocketServer.close(() => {
          if (kenhDangHoatDong === kenh) {
            kenhDangHoatDong = null;
            datKenhHopThu(null);
          }
          resolve();
        });
      });
    },
  };

  kenhDangHoatDong = kenh;
  datKenhHopThu(kenh);
  return kenh;
}

async function _phatCapNhatGps(viTri, webSocketServer, ketNoiPhuHuynh, ketNoiHopThu) {
  if (!kenhDangHoatDong) return;
  const thongDiep = JSON.stringify({ type: 'gps_updated', data: viTri });
  for (const client of webSocketServer.clients) {
    if (
      client.readyState !== WebSocket.OPEN ||
      ketNoiPhuHuynh.has(client) ||
      ketNoiHopThu.has(client)
    ) continue;
    client.send(thongDiep, (error) => {
      if (error) client.terminate();
    });
  }

  if (ketNoiPhuHuynh.size === 0) return;
  let nguoiNhan;
  try {
    const ketQua = await truyVan(`
      SELECT DISTINCT phhs.phu_huynh_id, phhs.hoc_sinh_id
      FROM chuyen_di cd
      JOIN dang_ky_tuyen dk ON dk.tuyen_id = cd.tuyen_id AND dk.chieu = cd.chieu
      JOIN phu_huynh_hoc_sinh phhs ON phhs.hoc_sinh_id = dk.hoc_sinh_id
      WHERE cd.id = $1
        AND cd.ngay = (NOW() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
        AND NOT EXISTS (
          SELECT 1 FROM diem_danh dd
          WHERE dd.chuyen_di_id = cd.id
            AND dd.hoc_sinh_id = dk.hoc_sinh_id
            AND dd.su_kien = 'XUONG_XE'
        )
    `, [viTri.chuyen_di_id]);
    nguoiNhan = new Set(
      ketQua.rows.map((row) => `${row.phu_huynh_id}:${row.hoc_sinh_id}`),
    );
  } catch (_) {
    return;
  }

  for (const [client, scope] of ketNoiPhuHuynh) {
    if (
      client.readyState !== WebSocket.OPEN ||
      !scope.chuyenIds.has(Number(viTri.chuyen_di_id)) ||
      !nguoiNhan.has(`${scope.phuHuynhId}:${scope.hocSinhId}`)
    ) {
      continue;
    }
    client.send(thongDiep, (error) => {
      if (error) client.terminate();
    });
  }
}

function phatCapNhatGpsHienTai(viTri) {
  if (!kenhDangHoatDong) return Promise.resolve();
  return kenhDangHoatDong.phatCapNhatGps(viTri);
}

function phatSuKienAdminHienTai(type, data) {
  if (!kenhDangHoatDong) return;
  kenhDangHoatDong.phatSuKienAdmin(type, data);
}

function dongCacPhienHienTai(sessionIds) {
  if (!kenhDangHoatDong) return;
  kenhDangHoatDong.dongCacPhien(sessionIds);
}

function dongPhienNguoiDungHienTai(userId) {
  if (!kenhDangHoatDong) return;
  kenhDangHoatDong.dongPhienNguoiDung(userId);
}

module.exports = {
  ganKenhGiamSat,
  phatCapNhatGps: phatCapNhatGpsHienTai,
  phatSuKienAdmin: phatSuKienAdminHienTai,
  dongCacPhien: dongCacPhienHienTai,
  dongPhienNguoiDung: dongPhienNguoiDungHienTai,
};
