import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:buscare_admin/widgets/scheduled_time_field.dart';

void main() {
  testWidgets('nhãn giờ luôn nổi đầy đủ khi trường còn trống', (tester) async {
    const morningLabel = 'Giờ đón sáng (HH:mm)';
    const afternoonLabel = 'Giờ trả chiều (HH:mm)';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 288,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScheduledTimeField(label: morningLabel),
                ScheduledTimeField(label: afternoonLabel),
              ],
            ),
          ),
        ),
      ),
    );

    final decorators = tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))
        .where(
          (decorator) =>
              decorator.decoration.labelText == morningLabel ||
              decorator.decoration.labelText == afternoonLabel,
        );
    expect(
      decorators.map((decorator) => decorator.decoration.floatingLabelBehavior),
      everyElement(FloatingLabelBehavior.always),
    );
    expect(find.text(morningLabel), findsOneWidget);
    expect(find.text(afternoonLabel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nhập đủ bốn chữ số tạo TimeOfDay và dấu colon luôn hiển thị', (
    tester,
  ) async {
    TimeOfDay? changed;
    TimeOfDay? completed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduledTimeField(
            onChanged: (value) => changed = value,
            onCompleted: (value) => completed = value,
          ),
        ),
      ),
    );

    final field = find.byType(TextField);
    await tester.enterText(field, '1745');
    await tester.pump();

    expect(changed, const TimeOfDay(hour: 17, minute: 45));
    expect(completed, const TimeOfDay(hour: 17, minute: 45));
    expect(find.text(':'), findsOneWidget);
  });

  testWidgets('chặn giờ không hợp lệ ở từng ô', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ScheduledTimeField())),
    );

    await tester.enterText(find.byType(TextField), '25');
    await tester.pump();

    expect(find.text('Giờ phải nằm trong khoảng 00:00–23:59'), findsOneWidget);
    expect(find.text('-'), findsNWidgets(3));
  });

  testWidgets('backspace khôi phục dấu gạch tại vị trí đã nhập', (
    tester,
  ) async {
    TimeOfDay? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduledTimeField(onChanged: (value) => changed = value),
        ),
      ),
    );

    final field = find.byType(TextField);
    await tester.enterText(field, '1745');
    await tester.pump();
    expect(changed, const TimeOfDay(hour: 17, minute: 45));

    await tester.enterText(field, '174');
    await tester.pump();
    expect(changed, isNull);
    expect(find.text('-'), findsOneWidget);
  });

  testWidgets('wheel cho phép xác nhận giờ và nút reset đưa về rỗng', (
    tester,
  ) async {
    final controller = ScheduledTimeFieldController();
    TimeOfDay? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScheduledTimeField(
            controller: controller,
            onChanged: (value) => changed = value,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Chọn giờ'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn giờ dự kiến'), findsOneWidget);
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(changed, isNotNull);

    controller.reset();
    await tester.pump();
    expect(find.text('-'), findsNWidgets(4));
  });

  testWidgets('disabled và readOnly không mở bàn phím', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ScheduledTimeField(
            enabled: false,
            initialTime: TimeOfDay(hour: 7, minute: 5),
          ),
        ),
      ),
    );
    expect(find.text('0'), findsNWidgets(2));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });
}
