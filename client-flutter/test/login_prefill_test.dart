import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/screens/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'remembered_email': 'taixe@xetruong.vn',
      'remembered_password': '12345678',
      'remembered_role': 'TAI_XE',
    });
  });

  testWidgets('màn hình đăng nhập chỉ điền lại email, không điền mật khẩu', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final fields = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .toList();
    expect(fields, hasLength(2));
    expect(fields[0].controller.text, 'taixe@xetruong.vn');
    expect(fields[1].controller.text, isEmpty);
    expect(fields[1].obscureText, isTrue);
    expect(
      await const FlutterSecureStorage().read(key: 'remembered_password'),
      isNull,
    );
  });
}
