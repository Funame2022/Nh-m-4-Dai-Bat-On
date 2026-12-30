import 'dart:convert';

import 'package:buscare_admin/screens/admin_shell.dart';
import 'package:buscare_admin/screens/dashboard_screen.dart';
import 'package:buscare_admin/services/user_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, String> _jsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

http.Response _json(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _jsonHeaders);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('header Admin giữ tối đa hai nhóm thao tác trên màn hẹp', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(320, 568));
      expect(find.byTooltip('Thông báo'), findsOneWidget);
      expect(find.byTooltip('Tài khoản và cài đặt'), findsOneWidget);
      expect(find.byTooltip('Giao diện'), findsNothing);
      expect(find.byTooltip('Lịch sử đăng nhập'), findsNothing);
      expect(find.byTooltip('Đăng xuất'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets(
    'Admin dùng NavigationRail và giữ lối vào Chức năng trên tablet',
    (tester) async {
      final client = _emptyClient();
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pumpShell(tester, const Size(768, 1024));
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byTooltip('Chức năng'), findsOneWidget);
        await tester.tap(find.byTooltip('Chức năng'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Tất cả chức năng quản trị.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('thanh nhanh có đúng bốn biểu tượng và Chức năng ở 320px', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(320, 568));
      expect(tester.takeException(), isNull);
      expect(
        find.byType(Tooltip).evaluate().where((widget) {
          final tooltip = widget.widget as Tooltip;
          return tooltip.message == 'Tổng quan' ||
              tooltip.message == 'Đội xe' ||
              tooltip.message == 'Con người' ||
              tooltip.message == 'Tuyến';
        }),
        hasLength(4),
      );
      expect(find.byTooltip('Chức năng'), findsOneWidget);
      expect(find.byTooltip('Giám sát'), findsNothing);
    }, () => client);
  });

  testWidgets('chọn Giám sát từ menu Chức năng mở đúng màn hình', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800));
      await tester.tap(find.byTooltip('Chức năng'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tất cả chức năng quản trị.'), findsOneWidget);
      await tester.tap(find.text('Giám sát'));
      await tester.pumpAndSettle();

      expect(find.text('Chuyến & GPS'), findsOneWidget);
      expect(find.byTooltip('Chức năng'), findsOneWidget);
    }, () => client);
  });

  testWidgets('sheet tùy chỉnh chỉ mở sau khi sheet chức năng đóng', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800));
      await tester.tap(find.byTooltip('Chức năng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tùy chỉnh thanh nhanh'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shortcut-slot-0')), findsOneWidget);
      expect(find.textContaining('Tất cả chức năng quản trị.'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('năm nhãn thanh dưới hiển thị đầy đủ và thẳng hàng', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800));
      const labels = ['Tổng quan', 'Đội xe', 'Con người', 'Tuyến', 'Chức năng'];
      final tops = <double>[];
      for (final label in labels) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: 'Thiếu nhãn $label');
        final slot = find.ancestor(
          of: finder,
          matching: find.byType(FittedBox),
        );
        tops.add(tester.getTopLeft(slot.first).dy);
      }
      expect(tops.toSet().length, 1, reason: 'Các nhãn phải cùng một hàng');
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('nhãn thanh dưới không bị cắt chữ ở 320px', (tester) async {
    final client = _emptyClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(320, 568));
      const labels = ['Tổng quan', 'Đội xe', 'Con người', 'Tuyến', 'Chức năng'];
      for (final label in labels) {
        final text = find.text(label);
        expect(text, findsOneWidget, reason: 'Thiếu nhãn $label');
        final paragraph = tester.renderObject<RenderParagraph>(text);
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: 'Nhãn $label bị cắt trên màn hẹp',
        );
        expect(
          find.ancestor(of: text, matching: find.byType(FittedBox)),
          findsWidgets,
          reason: 'Nhãn $label phải co vừa ô thay vì cắt',
        );
      }
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('tùy chỉnh ghim thay một vị trí và lưu vào tài khoản', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);
    final preferences = UserPreferences('responsive-test');

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800), preferences: preferences);
      await tester.tap(find.byTooltip('Chức năng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tùy chỉnh thanh nhanh'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Tất cả chức năng quản trị.'),
        findsNothing,
        reason: 'Sheet chức năng cũ không được che sheet tùy chỉnh',
      );
      final firstSlot = find.byKey(const ValueKey('shortcut-slot-0'));
      await tester.tap(firstSlot);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giám sát').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(await preferences.getStringList('quickDestinations'), [
        'monitor',
        'fleet',
        'people',
        'routes',
      ]);
      expect(find.byTooltip('Giám sát'), findsOneWidget);
      expect(find.byTooltip('Tổng quan'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('chọn chức năng đã có sẽ hoán đổi vị trí và có nút Mặc định', (
    tester,
  ) async {
    final client = _emptyClient();
    addTearDown(client.close);
    final preferences = UserPreferences('swap-test');

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800), preferences: preferences);
      await tester.tap(find.byTooltip('Chức năng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tùy chỉnh thanh nhanh'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('shortcut-slot-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tuyến').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(await preferences.getStringList('quickDestinations'), [
        'routes',
        'fleet',
        'people',
        'dashboard',
      ]);

      await tester.tap(find.byTooltip('Chức năng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tùy chỉnh thanh nhanh'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shortcut-defaults')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(await preferences.getStringList('quickDestinations'), [
        'dashboard',
        'fleet',
        'people',
        'routes',
      ]);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('vuốt xuống danh sách xe tải lại dữ liệu', (tester) async {
    var vehicleRequests = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/xe') {
        vehicleRequests++;
        return _json([
          {
            'id': vehicleRequests,
            'bien_so': '51B-${vehicleRequests.toString().padLeft(3, '0')}',
            'suc_chua': 29,
            'han_dang_kiem': '2027-06-29',
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800));
      await tester.tap(find.text('Đội xe').last);
      await tester.pumpAndSettle();
      expect(find.text('51B-001'), findsOneWidget);
      expect(vehicleRequests, 1);

      await tester.drag(find.text('51B-001'), const Offset(0, 300));
      await tester.pumpAndSettle();

      expect(vehicleRequests, 2);
      expect(find.text('51B-002'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('cấu hình ghim sai được thay bằng bốn mặc định', (tester) async {
    final client = _emptyClient();
    addTearDown(client.close);
    final preferences = UserPreferences('corrupt-test');
    await preferences.setStringList('quickDestinations', [
      'monitor',
      'monitor',
      'unknown',
      'routes',
    ]);

    await http.runWithClient(() async {
      await _pumpShell(tester, const Size(360, 800), preferences: preferences);
      expect(find.byTooltip('Tổng quan'), findsOneWidget);
      expect(find.byTooltip('Giám sát'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('dashboard dùng 3 cột khi đủ rộng', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/thong-ke') {
        return _json({
          'tong_xe': 1,
          'tong_tuyen': 1,
          'tong_hoc_sinh': 1,
          'tong_chuyen_ngay': 1,
          'chuyen_hoan_thanh': 1,
          'so_da_len_xe': 1,
        });
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const DashboardScreen(), const Size(600, 900));
      const labels = [
        'Xe',
        'Tuyến',
        'Học sinh',
        'Chuyến hôm nay',
        'Hoàn thành',
        'Đã lên xe',
      ];
      final tops = [
        for (final label in labels) tester.getTopLeft(find.text(label)).dy,
      ];
      expect(tops[0], tops[1], reason: 'Ba ô đầu phải cùng một hàng');
      expect(tops[1], tops[2], reason: 'Ba ô đầu phải cùng một hàng');
      expect(
        tops[3],
        greaterThan(tops[0]),
        reason: 'Ô thứ tư phải xuống hàng khi đủ rộng',
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}

MockClient _emptyClient() => MockClient((request) async => _json([]));

Future<void> _pumpShell(
  WidgetTester tester,
  Size size, {
  UserPreferences? preferences,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: AdminShell(
        themeMode: ThemeMode.system,
        onThemeModeChanged: (_) async {},
        onLogout: () async {},
        preferences: preferences,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pump(WidgetTester tester, Widget child, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}
