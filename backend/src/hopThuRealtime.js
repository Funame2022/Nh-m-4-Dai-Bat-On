const DUONG_DAN_HOP_THU = '/api/thong-bao/ws';

let kenhHienTai = null;

function datKenhHopThu(kenh) {
  kenhHienTai = kenh;
}

function phatHopThu(nguoiNhanIds) {
  if (!kenhHienTai) return;
  kenhHienTai.phatThayDoi(nguoiNhanIds);
}

function baoThayDoiHopThu(client, nguoiNhanIds) {
  const ids = [...new Set((nguoiNhanIds ?? []).map(Number))].filter(
    (id) => Number.isSafeInteger(id) && id > 0,
  );
  if (ids.length === 0) return;
  // Trong giao dịch chỉ phát sau COMMIT để rollback không báo nhầm.
  if (Array.isArray(client?.sauCommit)) {
    client.sauCommit.push(() => phatHopThu(ids));
    return;
  }
  phatHopThu(ids);
}

module.exports = { DUONG_DAN_HOP_THU, datKenhHopThu, phatHopThu, baoThayDoiHopThu };
