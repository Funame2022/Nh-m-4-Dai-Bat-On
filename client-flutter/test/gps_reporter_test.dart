import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/gps_reporter.dart';

class FakeTimer implements Timer {
  bool _active = true;
  @override
  void cancel() => _active = false;
  @override
  bool get isActive => _active;
  @override
  int get tick => 0;
}

void main() {
  test('không gửi chồng khi tick đang xử lý', () async {
    final completer = Completer<GpsPosition?>();
    var sends = 0;
    final reporter = AutoGpsReporter(
      getPosition: () => completer.future,
      send: (_, _) async => sends++,
    );

    final first = reporter.tick();
    final second = reporter.tick();
    expect(sends, 0);
    completer.complete(const GpsPosition(10.0, 106.0));
    await Future.wait([first, second]);

    expect(sends, 1);
    expect(reporter.status.value.state, GpsReporterState.sent);
    reporter.dispose();
  });

  test('start đặt timer, stop hủy timer và dừng báo cáo', () async {
    final timers = <FakeTimer>[];
    final reporter = AutoGpsReporter(
      getPosition: () async => const GpsPosition(10.0, 106.0),
      send: (_, _) async {},
      timerFactory: (_, _) {
        final timer = FakeTimer();
        timers.add(timer);
        return timer;
      },
    );

    reporter.start();
    await Future<void>.delayed(Duration.zero);
    expect(timers.length, 1);
    expect(timers.first.isActive, true);

    reporter.stop();
    expect(timers.first.isActive, false);
    expect(reporter.status.value.state, GpsReporterState.stopped);
    reporter.dispose();
  });

  test('quyền bị từ chối hiển thị trạng thái denied', () async {
    final reporter = AutoGpsReporter(
      getPosition: () async => throw const GpsPermissionDenied(),
      send: (_, _) async {},
    );

    await reporter.tick();
    expect(reporter.status.value.state, GpsReporterState.denied);
    reporter.dispose();
  });

  test('stream nền gửi kèm độ chính xác và dừng khi stop', () async {
    final controller = StreamController<GpsPosition>();
    var sends = 0;
    final reporter = GpsStreamReporter(
      openStream: () => controller.stream,
      send: (position) async {
        sends++;
        expect(position.accuracy, 6.5);
      },
    );

    reporter.start();
    controller.add(
      GpsPosition(
        10.7725,
        106.698,
        accuracy: 6.5,
        recordedAt: DateTime.utc(2026, 12, 14, 8),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(sends, 1);
    expect(reporter.status.value.state, GpsReporterState.sent);

    reporter.stop();
    controller.add(const GpsPosition(10.8, 106.7));
    await Future<void>.delayed(Duration.zero);
    expect(sends, 1);
    reporter.dispose();
    await controller.close();
  });
}
