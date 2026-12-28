import 'dart:convert';

import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:buscare_admin/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('route tabs use readable foreground colors on green app bar', (
    tester,
  ) async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode([]),
        200,
        headers: const {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(Brightness.light),
          home: const RouteDetailScreen(route: {'id': 1, 'ten_tuyen': 'Test'}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.labelColor, Colors.white);
      expect(tabBar.unselectedLabelColor, Colors.white);
      expect(tabBar.indicatorColor, Colors.white);
    }, () => client);
  });
}
