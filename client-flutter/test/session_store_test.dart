import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/session_store.dart';
import 'package:school_bus_client/services/token_storage.dart';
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('lưu và đọc tài khoản ghi nhớ', () async {
    final secure = FakeSecureStore();
    final store = SessionStore(secure: secure);
    await store.saveRemembered(
      email: 'taixe@xetruong.vn',
      password: '12345678',
      role: 'TAI_XE',
    );

    final saved = await store.readRemembered();
    expect(saved?.email, 'taixe@xetruong.vn');
    expect(saved?.password, '12345678');
    expect(saved?.role, 'TAI_XE');
  });

  test('đăng xuất thủ công xóa mật khẩu nhưng giữ email', () async {
    final secure = FakeSecureStore();
    final store = SessionStore(secure: secure);
    await store.saveRemembered(
      email: 'baomau@xetruong.vn',
      password: '12345678',
      role: 'BAO_MAU',
    );

    await store.clearPassword();

    final saved = await store.readRemembered();
    expect(saved?.email, 'baomau@xetruong.vn');
    expect(saved?.password, '');
    expect(saved?.role, 'BAO_MAU');
  });

  test('mốc hoạt động được lưu theo UTC', () async {
    final store = SessionStore(secure: FakeSecureStore());
    final now = DateTime.utc(2026, 12, 13, 10, 30);
    await store.markActive(now);

    expect(await store.lastActive(), now);
  });
}
