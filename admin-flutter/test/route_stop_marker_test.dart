import 'dart:math' as math;

import 'package:buscare_admin/services/route_stop_marker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  test('số thứ tự lấy từ thu_tu, nếu thiếu dùng vị trí sau khi sắp xếp', () {
    final sorted = sortRouteStopsByOrder([
      {'ten': 'B', 'thu_tu': 2},
      {'ten': 'A', 'thu_tu': 1},
    ]);

    expect(sorted.map((item) => item['ten']), ['A', 'B']);
    expect(routeStopOrder(sorted[0], 0), 1);
    expect(routeStopOrder(sorted[1], 1), 2);
    expect(routeStopOrder({'thu_tu': '25'}, 0), 25);
    expect(routeStopOrder({'thuTu': 100}, 0), 100);
    expect(routeStopOrder({'ten': 'Không có thứ tự'}, 2), 3);
  });

  test(
    'danh sách trộn có/không thu_tu giữ thứ tự gốc và không gán số trùng',
    () {
      final mixed = sortRouteStopsByOrder([
        {'ten': 'A'},
        {'ten': 'B', 'thu_tu': 2},
        {'ten': 'C'},
      ]);

      expect(mixed.map((item) => item['ten']), ['A', 'B', 'C']);
      expect(
        [for (var i = 0; i < mixed.length; i++) routeStopOrder(mixed[i], i)],
        [1, 2, 3],
      );
    },
  );

  test('style marker có số to hơn cho 2 và 3 chữ số và giữ trạng thái', () {
    final one = routeStopMarkerStyle(order: 1);
    final two = routeStopMarkerStyle(order: 10);
    final three = routeStopMarkerStyle(order: 100);

    expect(two.radius, greaterThan(one.radius));
    expect(three.radius, greaterThan(two.radius));
    expect(three.textSize, greaterThanOrEqualTo(12));
    expect(one.fillColor, routeStopUpcomingColor);
    expect(
      routeStopMarkerStyle(order: 1, status: 'DA_HOAN_THANH').fillColor,
      routeStopPassedColor,
    );
    expect(
      routeStopMarkerStyle(order: 2, status: 'SAP_DEN').fillColor,
      routeStopNextColor,
    );
    expect(
      routeStopMarkerStyle(order: 2, status: 'SAP_DEN').textColor,
      isNot('#FFFFFF'),
    );
  });

  test('symbol số nằm giữa, hỗ trợ 100 và có font tiếng Việt', () {
    final symbol = routeStopSymbolOptions(
      point: const LatLng(10.77, 106.70),
      order: 100,
      status: 'SAP_DEN',
    );

    expect(symbol.textField, '100');
    expect(symbol.textAnchor, 'center');
    expect(symbol.textSize, greaterThanOrEqualTo(12));
    expect(symbol.fontNames, routeStopMapFonts);
    expect(symbol.textColor, '#0F172A');
    expect(symbol.textHaloColor, routeStopNextColor);
  });

  test('các điểm dừng chồng nhau được đẩy ra để không che marker', () {
    final points = [
      const RouteMarkerPoint(100, 100),
      const RouteMarkerPoint(100, 100),
      const RouteMarkerPoint(101, 100),
    ];
    final radii = [12.5, 15.5, 19.0];
    final result = spreadRouteStopMarkers(points: points, radii: radii, gap: 4);

    expect(result.first.x, 100);
    expect(result.first.y, 100);
    for (var i = 0; i < result.length; i++) {
      for (var j = 0; j < i; j++) {
        final distance = math.sqrt(
          math.pow(result[i].x - result[j].x, 2) +
              math.pow(result[i].y - result[j].y, 2),
        );
        expect(distance, greaterThanOrEqualTo(radii[i] + radii[j] + 4 - 0.01));
      }
    }
  });

  test('nhãn trợ năng nêu rõ số và tên từng điểm dừng', () {
    final label = routeStopsSemanticsLabel(
      routeName: 'Tuyến 1',
      stops: const [
        RouteStopLabelEntry(order: 10, name: 'Cổng trường'),
        RouteStopLabelEntry(order: 100, name: 'Ngã ba'),
      ],
    );

    expect(label, contains('Điểm số 10: Cổng trường'));
    expect(label, contains('Điểm số 100: Ngã ba'));
  });
}
