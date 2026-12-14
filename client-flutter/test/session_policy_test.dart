import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/session_policy.dart';

void main() {
  final now = DateTime.utc(2026, 12, 13, 10);

  test('nhân sự giữ phiên khi mới vắng 9 phút 59 giây', () {
    expect(
      SessionPolicy.shouldExpireStaff(
        role: 'TAI_XE',
        lastActive: now.subtract(const Duration(minutes: 9, seconds: 59)),
        now: now,
      ),
      isFalse,
    );
  });

  test('nhân sự hết phiên khi vắng đủ 10 phút', () {
    expect(
      SessionPolicy.shouldExpireStaff(
        role: 'BAO_MAU',
        lastActive: now.subtract(const Duration(minutes: 10)),
        now: now,
      ),
      isTrue,
    );
  });

  test('phụ huynh không bị áp dụng timeout 10 phút', () {
    expect(
      SessionPolicy.shouldExpireStaff(
        role: 'PHU_HUYNH',
        lastActive: now.subtract(const Duration(hours: 6)),
        now: now,
      ),
      isFalse,
    );
  });

  test('phụ huynh hết phiên sau 7 ngày', () {
    expect(
      SessionPolicy.isParentSessionExpired(
        role: 'PHU_HUYNH',
        startedAt: now.subtract(const Duration(days: 7)),
        now: now,
      ),
      isTrue,
    );
  });

  test('đồng hồ lùi quá ngưỡng bị coi là bất thường với nhân sự', () {
    expect(
      SessionPolicy.shouldExpireStaff(
        role: 'TAI_XE',
        lastActive: now.add(const Duration(minutes: 3)),
        now: now,
      ),
      isTrue,
    );
  });
}
