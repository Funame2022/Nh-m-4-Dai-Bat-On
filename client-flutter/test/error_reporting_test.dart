import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/api_service.dart';
import 'package:school_bus_client/widgets/ui_effects.dart';

void main() {
  testWidgets('lỗi API luôn xuất hiện phía trên dialog đang thao tác', (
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
                      title: const Text('Cửa sổ đang thao tác'),
                      actions: [
                        TextButton(
                          onPressed: () => showAppError(
                            dialogContext,
                            const ApiException(
                              'Không có quyền lưu.',
                              statusCode: 403,
                              code: 'KHONG_CO_QUYEN',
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

    expect(find.text('Cửa sổ đang thao tác'), findsOneWidget);
    expect(find.byKey(const ValueKey('app-error-notice')), findsOneWidget);
    expect(find.text('Không có quyền lưu.'), findsOneWidget);
    expect(find.text('HTTP 403 · Mã lỗi: KHONG_CO_QUYEN'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-error-notice')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
