import 'package:buscare_admin/services/theme_mode_store.dart';
import 'package:buscare_admin/widgets/theme_mode_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('has no saved preference on first install', () async {
    expect(await ThemeModeStore.readSaved(), isNull);
  });

  test('persists all three theme choices', () async {
    for (final mode in ThemeMode.values) {
      await ThemeModeStore.write(mode);
      expect(await ThemeModeStore.readSaved(), mode);
    }
  });

  testWidgets('selector exposes system, light, and dark options', (
    tester,
  ) async {
    ThemeMode? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ThemeModeSelector(
            mode: ThemeMode.system,
            onChanged: (mode) async => selected = mode,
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

  testWidgets('theme choices are presented on a dedicated settings page', (
    tester,
  ) async {
    var selected = ThemeMode.system;
    await tester.pumpWidget(
      MaterialApp(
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
