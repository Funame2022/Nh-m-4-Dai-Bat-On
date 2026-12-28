import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart';

const List<String> routeStopMapFonts = [
  'Open Sans Regular',
  'Arial Unicode MS Regular',
];

const String routeStopPassedColor = '#94A3B8';
const String routeStopNextColor = '#F59E0B';
const String routeStopUpcomingColor = '#0B6E4F';
const String routeStopSelectedStrokeColor = '#1D4ED8';

int? _parseOrder(dynamic raw) {
  if (raw is num) {
    final value = raw.toInt();
    return value >= 1 ? value : null;
  }
  final value = int.tryParse(raw?.toString().trim() ?? '');
  return value != null && value >= 1 ? value : null;
}

/// Dùng `thu_tu` nếu có; nếu không, dùng vị trí trong danh sách đã chuẩn hóa.
int routeStopOrder(Map<String, dynamic>? stop, int fallbackIndex) {
  return _parseOrder(stop?['thu_tu'] ?? stop?['thuTu']) ?? fallbackIndex + 1;
}

/// Chỉ sắp xếp khi mọi điểm dừng đều có `thu_tu` hợp lệ. Nếu danh sách trộn
/// điểm có và không có `thu_tu`, giữ nguyên thứ tự gốc để điểm thiếu thứ tự
/// không bị dời chỗ và nhận số fallback trùng với điểm khác.
List<Map<String, dynamic>> sortRouteStopsByOrder(List<dynamic> rawStops) {
  final entries =
      <({int originalIndex, Map<String, dynamic> data, int? order})>[];
  for (var i = 0; i < rawStops.length; i++) {
    final raw = rawStops[i];
    if (raw is! Map) continue;
    final data = Map<String, dynamic>.from(raw);
    entries.add((
      originalIndex: i,
      data: data,
      order: _parseOrder(data['thu_tu'] ?? data['thuTu']),
    ));
  }
  if (entries.any((entry) => entry.order == null)) {
    return [for (final entry in entries) entry.data];
  }
  entries.sort((a, b) {
    final compare = a.order!.compareTo(b.order!);
    return compare != 0 ? compare : a.originalIndex.compareTo(b.originalIndex);
  });
  return [for (final entry in entries) entry.data];
}

class RouteStopMarkerStyle {
  final double radius;
  final double textSize;
  final String fillColor;
  final String textColor;
  final String strokeColor;
  final double strokeWidth;
  final int zIndex;

  const RouteStopMarkerStyle({
    required this.radius,
    required this.textSize,
    required this.fillColor,
    required this.textColor,
    required this.strokeColor,
    required this.strokeWidth,
    required this.zIndex,
  });
}

RouteStopMarkerStyle routeStopMarkerStyle({
  required int order,
  String? status,
  bool selected = false,
}) {
  final digits = '$order'.length;
  final radius = digits >= 3
      ? 19.0
      : digits == 2
      ? 15.5
      : 12.5;
  final textSize = digits >= 3 ? 12.5 : 12.0;
  final normalized = status?.trim().toUpperCase();
  final passed = normalized == 'DA_HOAN_THANH' || normalized == 'DA_QUA';
  final next = normalized == 'SAP_DEN' || normalized == 'DA_DEN';
  final fillColor = passed
      ? routeStopPassedColor
      : next
      ? routeStopNextColor
      : routeStopUpcomingColor;
  final textColor = passed || next ? '#0F172A' : '#FFFFFF';
  return RouteStopMarkerStyle(
    radius: radius,
    textSize: textSize,
    fillColor: fillColor,
    textColor: textColor,
    strokeColor: selected ? routeStopSelectedStrokeColor : '#FFFFFF',
    strokeWidth: selected ? 4 : 3,
    zIndex: (selected ? 1000 : 100) + math.min(order, 9999),
  );
}

CircleOptions routeStopCircleOptions({
  required LatLng point,
  required int order,
  String? status,
  bool selected = false,
}) {
  final style = routeStopMarkerStyle(
    order: order,
    status: status,
    selected: selected,
  );
  return CircleOptions(
    geometry: point,
    circleRadius: style.radius,
    circleColor: style.fillColor,
    circleStrokeColor: style.strokeColor,
    circleStrokeWidth: style.strokeWidth,
  );
}

SymbolOptions routeStopSymbolOptions({
  required LatLng point,
  required int order,
  String? status,
  bool selected = false,
}) {
  final style = routeStopMarkerStyle(
    order: order,
    status: status,
    selected: selected,
  );
  return SymbolOptions(
    geometry: point,
    textField: '$order',
    textSize: style.textSize,
    textColor: style.textColor,
    textHaloColor: style.fillColor,
    textHaloWidth: 1,
    textAnchor: 'center',
    fontNames: routeStopMapFonts,
    zIndex: style.zIndex,
  );
}

class RouteMarkerPoint {
  final double x;
  final double y;

  const RouteMarkerPoint(this.x, this.y);
}

/// Đẩy các marker chồng nhau ra vị trí gần nhất theo hình xoắn ốc trên màn hình.
List<RouteMarkerPoint> spreadRouteStopMarkers({
  required List<RouteMarkerPoint> points,
  required List<double> radii,
  double gap = 4,
}) {
  if (points.length != radii.length) {
    return List<RouteMarkerPoint>.of(points);
  }
  final result = List<RouteMarkerPoint>.of(points);
  bool overlaps(RouteMarkerPoint candidate, int index) {
    for (var j = 0; j < index; j++) {
      final dx = candidate.x - result[j].x;
      final dy = candidate.y - result[j].y;
      final minDistance = radii[index] + radii[j] + gap;
      if (dx * dx + dy * dy < minDistance * minDistance) return true;
    }
    return false;
  }

  for (var i = 0; i < points.length; i++) {
    var candidate = points[i];
    if (!overlaps(candidate, i)) {
      result[i] = candidate;
      continue;
    }
    var requiredDistance = radii[i] + 7;
    for (var j = 0; j < i; j++) {
      final dx = points[i].x - result[j].x;
      final dy = points[i].y - result[j].y;
      if (math.sqrt(dx * dx + dy * dy) < radii[i] + radii[j] + gap) {
        requiredDistance = math.max(
          requiredDistance,
          radii[i] + radii[j] + gap,
        );
      }
    }
    var found = false;
    for (var ring = 1; ring <= 6 && !found; ring++) {
      final distance = (requiredDistance + gap) * ring;
      for (var slot = 0; slot < 12; slot++) {
        final angle = (2 * math.pi * slot) / 12 + (i * math.pi) / 6;
        final tryPoint = RouteMarkerPoint(
          points[i].x + math.cos(angle) * distance,
          points[i].y + math.sin(angle) * distance,
        );
        if (!overlaps(tryPoint, i)) {
          candidate = tryPoint;
          found = true;
          break;
        }
      }
    }
    result[i] = candidate;
  }
  return result;
}

class RouteStopLabelEntry {
  final int order;
  final String name;

  const RouteStopLabelEntry({required this.order, required this.name});
}

String routeStopsSemanticsLabel({
  required String routeName,
  required List<RouteStopLabelEntry> stops,
}) {
  final title = routeName.trim().isEmpty ? 'tuyến đang chọn' : routeName.trim();
  if (stops.isEmpty) return 'Bản đồ $title, chưa có điểm dừng.';
  final descriptions = [
    for (final stop in stops)
      'Điểm số ${stop.order}: '
          '${stop.name.trim().isEmpty ? 'Điểm ${stop.order}' : stop.name.trim()}',
  ];
  return 'Bản đồ $title, ${stops.length} điểm dừng. ${descriptions.join('; ')}.';
}
