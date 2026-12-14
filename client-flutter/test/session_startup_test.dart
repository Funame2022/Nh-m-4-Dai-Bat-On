import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:school_bus_client/main.dart';
import 'package:school_bus_client/screens/login_screen.dart';

void main() {
  testWidgets('nhân sự vắng quá 10 phút bị đăng xuất khi khởi động lại',
      (tester) async {
    final now = DateTime.now().toUtc();
    SharedPreferences.setMockInitialValues({
      'nguoiDung': jsonEncode({
        'id': 2,
        'email': 'taixe@xetruong.vn',
        'hoTen': 'Tài xế',
        'vaiTro': 'TAI_XE',
      }),
      'last_active_at': now
          .subtract(const Duration(minutes: 11))
          .millisecondsSinceEpoch,
    });
    FlutterSecureStorage.setMockInitialValues({
      'auth_token': 'token-cu',
      'remembered_email': 'taixe@xetruong.vn',
      'remembered_password': '12345678',
      'remembered_role': 'TAI_XE',
    });

    await tester.pumpWidget(const BusCareParentApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(LoginScreen), findsOneWidget);
    final fields = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .toList();
    expect(fields[0].controller.text, 'taixe@xetruong.vn');
    expect(fields[1].controller.text, '12345678');

    await tester.pumpWidget(const SizedBox());
  });
}
