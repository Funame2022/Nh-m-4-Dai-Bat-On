import 'package:buscare_admin/services/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSecureStore implements SecureStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('token legacy được chuyển sang secure storage', () async {
    SharedPreferences.setMockInitialValues({'token': 'legacy'});
    final secure = FakeSecureStore();
    final storage = TokenStorage(secure: secure);

    expect(await storage.read(), 'legacy');
    expect(secure.values[TokenStorage.secureKey], 'legacy');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(TokenStorage.legacyPrefsKey), false);
  });

  test('logout xóa token secure', () async {
    SharedPreferences.setMockInitialValues({});
    final secure = FakeSecureStore();
    final storage = TokenStorage(secure: secure);

    await storage.write('token');
    await storage.clear();
    expect(secure.values.containsKey(TokenStorage.secureKey), false);
    expect(await storage.read(), isNull);
  });
}
