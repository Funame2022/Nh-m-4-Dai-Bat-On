import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart';

double distanceMeters(LatLng from, LatLng to) {
  const earthRadius = 6371000.0;
  double radians(double degrees) => degrees * math.pi / 180;
  final latitudeDelta = radians(to.latitude - from.latitude);
  final longitudeDelta = radians(to.longitude - from.longitude);
  final a =
      math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
      math.cos(radians(from.latitude)) *
          math.cos(radians(to.latitude)) *
          math.sin(longitudeDelta / 2) *
          math.sin(longitudeDelta / 2);
  return 2 * earthRadius * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

List<LatLng> decodePolyline(String encoded) {
  var index = 0;
  var latitude = 0;
  var longitude = 0;
  final points = <LatLng>[];

  int readValue() {
    var result = 0;
    var shift = 0;
    while (true) {
      if (index >= encoded.length || shift >= 35) {
        throw const FormatException('Mã polyline không hợp lệ.');
      }
      final value = encoded.codeUnitAt(index++) - 63;
      if (value < 0 || value > 63) {
        throw const FormatException('Mã polyline không hợp lệ.');
      }
      result |= (value & 0x1f) << shift;
      shift += 5;
      if (value < 0x20) break;
    }
    return (result & 1) == 1 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    latitude += readValue();
    longitude += readValue();
    final point = LatLng(latitude / 1e5, longitude / 1e5);
    if (point.latitude < -90 ||
        point.latitude > 90 ||
        point.longitude < -180 ||
        point.longitude > 180) {
      throw const FormatException('Tọa độ trong polyline không hợp lệ.');
    }
    points.add(point);
  }
  return points;
}
