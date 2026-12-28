import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('mặc định là System ở lần cài đặt đầu tiên', () async {
    expect(await ThemePreference.load(), ThemeMode.system);
  });

  test('lưu và khôi phục Light, Dark, System', () async {
    await ThemePreference.save(ThemeMode.dark);
    expect(await ThemePreference.load(), ThemeMode.dark);

    await ThemePreference.save(ThemeMode.light);
    expect(await ThemePreference.load(), ThemeMode.light);

    await ThemePreference.save(ThemeMode.system);
    expect(await ThemePreference.load(), ThemeMode.system);
  });

  testWidgets('System tự theo độ sáng thiết bị', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        darkTheme: AppTheme.build(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const Scaffold(body: Text('Giao diện hệ thống')),
      ),
    );

    expect(
      Theme.of(tester.element(find.text('Giao diện hệ thống'))).brightness,
      Brightness.dark,
    );

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Giao diện hệ thống'))).brightness,
      Brightness.light,
    );
  });

  testWidgets('bộ chọn hiển thị đủ ba lựa chọn', (tester) async {
    ThemeMode selected = ThemeMode.system;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: ThemeModeSelector(
              value: selected,
              onChanged: (mode) async => setState(() => selected = mode),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Tự động'), findsOneWidget);
    expect(find.text('Sáng'), findsOneWidget);
    expect(find.text('Tối'), findsOneWidget);

    await tester.tap(find.text('Tối'));
    await tester.pump();
    expect(selected, ThemeMode.dark);
  });

  testWidgets('theme settings are opened as a separate page', (tester) async {
    var selected = ThemeMode.system;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        darkTheme: AppTheme.build(Brightness.dark),
        home: ThemeModeSettingsScreen(
          mode: selected,
          onChanged: (mode) async => selected = mode,
        ),
      ),
    );

    expect(find.text('Chọn chế độ hiển thị'), findsOneWidget);
    await tester.tap(find.text('Tối'));
    await tester.pumpAndSettle();
    expect(selected, ThemeMode.dark);
    expect(find.byKey(const ValueKey('theme-mode-dark')), findsOneWidget);
  });
}
