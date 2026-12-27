const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  decodeSegments,
  haversineMeters,
  buildRouteIndex,
  projectPointToRoute,
  distanceAlongRouteToPoint,
} = require('../src/routeGeometry');

test('decodeSegments bỏ đoạn hỏng và vẫn giữ các đoạn hợp lệ', () => {
  const segments = decodeSegments([
    [
      { viDo: 10.0, kinhDo: 106.0 },
      { viDo: 10.001, kinhDo: 106.0 },
    ],
    'khong-phai-polyline',
    [{ viDo: 10, kinhDo: 106 }],
    [{ viDo: 200, kinhDo: 106 }, { viDo: 10, kinhDo: 106 }],
  ]);
  assert.equal(segments.length, 1);
  assert.equal(segments[0].length, 2);
});

test('projectPointToRoute tính cross-track và tiến độ dọc tuyến', () => {
  const segments = [[
    { viDo: 10.0, kinhDo: 106.0 },
    { viDo: 10.001, kinhDo: 106.0 },
    { viDo: 10.001, kinhDo: 106.002 },
  ]];
  const total = haversineMeters(
    { viDo: 10.0, kinhDo: 106.0 },
    { viDo: 10.001, kinhDo: 106.0 },
  ) + haversineMeters(
    { viDo: 10.001, kinhDo: 106.0 },
    { viDo: 10.001, kinhDo: 106.002 },
  );
  const index = buildRouteIndex(segments);
  assert.ok(Math.abs(index.totalMeters - total) < 0.5);

  const between = projectPointToRoute({ viDo: 10.0005, kinhDo: 106.0002 }, segments);
  assert.ok(between);
  assert.ok(between.distanceMeters > 15 && between.distanceMeters < 25);
  assert.ok(between.progressMeters > 40 && between.progressMeters < 70);
  assert.equal(between.segmentIndex, 0);

  const corner = projectPointToRoute({ viDo: 10.001, kinhDo: 106.0 }, segments);
  assert.ok(corner.progressMeters > 100);
  assert.ok(corner.progressMeters < 130);
});

test('distanceAlongRouteToPoint dùng chiều tiến độ theo tuyến, không lùi về đường thẳng', () => {
  const segments = [[
    { viDo: 10.0, kinhDo: 106.0 },
    { viDo: 10.001, kinhDo: 106.0 },
    { viDo: 10.001, kinhDo: 106.002 },
  ]];
  const from = { viDo: 10.0002, kinhDo: 106.0 };
  const to = { viDo: 10.001, kinhDo: 106.0015 };
  const along = distanceAlongRouteToPoint(from, to, segments);
  assert.ok(along > 200);
});

test('projectPointToRoute giới hạn tiến độ không nhảy về đoạn cũ khi tuyến quay gần nhau', () => {
  const segments = [
    [
      { viDo: 10.0, kinhDo: 106.0 },
      { viDo: 10.01, kinhDo: 106.0 },
    ],
    [
      { viDo: 10.01, kinhDo: 106.0 },
      { viDo: 10.0, kinhDo: 106.0 },
    ],
  ];
  const midpoint = { viDo: 10.005, kinhDo: 106.0 };

  const khongGioiHan = projectPointToRoute(midpoint, segments);
  assert.equal(khongGioiHan.segmentIndex, 0);
  assert.ok(khongGioiHan.progressMeters < 700);

  const coTienDo = projectPointToRoute(midpoint, segments, {
    previousProgressMeters: 1500,
    allowBacktrackMeters: 100,
    maxForwardMeters: 5000,
  });
  assert.equal(coTienDo.segmentIndex, 1);
  assert.ok(coTienDo.progressMeters > 1400);
  assert.ok(coTienDo.progressMeters < 1800);
  assert.notEqual(coTienDo.vuotRangBuocTienDo, true);
});

test('projectPointToRoute đánh dấu vượt ràng buộc khi không có đoạn nào trong vùng tiến độ', () => {
  const segments = [[
    { viDo: 10.0, kinhDo: 106.0 },
    { viDo: 10.01, kinhDo: 106.0 },
  ]];
  const match = projectPointToRoute(
    { viDo: 10.005, kinhDo: 106.0 },
    segments,
    { previousProgressMeters: 100, allowBacktrackMeters: 10, maxForwardMeters: 50 },
  );
  assert.equal(match.vuotRangBuocTienDo, true);
});
