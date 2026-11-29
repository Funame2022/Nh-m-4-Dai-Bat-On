List<dynamic> applyGpsUpdateToTracking(
  List<dynamic> tracking,
  Map<String, dynamic> data,
) {
  final tripId = data['chuyen_di_id'];
  final latitude = data['vi_do'];
  final longitude = data['kinh_do'];
  final timestamp = data['thoi_diem'];
  if (tripId is! num ||
      latitude is! num ||
      longitude is! num ||
      timestamp is! String) {
    return tracking;
  }
  final newTime = DateTime.tryParse(timestamp);
  if (newTime == null) return tracking;

  final index = tracking.indexWhere(
    (item) =>
        item is Map<String, dynamic> &&
        (item['chuyen_di_id'] as num?)?.toInt() == tripId.toInt(),
  );
  if (index < 0) return tracking;

  final trip = Map<String, dynamic>.from(tracking[index] as Map);
  final oldTime = DateTime.tryParse(trip['cap_nhat_luc']?.toString() ?? '');
  if (oldTime != null && !newTime.isAfter(oldTime)) return tracking;

  final updated = List<dynamic>.of(tracking);
  updated[index] = {
    ...trip,
    'vi_do': latitude,
    'kinh_do': longitude,
    'cap_nhat_luc': timestamp,
  };
  return updated;
}
