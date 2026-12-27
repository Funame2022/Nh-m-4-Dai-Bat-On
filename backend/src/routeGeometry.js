const EARTH_RADIUS_M = 6371000;

function decodePolyline(encoded) {
  if (typeof encoded !== 'string' || encoded.length === 0) return [];
  let index = 0;
  let latitude = 0;
  let longitude = 0;
  const points = [];
  const readValue = () => {
    let result = 0;
    let shift = 0;
    while (true) {
      if (index >= encoded.length || shift >= 35) {
        throw new Error('Ma polyline khong hop le');
      }
      const value = encoded.charCodeAt(index++) - 63;
      if (value < 0 || value > 63) {
        throw new Error('Ma polyline khong hop le');
      }
      result |= (value & 0x1f) << shift;
      shift += 5;
      if (value < 0x20) break;
    }
    return (result & 1) === 1 ? ~(result >> 1) : result >> 1;
  };
  while (index < encoded.length) {
    latitude += readValue();
    longitude += readValue();
    const viDo = latitude / 1e5;
    const kinhDo = longitude / 1e5;
    if (viDo < -90 || viDo > 90 || kinhDo < -180 || kinhDo > 180) {
      throw new Error('Toa do polyline khong hop le');
    }
    points.push({ viDo, kinhDo });
  }
  return points;
}

function laToaDoHopLe(point) {
  return point &&
    Number.isFinite(Number(point.viDo)) &&
    Number.isFinite(Number(point.kinhDo)) &&
    Number(point.viDo) >= -90 && Number(point.viDo) <= 90 &&
    Number(point.kinhDo) >= -180 && Number(point.kinhDo) <= 180;
}

function haversineMeters(a, b) {
  if (!laToaDoHopLe(a) || !laToaDoHopLe(b)) return null;
  const rad = (degrees) => (Number(degrees) * Math.PI) / 180;
  const dLat = rad(b.viDo - a.viDo);
  const dLng = rad(b.kinhDo - a.kinhDo);
  const lat1 = rad(a.viDo);
  const lat2 = rad(b.viDo);
  const h = Math.sin(dLat / 2) ** 2 +
    Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_RADIUS_M * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

function decodeSegments(segments) {
  if (!Array.isArray(segments)) return [];
  const result = [];
  for (const segment of segments) {
    if (Array.isArray(segment)) {
      const points = segment
        .filter(laToaDoHopLe)
        .map((point) => ({ viDo: Number(point.viDo), kinhDo: Number(point.kinhDo) }));
      if (points.length > 1) result.push(points);
      continue;
    }
    if (typeof segment !== 'string' || !segment) continue;
    try {
      const points = decodePolyline(segment);
      if (points.length > 1) result.push(points);
    } catch (_) {
      // Bỏ qua đoạn hỏng để không biến lỗi dữ liệu thành đường thẳng giả.
    }
  }
  return result;
}

function buildRouteIndex(segments) {
  const decoded = decodeSegments(segments);
  const lines = [];
  let total = 0;
  for (const points of decoded) {
    const parts = [];
    let segmentTotal = 0;
    for (let i = 0; i < points.length - 1; i++) {
      const start = points[i];
      const end = points[i + 1];
      const length = haversineMeters(start, end) ?? 0;
      parts.push({
        start,
        end,
        length,
        startM: total + segmentTotal,
        endM: total + segmentTotal + length,
      });
      segmentTotal += length;
    }
    lines.push({ points, parts, startM: total, endM: total + segmentTotal });
    total += segmentTotal;
  }
  return { lines, totalMeters: total };
}

function projectPointToRoute(point, segments, {
  previousProgressMeters = null,
  allowBacktrackMeters = 60,
  maxForwardMeters = 5000,
} = {}) {
  if (!laToaDoHopLe(point)) return null;
  const index = buildRouteIndex(segments);
  if (index.totalMeters <= 0) return null;
  const coTienDoTruoc = Number.isFinite(Number(previousProgressMeters));
  const tienDoTruoc = coTienDoTruoc ? Number(previousProgressMeters) : null;
  const minProgress = coTienDoTruoc
    ? Math.max(0, tienDoTruoc - Math.max(0, Number(allowBacktrackMeters) || 0))
    : null;
  const maxProgress = coTienDoTruoc
    ? Math.min(
      index.totalMeters,
      tienDoTruoc + Math.max(0, Number(maxForwardMeters) || 0),
    )
    : null;
  const query = { viDo: Number(point.viDo), kinhDo: Number(point.kinhDo) };
  const lat0 = (query.viDo * Math.PI) / 180;
  const cosLat = Math.cos(lat0) || 1;
  const toMeters = (p) => ({
    x: ((Number(p.kinhDo) - query.kinhDo) * Math.PI / 180) * EARTH_RADIUS_M * cosLat,
    y: ((Number(p.viDo) - query.viDo) * Math.PI / 180) * EARTH_RADIUS_M,
  });
  let best = null;
  for (let lineIndex = 0; lineIndex < index.lines.length; lineIndex++) {
    const line = index.lines[lineIndex];
    for (const part of line.parts) {
      const a = toMeters(part.start);
      const b = toMeters(part.end);
      const vx = b.x - a.x;
      const vy = b.y - a.y;
      const len2 = vx * vx + vy * vy;
      const t = len2 > 0
        ? Math.max(0, Math.min(1, -(a.x * vx + a.y * vy) / len2))
        : 0;
      const px = a.x + vx * t;
      const py = a.y + vy * t;
      const distance = Math.hypot(px, py);
      const progressMeters = part.startM + part.length * t;
      if (
        coTienDoTruoc &&
        (progressMeters < minProgress || progressMeters > maxProgress)
      ) continue;
      if (!best || distance < best.distanceMeters) {
        const nearestPoint = {
          viDo: Number(part.start.viDo) + (Number(part.end.viDo) - Number(part.start.viDo)) * t,
          kinhDo: Number(part.start.kinhDo) + (Number(part.end.kinhDo) - Number(part.start.kinhDo)) * t,
        };
        best = {
          distanceMeters: distance,
          progressMeters,
          totalMeters: index.totalMeters,
          segmentIndex: lineIndex,
          matchedSegmentIndex: lineIndex,
          nearestPoint,
        };
      }
    }
  }
  if (!best && coTienDoTruoc) {
    const khongGioiHan = projectPointToRoute(point, segments);
    return khongGioiHan
      ? { ...khongGioiHan, vuotRangBuocTienDo: true }
      : null;
  }
  return best;
}

function distanceAlongRouteToPoint(routePoint, destination, segments) {
  const match = projectPointToRoute(routePoint, segments);
  const destinationMatch = projectPointToRoute(destination, segments);
  if (!match || !destinationMatch) return null;
  return Math.max(0, destinationMatch.progressMeters - match.progressMeters);
}

module.exports = {
  decodePolyline,
  decodeSegments,
  haversineMeters,
  buildRouteIndex,
  projectPointToRoute,
  distanceAlongRouteToPoint,
  laToaDoHopLe,
};
