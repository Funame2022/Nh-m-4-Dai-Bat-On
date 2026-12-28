import 'dart:async';

import 'package:flutter/foundation.dart';

class GpsPosition {
  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime? recordedAt;
  final double? speedMetersPerSecond;
  final double? headingDegrees;
  final bool isMocked;
  const GpsPosition(
    this.latitude,
    this.longitude, {
    this.accuracy,
    this.recordedAt,
    this.speedMetersPerSecond,
    this.headingDegrees,
    this.isMocked = false,
  });
}

class GpsPermissionDenied implements Exception {
  final String message;
  const GpsPermissionDenied([this.message = 'Chưa được cấp quyền vị trí']);
  @override
  String toString() => message;
}

enum GpsReporterState { idle, sending, sent, denied, error, stopped }

class GpsReportStatus {
  final GpsReporterState state;
  final DateTime? lastSent;
  final String? message;
  final bool isStale;
  const GpsReportStatus({
    required this.state,
    this.lastSent,
    this.message,
    this.isStale = false,
  });
}

typedef GpsTimerFactory = Timer Function(Duration, void Function(Timer));

class AutoGpsReporter {
  final Future<GpsPosition?> Function() getPosition;
  final Future<void> Function(double latitude, double longitude) send;
  final Duration interval;
  final Duration staleAfter;
  final DateTime Function() clock;
  final GpsTimerFactory timerFactory;
  final ValueNotifier<GpsReportStatus> status = ValueNotifier(
    const GpsReportStatus(state: GpsReporterState.idle),
  );

  Timer? _timer;
  bool _sending = false;
  bool _disposed = false;
  DateTime? _lastSent;
  int _generation = 0;

  AutoGpsReporter({
    required this.getPosition,
    required this.send,
    this.interval = const Duration(seconds: 5),
    this.staleAfter = const Duration(seconds: 15),
    DateTime Function()? clock,
    GpsTimerFactory? timerFactory,
  })  : clock = clock ?? DateTime.now,
        timerFactory = timerFactory ?? Timer.periodic;

  void start() {
    if (_timer != null) return;
    _generation++;
    tick();
    _timer = timerFactory(interval, (_) => tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _generation++;
    _emit(GpsReporterState.stopped, 'Đã dừng gửi GPS');
  }

  Future<void> tick() async {
    if (_sending) return;
    _sending = true;
    final generation = _generation;
    _emit(GpsReporterState.sending);
    try {
      final position = await getPosition();
      if (position == null) {
        if (generation == _generation) {
          _emit(GpsReporterState.denied, 'Cần quyền vị trí để gửi GPS');
        }
        return;
      }
      await send(position.latitude, position.longitude);
      if (generation != _generation) return;
      _lastSent = clock();
      _emit(GpsReporterState.sent);
    } on GpsPermissionDenied catch (e) {
      if (generation == _generation) {
        _emit(GpsReporterState.denied, e.message);
      }
    } catch (e) {
      if (generation == _generation) {
        _emit(GpsReporterState.error, '$e');
      }
    } finally {
      _sending = false;
    }
  }

  void _emit(GpsReporterState state, [String? message]) {
    if (_disposed) return;
    final now = clock();
    final stale = _lastSent != null && now.difference(_lastSent!) > staleAfter;
    status.value = GpsReportStatus(
      state: state,
      lastSent: _lastSent,
      message: message,
      isStale: stale || (state == GpsReporterState.error && _lastSent != null),
    );
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    _timer = null;
    status.dispose();
  }
}

/// Nhận vị trí từ stream nền (foreground service) và gửi lên backend.
class GpsStreamReporter {
  final Stream<GpsPosition> Function() openStream;
  final Future<GpsPosition?> Function()? getPosition;
  final Future<void> Function(GpsPosition position) send;
  final Duration staleAfter;
  final DateTime Function() clock;
  final ValueNotifier<GpsReportStatus> status = ValueNotifier(
    const GpsReportStatus(state: GpsReporterState.idle),
  );

  StreamSubscription<GpsPosition>? _subscription;
  bool _sending = false;
  bool _disposed = false;
  DateTime? _lastSent;
  int _generation = 0;

  GpsStreamReporter({
    required this.openStream,
    required this.send,
    this.getPosition,
    this.staleAfter = const Duration(seconds: 15),
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  void start() {
    if (_subscription != null || _disposed) return;
    _generation++;
    _emit(GpsReporterState.sending);
    _subscription = openStream().listen(
      _onPosition,
      onError: (Object error) {
        _emit(
          error is GpsPermissionDenied
              ? GpsReporterState.denied
              : GpsReporterState.error,
          error is GpsPermissionDenied ? error.message : '$error',
        );
      },
      cancelOnError: false,
    );
  }

  Future<void> _onPosition(GpsPosition position) async {
    if (_sending || _disposed) return;
    _sending = true;
    final generation = _generation;
    _emit(GpsReporterState.sending);
    try {
      await send(position);
      if (generation != _generation) return;
      _lastSent = clock();
      _emit(GpsReporterState.sent);
    } on GpsPermissionDenied catch (e) {
      if (generation == _generation) {
        _emit(GpsReporterState.denied, e.message);
      }
    } catch (e) {
      if (generation == _generation) {
        _emit(GpsReporterState.error, '$e');
      }
    } finally {
      _sending = false;
    }
  }

  Future<void> tick() async {
    final getter = getPosition;
    if (getter == null || _sending || _disposed) return;
    _sending = true;
    final generation = _generation;
    _emit(GpsReporterState.sending);
    try {
      final position = await getter();
      if (position == null) {
        if (generation == _generation) {
          _emit(GpsReporterState.denied, 'Cần quyền vị trí để gửi GPS');
        }
        return;
      }
      await send(position);
      if (generation != _generation) return;
      _lastSent = clock();
      _emit(GpsReporterState.sent);
    } on GpsPermissionDenied catch (e) {
      if (generation == _generation) {
        _emit(GpsReporterState.denied, e.message);
      }
    } catch (e) {
      if (generation == _generation) {
        _emit(GpsReporterState.error, '$e');
      }
    } finally {
      _sending = false;
    }
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _generation++;
    _emit(GpsReporterState.stopped, 'Đã dừng gửi GPS');
  }

  void restart() {
    stop();
    start();
  }

  void _emit(GpsReporterState state, [String? message]) {
    if (_disposed) return;
    final now = clock();
    final stale = _lastSent != null && now.difference(_lastSent!) > staleAfter;
    status.value = GpsReportStatus(
      state: state,
      lastSent: _lastSent,
      message: message,
      isStale: stale || (state == GpsReporterState.error && _lastSent != null),
    );
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _subscription?.cancel();
    _subscription = null;
    status.dispose();
  }
}
