import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PendingAttendance {
  final int tripId;
  final int studentId;
  final int stopId;
  final String event;

  const PendingAttendance({
    required this.tripId,
    required this.studentId,
    required this.stopId,
    required this.event,
  });

  String get key => '$tripId:$studentId:$event';

  Map<String, dynamic> toJson() => {
    'tripId': tripId,
    'studentId': studentId,
    'stopId': stopId,
    'event': event,
  };

  static PendingAttendance fromJson(Map<String, dynamic> json) {
    final tripId = json['tripId'];
    final studentId = json['studentId'];
    final stopId = json['stopId'];
    final event = json['event'];
    if (tripId is! int ||
        studentId is! int ||
        stopId is! int ||
        !const {'LEN_XE', 'XUONG_XE'}.contains(event)) {
      throw const FormatException('Dữ liệu điểm danh chờ đồng bộ không hợp lệ.');
    }
    return PendingAttendance(
      tripId: tripId,
      studentId: studentId,
      stopId: stopId,
      event: event as String,
    );
  }
}

class OfflineAttendanceQueue {
  static const _storageKey = 'staff_pending_attendance_v1';

  Future<List<PendingAttendance>> readAll() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Hàng đợi điểm danh ngoại tuyến bị lỗi.');
    }
    return decoded
        .map((item) {
          if (item is! Map) {
            throw const FormatException(
              'Bản ghi điểm danh chờ đồng bộ không hợp lệ.',
            );
          }
          return PendingAttendance.fromJson(Map<String, dynamic>.from(item));
        })
        .toList();
  }

  Future<void> add(PendingAttendance attendance) async {
    final items = await readAll();
    if (items.any((item) => item.key == attendance.key)) return;
    items.add(attendance);
    await _write(items);
  }

  Future<void> remove(String key) async {
    final items = await readAll();
    await _write(items.where((item) => item.key != key).toList());
  }

  Future<void> _write(List<PendingAttendance> items) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _storageKey,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
  }
}
