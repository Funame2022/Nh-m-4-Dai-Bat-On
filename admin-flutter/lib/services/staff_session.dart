import 'package:shared_preferences/shared_preferences.dart';

class StaffSession {
  static const Duration idleLimit = Duration(minutes: 10);
  static const Duration clockRollbackTolerance = Duration(minutes: 2);
  static const String _lastActiveKey = 'staff_last_active_at';

  static bool shouldExpire({
    required DateTime? lastActive,
    required DateTime now,
  }) {
    if (lastActive == null) return false;
    final elapsed = now.difference(lastActive);
    if (elapsed.isNegative) return elapsed.abs() > clockRollbackTolerance;
    return elapsed >= idleLimit;
  }

  static Future<void> markActive([DateTime? now]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _lastActiveKey,
      (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch,
    );
  }

  static Future<DateTime?> lastActive() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getInt(_lastActiveKey);
    if (value == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastActiveKey);
  }
}
