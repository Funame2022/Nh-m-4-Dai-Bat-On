const { docJson, timDiemDungKeTiep } = require('./routeGuidance');

function taoUngVienCanhBaoDiemDungGan({
  trackingResult,
  accuracy,
  isMocked,
  recordedAt,
  now = new Date(),
}) {
  if (
    trackingResult?.boQua === true ||
    trackingResult?.chatLuong !== 'HOP_LE' ||
    isMocked === true ||
    !Number.isFinite(accuracy) ||
    accuracy < 0 ||
    accuracy > 100
  ) {
    return null;
  }

  const progressMeters = Number(trackingResult.match?.progressMeters);
  const crossTrackMeters = Number(trackingResult.match?.distanceMeters);
  if (
    !Number.isFinite(progressMeters) ||
    !Number.isFinite(crossTrackMeters) ||
    crossTrackMeters > Math.max(100, accuracy)
  ) {
    return null;
  }

  const measuredAt = recordedAt ? new Date(recordedAt).getTime() : now.getTime();
  const sampleAge = now.getTime() - measuredAt;
  if (!Number.isFinite(sampleAge) || sampleAge < -30000 || sampleAge > 120000) {
    return null;
  }

  const nextStop = timDiemDungKeTiep(
    docJson(trackingResult.phienBan?.diem_dung, []),
    progressMeters,
  );
  const diemDungId = Number(nextStop.nextStop?.id);
  if (
    !Number.isSafeInteger(diemDungId) ||
    nextStop.distanceToNext === null ||
    nextStop.distanceToNext >= 500
  ) {
    return null;
  }
  return {
    diemDungId,
    khoangCachM: nextStop.distanceToNext,
  };
}

module.exports = { taoUngVienCanhBaoDiemDungGan };
