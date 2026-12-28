import 'package:buscare_admin/services/offline_attendance_queue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'persists pending attendance and deduplicates identical events',
    () async {
      final queue = OfflineAttendanceQueue();
      const attendance = PendingAttendance(
        tripId: 12,
        studentId: 34,
        stopId: 56,
        event: 'LEN_XE',
      );

      await queue.add(attendance);
      await queue.add(attendance);

      final items = await queue.readAll();
      expect(items.map((item) => item.toJson()), [attendance.toJson()]);
    },
  );

  test('removes only the acknowledged event', () async {
    final queue = OfflineAttendanceQueue();
    const boarding = PendingAttendance(
      tripId: 12,
      studentId: 34,
      stopId: 56,
      event: 'LEN_XE',
    );
    const alighting = PendingAttendance(
      tripId: 12,
      studentId: 34,
      stopId: 56,
      event: 'XUONG_XE',
    );
    await queue.add(boarding);
    await queue.add(alighting);

    await queue.remove(boarding.key);

    final items = await queue.readAll();
    expect(items.map((item) => item.toJson()), [alighting.toJson()]);
  });

  test('reports corrupted stored records instead of dropping them', () async {
    SharedPreferences.setMockInitialValues({
      'staff_pending_attendance_v1': '[{"tripId":"invalid"}]',
    });

    expect(() => OfflineAttendanceQueue().readAll(), throwsFormatException);
  });
}
