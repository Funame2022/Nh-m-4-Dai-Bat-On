import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xe_truong_admin/fleet/quan_ly_service.dart';
import 'package:xe_truong_admin/screens/fleet/tai_xe_page.dart';

void main() {
  testWidgets(
    'biểu mẫu giữ kích thước ổn định và gửi email mới trên màn hình nhỏ',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(320, 720));
      const taiXe = TaiXe(
        id: 9,
        nguoiDungId: 3,
        email: 'taixe@xetruong.vn',
        hoTen: 'Trần Văn Tài Xế',
        soGplx: '790123456789',
      );
      String? emailDaLuu;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open-driver-form'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => TaiXeFormDialog(
                      taiXe: taiXe,
                      onSubmit: (duLieu) async {
                        emailDaLuu = duLieu.email;
                      },
                    ),
                  ),
                  child: const Text('Mở hồ sơ'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open-driver-form')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(Dialog).last,
        matchesGoldenFile('goldens/tai_xe_form_step_1.png'),
      );

      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('tai-xe-form-email')))
            .enabled,
        isTrue,
      );
      const khungBieuMau = Key('tai-xe-form-container');
      final chieuCaoBanDau = tester.getRect(find.byKey(khungBieuMau)).height;
      await tester.enterText(
        find.byKey(const Key('tai-xe-form-email')),
        'tai.xe.moi@example.test',
      );
      await tester.tap(find.byKey(const Key('tai-xe-form-save')));
      await tester.pumpAndSettle();
      expect(find.text('Bước 2 / 4  ·  GPLX & công việc'), findsOneWidget);
      expect(
        tester.getRect(find.byKey(khungBieuMau)).height,
        closeTo(chieuCaoBanDau, 1),
      );
      final nutHuy = tester.getRect(
        find.byKey(const Key('tai-xe-form-cancel')),
      );
      final nutQuayLai = tester.getRect(
        find.byKey(const Key('tai-xe-form-back')),
      );
      final nutTiepTuc = tester.getRect(
        find.byKey(const Key('tai-xe-form-save')),
      );
      expect(nutHuy.center.dy, closeTo(nutQuayLai.center.dy, 1));
      expect(nutQuayLai.center.dy, closeTo(nutTiepTuc.center.dy, 1));

      await tester.tap(find.byKey(const Key('tai-xe-form-save')));
      await tester.pumpAndSettle();
      expect(find.text('Bước 3 / 4  ·  Căn cước & liên hệ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tai-xe-form-save')));
      await tester.pumpAndSettle();
      expect(find.text('Bước 4 / 4  ·  Ảnh hồ sơ'), findsOneWidget);
      expect(
        tester
            .getRect(find.byKey(const Key('tai-xe-photo-anh_chan_dung')))
            .width,
        greaterThan(
          tester
              .getRect(find.byKey(const Key('tai-xe-photo-cccd_truoc')))
              .width,
        ),
      );
      await expectLater(
        find.byType(Dialog).last,
        matchesGoldenFile('goldens/tai_xe_form_step_4.png'),
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('tai-xe-photo-gplx_sau')),
        120,
        scrollable: find
            .descendant(
              of: find.byType(Dialog).last,
              matching: find.byType(Scrollable),
            )
            .last,
      );
      await tester.pumpAndSettle();
      final anhCuoi = tester.getRect(
        find.byKey(const Key('tai-xe-photo-gplx_sau')),
      );
      final nutLuu = tester.getRect(find.byKey(const Key('tai-xe-form-save')));
      expect(anhCuoi.bottom, lessThanOrEqualTo(nutLuu.top));
      expect(nutLuu.bottom, lessThanOrEqualTo(720));

      await tester.tap(find.byKey(const Key('tai-xe-form-save')));
      await tester.pumpAndSettle();
      expect(emailDaLuu, 'tai.xe.moi@example.test');
      expect(tester.takeException(), isNull);
    },
  );
}
