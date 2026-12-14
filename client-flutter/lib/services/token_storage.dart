import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureStore implements SecureStore {
  final FlutterSecureStorage _storage;
  FlutterSecureStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class TokenStorage {
  static const secureKey = 'auth_token';
  static const legacyPrefsKey = 'token';
  final SecureStore secure;
  TokenStorage({SecureStore? secure}) : secure = secure ?? FlutterSecureStore();

  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final secureToken = await secure.read(secureKey);
    if (secureToken != null && secureToken.isNotEmpty) {
      if (prefs.containsKey(legacyPrefsKey)) {
        await prefs.remove(legacyPrefsKey);
      }
      return secureToken;
    }
    final legacy = prefs.getString(legacyPrefsKey);
    if (legacy != null && legacy.isNotEmpty) {
      await secure.write(secureKey, legacy);
      await prefs.remove(legacyPrefsKey);
      return legacy;
    }
    if (prefs.containsKey(legacyPrefsKey)) {
      await prefs.remove(legacyPrefsKey);
    }
    return null;
  }

  Future<void> write(String token) async {
    await secure.write(secureKey, token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(legacyPrefsKey);
  }

  Future<void> clear() async {
    await secure.delete(secureKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(legacyPrefsKey);
  }
}
