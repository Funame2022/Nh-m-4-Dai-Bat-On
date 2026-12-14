class SessionPolicy {
  static const Set<String> staffRoles = {'TAI_XE', 'BAO_MAU'};
  static const Duration staffIdleLimit = Duration(minutes: 10);
  static const Duration parentSessionLimit = Duration(days: 7);
  static const Duration clockRollbackTolerance = Duration(minutes: 2);

  static bool isStaff(String? role) => staffRoles.contains(role);

  static bool shouldExpireStaff({
    required String? role,
    required DateTime? lastActive,
    required DateTime now,
  }) {
    if (!isStaff(role) || lastActive == null) return false;
    final elapsed = now.difference(lastActive);
    if (elapsed.isNegative) {
      return elapsed.abs() > clockRollbackTolerance;
    }
    return elapsed >= staffIdleLimit;
  }

  static bool isParentSessionExpired({
    required String? role,
    required DateTime? startedAt,
    required DateTime now,
  }) {
    if (role != 'PHU_HUYNH' || startedAt == null) return false;
    return now.difference(startedAt) >= parentSessionLimit;
  }
}
