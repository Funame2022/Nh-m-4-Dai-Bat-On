import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeModeStore {
  static const _key = 'buscare_theme_mode';

  static Future<ThemeMode?> readSaved() async {
    final preferences = await SharedPreferences.getInstance();
    return switch (preferences.getString(_key)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => null,
    };
  }

  static Future<void> write(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    final saved = await (await SharedPreferences.getInstance()).setString(
      _key,
      value,
    );
    if (!saved) throw StateError('Không lưu được cài đặt giao diện.');
  }
}
