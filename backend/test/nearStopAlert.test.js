const { test } = require('node:test');
const assert = require('node:assert/strict');
const { taoUngVienCanhBaoDiemDungGan } = require('../src/nearStopAlert');

function trackingResult(progressMeters, stopProgressMeters = 555) {
  return {
    boQua: false,
    chatLuong: 'HOP_LE',
    match: { progressMeters, distanceMeters: 20 },
    phienBan: {
      diem_dung: [
        { id: 8, ten: 'Cổng trường', progressMeters: stopProgressMeters },
      ],
    },
  };
}

test('cảnh báo dưới 500 mét, không cảnh báo ở ngưỡng 500 hoặc 501 mét', () => {
  const now = new Date('2026-12-27T07:00:00.000Z');
  const input = {
    trackingResult: trackingResult(56),
    accuracy: 15,
    isMocked: false,
    recordedAt: now.toISOString(),
    now,
  };

  assert.deepEqual(taoUngVienCanhBaoDiemDungGan(input), {
    diemDungId: 8,
    khoangCachM: 499,
  });
  assert.equal(
    taoUngVienCanhBaoDiemDungGan({
      ...input,
      trackingResult: trackingResult(55),
    }),
    null,
  );
  assert.equal(
    taoUngVienCanhBaoDiemDungGan({
      ...input,
      trackingResult: trackingResult(54),
    }),
    null,
  );
});

test('không cảnh báo với GPS cũ, kém chính xác, giả lập hoặc lệch khỏi tuyến', () => {
  const now = new Date('2026-12-27T07:00:00.000Z');
  const input = {
    trackingResult: trackingResult(55),
    accuracy: 15,
    isMocked: false,
    recordedAt: now.toISOString(),
    now,
  };

  assert.equal(
    taoUngVienCanhBaoDiemDungGan({
      ...input,
      recordedAt: '2026-12-27T06:57:00.000Z',
    }),
    null,
  );
  assert.equal(
    taoUngVienCanhBaoDiemDungGan({ ...input, accuracy: 101 }),
    null,
  );
  assert.equal(
    taoUngVienCanhBaoDiemDungGan({ ...input, isMocked: true }),
    null,
  );
  assert.equal(
    taoUngVienCanhBaoDiemDungGan({
      ...input,
      trackingResult: {
        ...trackingResult(55),
        match: { progressMeters: 55, distanceMeters: 150 },
      },
    }),
    null,
  );
});
