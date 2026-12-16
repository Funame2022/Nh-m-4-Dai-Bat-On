import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:school_bus_client/services/route_geometry.dart';

void main() {
  test('decodes ordered Google polyline coordinates', () {
    final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');

    expect(points, hasLength(3));
    expect(points[0].latitude, closeTo(38.5, 1e-5));
    expect(points[0].longitude, closeTo(-120.2, 1e-5));
    expect(points[1].latitude, closeTo(40.7, 1e-5));
    expect(points[1].longitude, closeTo(-120.95, 1e-5));
    expect(points[2].latitude, closeTo(43.252, 1e-5));
    expect(points[2].longitude, closeTo(-126.453, 1e-5));
  });

  test('rejects a truncated polyline', () {
    expect(() => decodePolyline('a'), throwsFormatException);
  });

  test('measures distance in meters between two points', () {
    final distance = distanceMeters(
      const LatLng(10.7769, 106.7009),
      const LatLng(10.7869, 106.7009),
    );

    expect(distance, closeTo(1112, 2));
  });
}
