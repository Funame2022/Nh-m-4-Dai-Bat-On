import 'package:buscare_admin/screens/common.dart';
import 'package:buscare_admin/services/api_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('lỗi khi kéo làm mới được hiển thị thay vì bị bỏ qua', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => finishRefresh(
                context,
                Future<void>.error(
                  const ApiException(
                    'Không thể tải lại danh sách.',
                    statusCode: 503,
                    code: 'LOI_HE_THONG',
                  ),
                ),
              ),
              child: const Text('Làm mới'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Làm mới'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-error-notice')), findsOneWidget);
    expect(find.text('Không thể tải lại danh sách.'), findsOneWidget);
    expect(find.text('HTTP 503 · Mã lỗi: LOI_HE_THONG'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-error-notice')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lỗi được đưa lên trên dialog và có thể đóng riêng', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Form đang mở'),
                      actions: [
                        TextButton(
                          onPressed: () => showError(
                            dialogContext,
                            const ApiException(
                              'Không thể lưu dữ liệu.',
                              statusCode: 409,
                              code: 'DU_LIEU_TRUNG',
                            ),
                          ),
                          child: const Text('Báo lỗi'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('Mở form'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Mở form'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Báo lỗi'));
    await tester.pumpAndSettle();

    expect(find.text('Form đang mở'), findsOneWidget);
    expect(find.byKey(const ValueKey('app-error-notice')), findsOneWidget);
    expect(find.text('Không thể lưu dữ liệu.'), findsOneWidget);

    await tester.tap(find.byTooltip('Đóng thông báo lỗi'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-error-notice')), findsNothing);
    expect(find.text('Form đang mở'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
