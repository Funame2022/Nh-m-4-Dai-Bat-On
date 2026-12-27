const { test } = require('node:test');
const assert = require('node:assert/strict');
const { quetMatTinHieu } = require('../src/routeAlertWorker');

function taoDb(rowChuyen) {
  const state = { incidents: [], alerts: [], nextId: 1 };
  async function query(sql, params = []) {
    if (/FROM chuyen_di cd[\s\S]*trang_thai = 'DANG_CHAY'/.test(sql)) {
      return { rows: [rowChuyen] };
    }
    if (/FROM cau_hinh_giam_sat/.test(sql)) {
      return {
        rows: [{
          corridor_mem_m: 60,
          thoi_gian_mem_s: 15,
          corridor_khan_cap_m: 120,
          thoi_gian_khan_cap_s: 10,
          nguong_phuc_hoi_m: 30,
          thoi_gian_phuc_hoi_s: 10,
          do_chinh_xac_toi_da_m: 50,
          toc_do_toi_da_km_h: 140,
          heartbeat_mat_s: 30,
          heartbeat_khan_cap_s: 90,
        }],
      };
    }
    if (/SELECT \* FROM su_vu_lech_tuyen/.test(sql)) {
      const rows = state.incidents.filter((item) => (
        Number(item.chuyen_di_id) === Number(params[0]) &&
        item.loai === params[1] &&
        params[2].includes(item.trang_thai)
      ));
      return { rows: rows.length ? [{ ...rows[rows.length - 1] }] : [] };
    }
    if (/INSERT INTO su_vu_lech_tuyen/.test(sql)) {
      const row = {
        id: state.nextId++,
        chuyen_di_id: params[0],
        loai: params[2],
        muc_do: params[3],
        trang_thai: params[4],
        du_lieu: JSON.parse(params[12]),
      };
      state.incidents.push(row);
      return { rows: [{ ...row }] };
    }
    if (/UPDATE su_vu_lech_tuyen SET/.test(sql)) {
      const id = Number(params[params.length - 1]);
      const row = state.incidents.find((item) => item.id === id);
      if (row) {
        const keys = [...sql.matchAll(/(\w+)\s*=\s*\$(\d+)/g)];
        for (const match of keys) {
          const key = match[1];
          const value = params[Number(match[2]) - 1];
          row[key] = key === 'du_lieu' ? JSON.parse(value) : value;
        }
      }
      return { rows: row ? [{ ...row }] : [] };
    }
    if (/INSERT INTO canh_bao_van_hanh/.test(sql)) {
      const exists = state.alerts.find((item) => item.khoa_chong_trung === params[5]);
      if (exists) return { rows: [] };
      const row = {
        id: state.alerts.length + 1,
        su_vu_id: params[0],
        muc_do: params[2],
        khoa_chong_trung: params[5],
      };
      state.alerts.push(row);
      return { rows: [row] };
    }
    return { rows: [] };
  }
  return { db: { query }, state };
}

test('worker phát cảnh báo mất tín hiệu và không lặp cùng mức', async () => {
  const now = new Date('2026-12-27T02:00:00.000Z');
  const row = {
    id: 7,
    tuyen_id: 4,
    bat_dau_luc: '2026-12-27T01:50:00.000Z',
    lan_cuoi_gps: '2026-12-27T01:59:10.000Z',
    lan_cuoi_heartbeat: null,
  };
  const { db, state } = taoDb(row);
  const first = await quetMatTinHieu(db, { now });
  assert.equal(first.length, 1);
  assert.equal(first[0].data.loai, 'MAT_TIN_HIEU');
  assert.equal(first[0].data.muc_do, 'CANH_BAO');
  assert.equal(first[0].data.trang_thai, 'CANH_BAO_MEM');

  const second = await quetMatTinHieu(db, { now });
  assert.equal(second.length, 0);
  assert.equal(state.incidents.length, 1);
  assert.equal(state.alerts.length, 1);
});

test('worker nâng mức cảnh báo mất tín hiệu khi vượt ngưỡng khẩn cấp', async () => {
  const firstNow = new Date('2026-12-27T02:00:00.000Z');
  const row = {
    id: 7,
    tuyen_id: 4,
    bat_dau_luc: '2026-12-27T01:50:00.000Z',
    lan_cuoi_gps: '2026-12-27T01:59:10.000Z',
    lan_cuoi_heartbeat: null,
  };
  const { db, state } = taoDb(row);
  await quetMatTinHieu(db, { now: firstNow });
  const escalated = await quetMatTinHieu(db, {
    now: new Date('2026-12-27T02:01:00.000Z'),
  });
  assert.equal(escalated.length, 1);
  assert.equal(escalated[0].data.muc_do, 'KHAN_CAP');
  assert.equal(escalated[0].data.trang_thai, 'CANH_BAO_KHAN_CAP');
  assert.equal(state.incidents.length, 1);
  assert.equal(state.alerts.length, 2);
});
