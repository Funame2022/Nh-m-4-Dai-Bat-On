import 'dart:convert';

import 'package:buscare_admin/screens/people_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shortClassJson = {
  'id': 1,
  'ten_lop': '10A1',
  'ten_truong': 'THPT Thực Hành',
};

const _longClassJson = {
  'id': 1,
  'ten_lop': '10A1',
  'ten_truong': 'Trường THPT Thực Hành Sài Gòn Có Tên Rất Dài',
};

class _ApiRecorder {
  int studentPosts = 0;
  int classGets = 0;
}

MockClient _mockClient(
  _ApiRecorder recorder, {
  Map<String, dynamic> classJson = _shortClassJson,
}) {
  return MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/quan-ly/lop') {
      recorder.classGets += 1;
      return http.Response(
        jsonEncode([classJson]),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (path == '/api/quan-ly/hoc-sinh') {
      if (request.method == 'POST') {
        recorder.studentPosts += 1;
        return http.Response(
          '{}',
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        '[]',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    return http.Response(
      '{}',
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
}

Future<void> _mountAndOpenStudentDialog(
  WidgetTester tester,
  http.Client client, {
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(MaterialApp(home: Scaffold(body: PeopleScreen())));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Học sinh'));
  await tester.pumpAndSettle();

  await tester.tap(find.widgetWithIcon(FloatingActionButton, Icons.add));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Lưu học sinh đóng dialog không gây lỗi controller bị dispose', (
    tester,
  ) async {
    final recorder = _ApiRecorder();
    final client = _mockClient(recorder, classJson: _shortClassJson);

    await http.runWithClient(() async {
      await _mountAndOpenStudentDialog(tester, client);

      expect(tester.takeException(), isNull);
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'HS999');
      await tester.enterText(fields.at(1), 'Học Sinh Kiểm Thử');

      await tester.tap(find.text('Lưu'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(recorder.studentPosts, 1);
    }, () => client);
  });

  testWidgets('dialog chọn lớp dài không overflow ở màn hình 360px', (
    tester,
  ) async {
    final recorder = _ApiRecorder();
    final client = _mockClient(recorder, classJson: _longClassJson);

    await http.runWithClient(() async {
      await _mountAndOpenStudentDialog(tester, client);

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
