import 'package:buscare_admin/services/user_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('lưu và đọc được các kiểu sở thích cơ bản', () async {
    final prefs = UserPreferences('7');

    await prefs.setInt('themeMode', 1);
    await prefs.setBool('showLabels', value: true);
    await prefs.setString('density', 'compact');
    await prefs.setStringList('quickDestinations', ['monitor', 'routes']);

    expect(await prefs.getInt('themeMode'), 1);
    expect(await prefs.getBool('showLabels'), isTrue);
    expect(await prefs.getString('density'), 'compact');
    expect(await prefs.getStringList('quickDestinations'), [
      'monitor',
      'routes',
    ]);
  });

  test('hai tài khoản không ghi đè sở thích của nhau', () async {
    final accountA = UserPreferences('A');
    final accountB = UserPreferences('B');

    await accountA.setString('density', 'compact');
    await accountB.setString('density', 'comfortable');

    expect(await accountA.getString('density'), 'compact');
    expect(await accountB.getString('density'), 'comfortable');
    expect(await UserPreferences('C').getString('density'), isNull);
  });

  test('giá trị vẫn còn sau khi tạo lại đối tượng sở thích', () async {
    await UserPreferences('9').setStringList('quickDestinations', [
      'approvals',
      'monitor',
      'fleet',
      'routes',
    ]);

    final restored = UserPreferences('9');
    expect(await restored.getStringList('quickDestinations'), [
      'approvals',
      'monitor',
      'fleet',
      'routes',
    ]);
  });
}
