import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:school_bus_client/services/token_storage.dart';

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

  test('di chuyển token cũ từ SharedPreferences sang secure storage', () async {
    SharedPreferences.setMockInitialValues({'token': 'legacy-token'});
    final secure = FakeSecureStore();
    final storage = TokenStorage(secure: secure);

    expect(await storage.read(), 'legacy-token');
    expect(secure.values[TokenStorage.secureKey], 'legacy-token');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(TokenStorage.legacyPrefsKey), false);
  });

  test('token secure hiện có được ưu tiên và token cũ bị xóa', () async {
    SharedPreferences.setMockInitialValues({'token': 'legacy-token'});
    final secure = FakeSecureStore()
      ..values[TokenStorage.secureKey] = 'secure-token';
    final storage = TokenStorage(secure: secure);

    expect(await storage.read(), 'secure-token');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(TokenStorage.legacyPrefsKey), false);
  });

  test('ghi và đăng xuất xóa token secure, không để token trong prefs', () async {
    SharedPreferences.setMockInitialValues({});
    final secure = FakeSecureStore();
    final storage = TokenStorage(secure: secure);

    await storage.write('new-token');
    final prefs = await SharedPreferences.getInstance();
    expect(secure.values[TokenStorage.secureKey], 'new-token');
    expect(prefs.containsKey(TokenStorage.legacyPrefsKey), false);

    await storage.clear();
    expect(secure.values.containsKey(TokenStorage.secureKey), false);
    expect(await storage.read(), isNull);
  });
}
