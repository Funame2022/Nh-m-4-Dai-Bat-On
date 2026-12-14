import 'package:shared_preferences/shared_preferences.dart';

/// Cài đặt giao diện của một tài khoản, lưu trên thiết bị hiện tại.
///
/// Tên khóa được namespace theo tài khoản để hai quản lý dùng chung máy
/// không ghi đè lựa chọn của nhau. Không dùng lớp này cho token, mật khẩu
/// hay dữ liệu nghiệp vụ.
class UserPreferences {
  UserPreferences(this.accountId);

  final String accountId;

  String _key(String name) => 'user:$accountId:settings:$name';

  Future<String?> getString(String name) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(name));
  }

  Future<void> setString(String name, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(name), value);
  }

  Future<bool?> getBool(String name) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(name));
  }

  Future<void> setBool(String name, {required bool value}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(name), value);
  }

  Future<int?> getInt(String name) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_key(name));
  }

  Future<void> setInt(String name, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(name), value);
  }

  Future<List<String>?> getStringList(String name) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key(name));
  }

  Future<void> setStringList(String name, List<String> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key(name), value);
  }
}
