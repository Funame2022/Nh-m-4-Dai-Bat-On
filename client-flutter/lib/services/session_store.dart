import 'package:shared_preferences/shared_preferences.dart';

import 'token_storage.dart';

class RememberedAccount {
  final String email;
  final String role;

  const RememberedAccount({required this.email, required this.role});
}

class SessionStore {
  static const emailKey = 'remembered_email';
  static const passwordKey = 'remembered_password';
  static const roleKey = 'remembered_role';
  static const lastActiveKey = 'last_active_at';

  final SecureStore secure;

  SessionStore({SecureStore? secure}) : secure = secure ?? FlutterSecureStore();

  Future<void> saveRemembered({
    required String email,
    required String role,
  }) async {
    await secure.write(emailKey, email);
    await secure.write(roleKey, role);
    await secure.delete(passwordKey);
  }

  Future<RememberedAccount?> readRemembered() async {
    await secure.delete(passwordKey);
    final email = await secure.read(emailKey);
    if (email == null || email.isEmpty) return null;
    return RememberedAccount(
      email: email,
      role: await secure.read(roleKey) ?? '',
    );
  }

  Future<void> clearPassword() => secure.delete(passwordKey);

  Future<void> clearRemembered() async {
    await secure.delete(emailKey);
    await secure.delete(passwordKey);
    await secure.delete(roleKey);
  }

  Future<void> markActive([DateTime? now]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      lastActiveKey,
      (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch,
    );
  }

  Future<DateTime?> lastActive() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getInt(lastActiveKey);
    if (value == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }

  Future<void> clearLastActive() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(lastActiveKey);
  }
}
