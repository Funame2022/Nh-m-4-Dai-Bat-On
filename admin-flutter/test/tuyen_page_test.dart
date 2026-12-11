import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xe_truong_admin/fleet/quan_ly_service.dart';
import 'package:xe_truong_admin/operations/quan_ly_operations_service.dart';
import 'package:xe_truong_admin/screens/routes/tuyen_page.dart';

import 'support/fake_operations_backend.dart';
import 'support/fake_token_storage.dart';

Future<void> pumpTuyenPage(
  WidgetTester tester,
  FakeOperationsBackend backend,
) async {
  final storage = FakeTokenStorage('saved-token');
  final client = backend.client;

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: TuyenPage(
        operationsService: QuanLyOperationsService(
          client: client,
          storage: storage,
          baseUrl: 'http://api.test',
        ),
        fleetService: QuanLyService(
          client: client,
          storage: storage,
          baseUrl: 'http://api.test',
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> nhap(WidgetTester tester, Key key, String giaTri) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, giaTri);
}

Future<void> chonGio(
  WidgetTester tester,
  Key key,
  String giaTri, {
  bool xacNhan = true,
}) async {
  final nut = find.byKey(key);
  await tester.ensureVisible(nut);
  await tester.tap(nut);
  await tester.pumpAndSettle();

  final picker = tester.widget<CupertinoDatePicker>(
    find.byType(CupertinoDatePicker),
  );
  expect(picker.mode, CupertinoDatePickerMode.time);
  expect(picker.use24hFormat, isTrue);
  final phan = giaTri.split(':').map(int.parse).toList();
  picker.onDateTimeChanged(DateTime(2026, 1, 1, phan[0], phan[1]));
  await tester.pumpAndSettle();
  await tester.tap(find.text(xacNhan ? 'Xong' : 'Hủy').last);
  await tester.pumpAndSettle();
}

Future<void> chon(WidgetTester tester, Key key, String nhan) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
  await tester.tap(find.text(nhan).last);
  await tester.pumpAndSettle();
}

Future<void> chonHocSinh(WidgetTester tester, int hocSinhId) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  final nutChon = find.byKey(const Key('assignment-students'));
  await tester.drag(find.byType(ListView).first, const Offset(0, -400));
  await tester.pumpAndSettle();
  await tester.tap(nutChon);
  await tester.pumpAndSettle();
  final checkbox = find.byKey(Key('assignment-student-$hocSinhId'));
  if (!tester.widget<CheckboxListTile>(checkbox).value!) {
    await tester.tap(checkbox);
  }
  await tester.tap(find.byKey(const Key('assignment-students-confirm')));
  await tester.pumpAndSettle();
}

Future<void> chonViTriBanDo(WidgetTester tester, Key buttonKey) async {
  final button = find.byKey(buttonKey);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));

  final banDo = find.byKey(const Key('map-picker-map'));
  expect(banDo, findsOneWidget);
  await tester.tap(find.byKey(const Key('map-picker-confirm')));
  await tester.pumpAndSettle();
}

FakeOperationsBackend taoBackend() => FakeOperationsBackend(
  xe: [
    {'id': 1, 'bien_so': '51B-111.11', 'suc_chua': 29, 'han_dang_kiem': null},
  ],
  taiXe: [
    {
      'id': 1,
      'nguoi_dung_id': 3,
      'email': 'taixe@xetruong.vn',
      'ho_ten': 'Trần Văn Tài Xế',
      'sdt': null,
      'so_gplx': 'GPLX-1',
      'han_gplx': null,
    },
  ],
  baoMau: [
    {
      'id': 1,
      'nguoi_dung_id': 4,
      'ho_ten': 'Lê Thị Bảo Mẫu',
      'email': 'baomau@xetruong.vn',
      'sdt': null,
    },
  ],
  hocSinh: [
    {
      'id': 1,
      'ma_hs': 'HS001',
      'ho_ten': 'Phạm Gia Bảo',
      'lop_id': 1,
      'anh_url': null,
      'ten_lop': '10A1',
      'ten_truong': 'THPT Thực Hành Sài Gòn',
    },
  ],
);

void main() {
  testWidgets(
    'chặn chọn tài xế ngừng hoạt động cho tuyến mới nhưng giữ lựa chọn tuyến cũ',
    (tester) async {
      final backend = taoBackend()
        ..taiXe.add({
          'id': 2,
          'nguoi_dung_id': 5,
          'email': 'ngung@xetruong.vn',
          'ho_ten': 'Tài xế đã nghỉ',
          'so_gplx': 'GPLX-2',
          'trang_thai': 'NGUNG_HOAT_DONG',
        })
        ..tuyen.add({
          'id': 8,
          'ten_tuyen': 'Tuyến cũ',
          'xe_id': 1,
          'tai_xe_id': 2,
          'bao_mau_id': null,
        });

      await pumpTuyenPage(tester, backend);
      await tester.tap(find.byKey(const Key('tuyen-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tuyen-form-tai-xe')));
      await tester.pumpAndSettle();
      expect(find.text('Tài xế đã nghỉ (ngừng hoạt động)'), findsNothing);
      await tester.tap(find.text('Trần Văn Tài Xế').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tuyen-edit-8')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tuyen-form-tai-xe')));
      await tester.pumpAndSettle();
      expect(find.text('Tài xế đã nghỉ (ngừng hoạt động)'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  for (final kichThuoc in [320.0, 390.0, 768.0]) {
    testWidgets(
      'bố cục điểm dừng thích ứng ở màn rộng ${kichThuoc.toInt()} px',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(kichThuoc, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final backend = taoBackend();
        await pumpTuyenPage(tester, backend);

        await tester.tap(find.byKey(const Key('tuyen-add')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await nhap(tester, const Key('tuyen-form-ten'), 'Tuyến thích ứng');
        await chon(tester, const Key('tuyen-form-xe'), '51B-111.11');
        await chon(tester, const Key('tuyen-form-tai-xe'), 'Trần Văn Tài Xế');
        await chon(tester, const Key('tuyen-form-bao-mau'), 'Lê Thị Bảo Mẫu');

        final tieuDeDiemDung = find.byKey(const Key('tuyen-form-stop-header'));
        expect(
          tester.getRect(tieuDeDiemDung).right,
          lessThanOrEqualTo(kichThuoc),
        );

        for (var index = 0; index < 2; index++) {
          if (index > 0) {
            await tester.ensureVisible(
              find.byKey(const Key('tuyen-form-add-stop')),
            );
            await tester.tap(find.byKey(const Key('tuyen-form-add-stop')));
            await tester.pumpAndSettle();

            final nutXoaDiemMoi = find.byKey(
              const Key('tuyen-form-remove-stop-1'),
            );
            expect(
              tester.widget<IconButton>(nutXoaDiemMoi).onPressed,
              isNotNull,
            );
            await tester.ensureVisible(nutXoaDiemMoi);
            await tester.pumpAndSettle();
            await tester.tap(nutXoaDiemMoi);
            await tester.pumpAndSettle();
            expect(
              find.byKey(const Key('tuyen-form-stop-0-card')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('tuyen-form-stop-1-card')),
              findsNothing,
            );

            await tester.ensureVisible(
              find.byKey(const Key('tuyen-form-add-stop')),
            );
            await tester.tap(find.byKey(const Key('tuyen-form-add-stop')));
            await tester.pumpAndSettle();
          }

          final card = find.byKey(Key('tuyen-form-stop-$index-card'));
          final nutChonViTri = find.byKey(
            Key('tuyen-form-stop-$index-chon-vi-tri'),
          );
          final truongGio = find.byKey(Key('tuyen-form-stop-$index-gio'));
          final tieuDe = find.byKey(Key('tuyen-form-stop-$index-header'));
          final nutXoa = find.byKey(Key('tuyen-form-remove-stop-$index'));
          expect(
            find.byKey(Key('tuyen-form-stop-$index-thu-tu')),
            findsNothing,
          );
          expect(find.text('Điểm dừng ${index + 1}'), findsOneWidget);

          await tester.ensureVisible(card);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final rongThe = tester.getSize(card).width;
          final khungViTri = tester.getRect(nutChonViTri);
          final khungGio = tester.getRect(truongGio);
          final khungTieuDe = tester.getRect(tieuDe);
          final khungXoa = tester.getRect(nutXoa);
          expect(khungXoa.center.dy, closeTo(khungTieuDe.center.dy, 12));
          expect(khungTieuDe.bottom, lessThan(khungGio.top));
          if (index == 0) {
            expect(tester.widget<IconButton>(nutXoa).onPressed, isNull);
          }
          if (kichThuoc < 480) {
            expect(khungViTri.width, greaterThan(rongThe * 0.72));
            expect(khungGio.top, greaterThanOrEqualTo(khungViTri.bottom));
          } else {
            expect(khungViTri.width, greaterThan(120));
            expect(khungGio.center.dy, closeTo(khungViTri.center.dy, 12));
          }

          await nhap(
            tester,
            Key('tuyen-form-stop-$index-ten'),
            'Điểm ${index + 1}',
          );
          await chonViTriBanDo(
            tester,
            Key('tuyen-form-stop-$index-chon-vi-tri'),
          );
          await chonGio(
            tester,
            Key('tuyen-form-stop-$index-gio'),
            '06:${30 + index * 15}',
          );
          if (index == 0) {
            await chonGio(
              tester,
              Key('tuyen-form-stop-$index-gio'),
              '07:00',
              xacNhan: false,
            );
            expect(find.textContaining('06:30'), findsOneWidget);
          } else {
            await tester.tap(
              find.byKey(const Key('tuyen-form-stop-1-gio-clear')),
            );
            await tester.pumpAndSettle();
            expect(find.text('Chọn giờ dự kiến'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        }

        final nutLuu = find.byKey(const Key('tuyen-form-save'));
        await tester.ensureVisible(nutLuu);
        await tester.tap(nutLuu);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Tuyến thích ứng'), findsOneWidget);
        expect(backend.diemDung, hasLength(2));
        expect(backend.diemDung.map((diem) => diem['thu_tu']).toList(), [1, 2]);
        expect(backend.diemDung[0]['gio_du_kien'], '06:30');
        expect(backend.diemDung[1]['gio_du_kien'], isNull);
      },
    );
  }

  testWidgets(
    'tạo tuyến hai điểm dừng, sửa điểm dừng và gán học sinh cùng chiều hai lần',
    (tester) async {
      final backend = taoBackend();
      await pumpTuyenPage(tester, backend);

      expect(find.textContaining('Chưa có tuyến'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tuyen-add')));
      await tester.pumpAndSettle();

      await nhap(tester, const Key('tuyen-form-ten'), 'Tuyến thử');
      await chon(tester, const Key('tuyen-form-xe'), '51B-111.11');
      await chon(tester, const Key('tuyen-form-tai-xe'), 'Trần Văn Tài Xế');
      await chon(tester, const Key('tuyen-form-bao-mau'), 'Lê Thị Bảo Mẫu');

      await nhap(tester, const Key('tuyen-form-stop-0-ten'), 'Điểm A');
      await chonViTriBanDo(tester, const Key('tuyen-form-stop-0-chon-vi-tri'));
      await chonGio(tester, const Key('tuyen-form-stop-0-gio'), '06:30');

      await tester.tap(find.byKey(const Key('tuyen-form-add-stop')));
      await tester.pumpAndSettle();

      await nhap(tester, const Key('tuyen-form-stop-1-ten'), 'Điểm B');
      await chonViTriBanDo(tester, const Key('tuyen-form-stop-1-chon-vi-tri'));
      await chonGio(tester, const Key('tuyen-form-stop-1-gio'), '06:45');

      await tester.ensureVisible(find.byKey(const Key('tuyen-form-save')));
      await tester.tap(find.byKey(const Key('tuyen-form-save')));
      await tester.pumpAndSettle();

      expect(find.text('Tuyến thử'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('diem-dung-row-100')),
          matching: find.text('Điểm A'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('diem-dung-row-101')),
          matching: find.text('Điểm B'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('diem-dung-delete-100')), findsOneWidget);
      expect(find.byKey(const Key('diem-dung-delete-101')), findsOneWidget);
      expect(find.byKey(const Key('diem-dung-form-thu-tu')), findsNothing);

      final nutKeoB = find.byKey(const Key('diem-dung-drag-101'));
      await tester.ensureVisible(nutKeoB);
      final diemTha = tester.getCenter(
        find.byKey(const Key('diem-dung-row-100')),
      );
      await tester.dragFrom(
        tester.getCenter(nutKeoB),
        diemTha - tester.getCenter(nutKeoB),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đã cập nhật thứ tự điểm dừng.'), findsOneWidget);
      final diemDungSauKhiKeo = [...backend.diemDung]
        ..sort((a, b) => (a['thu_tu'] as int).compareTo(b['thu_tu'] as int));
      expect(diemDungSauKhiKeo.map((diem) => diem['id']).toList(), [101, 100]);
      expect(diemDungSauKhiKeo.map((diem) => diem['thu_tu']).toList(), [1, 2]);

      await tester.ensureVisible(find.byKey(const Key('diem-dung-edit-100')));
      await tester.tap(find.byKey(const Key('diem-dung-edit-100')));
      await tester.pumpAndSettle();
      await nhap(tester, const Key('diem-dung-form-ten'), 'Điểm A đã sửa');
      expect(find.text('Giờ dự kiến · 06:30'), findsOneWidget);
      await chonGio(tester, const Key('diem-dung-form-gio'), '07:00');
      await tester.tap(find.byKey(const Key('diem-dung-form-save')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('diem-dung-row-100')),
          matching: find.text('Điểm A đã sửa'),
        ),
        findsOneWidget,
      );
      expect(backend.diemDung[0]['gio_du_kien'], '07:00');
      expect(find.byKey(const Key('diem-dung-form-thu-tu')), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('diem-dung-add')));
      await tester.tap(find.byKey(const Key('diem-dung-add')));
      await tester.pumpAndSettle();
      await nhap(tester, const Key('diem-dung-form-ten'), 'Điểm C');
      await chonViTriBanDo(tester, const Key('diem-dung-form-chon-vi-tri'));
      await tester.ensureVisible(find.byKey(const Key('diem-dung-form-save')));
      await tester.tap(find.byKey(const Key('diem-dung-form-save')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('diem-dung-row-102')),
          matching: find.text('Điểm C'),
        ),
        findsOneWidget,
      );
      expect(
        backend.diemDung.singleWhere((diem) => diem['id'] == 102)['thu_tu'],
        3,
      );

      await tester.ensureVisible(find.byKey(const Key('diem-dung-add')));
      await tester.tap(find.byKey(const Key('diem-dung-add')));
      await tester.pumpAndSettle();
      await nhap(tester, const Key('diem-dung-form-ten'), 'Điểm D');
      await chonViTriBanDo(tester, const Key('diem-dung-form-chon-vi-tri'));
      await tester.ensureVisible(find.byKey(const Key('diem-dung-form-save')));
      await tester.tap(find.byKey(const Key('diem-dung-form-save')));
      await tester.pumpAndSettle();
      expect(
        backend.diemDung.singleWhere((diem) => diem['id'] == 103)['thu_tu'],
        4,
      );

      await chonHocSinh(tester, 1);
      await chon(tester, const Key('assignment-stop'), 'Điểm A đã sửa');
      await chon(tester, const Key('assignment-chieu'), 'Đón sáng (DON_SANG)');
      await tester.ensureVisible(find.byKey(const Key('assignment-submit')));
      await tester.tap(find.byKey(const Key('assignment-submit')));
      await tester.pumpAndSettle();

      final dongDangKy = find.byKey(const Key('assignment-row-1-DON_SANG'));
      expect(dongDangKy, findsOneWidget);
      expect(
        find.descendant(
          of: dongDangKy,
          matching: find.textContaining('Điểm A đã sửa'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('diem-dung-delete-102')));
      await tester.tap(find.byKey(const Key('diem-dung-delete-102')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('diem-dung-delete-confirm-102')));
      await tester.pumpAndSettle();
      expect(backend.diemDung.any((diem) => diem['id'] == 102), isFalse);
      expect(
        backend.diemDung.singleWhere((diem) => diem['id'] == 103)['thu_tu'],
        3,
      );

      await chon(tester, const Key('assignment-stop'), 'Điểm B');
      await tester.ensureVisible(find.byKey(const Key('assignment-submit')));
      await tester.tap(find.byKey(const Key('assignment-submit')));
      await tester.pumpAndSettle();

      expect(backend.assignments, hasLength(1));
      expect(backend.assignments.single['hoc_sinh_id'], 1);
      expect(backend.assignments.single['chieu'], 'DON_SANG');
      expect(backend.assignments.single['diem_dung_id'], 101);

      expect(dongDangKy, findsOneWidget);
      expect(
        find.descendant(
          of: dongDangKy,
          matching: find.textContaining('Điểm B'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dongDangKy,
          matching: find.textContaining('Điểm A đã sửa'),
        ),
        findsNothing,
      );

      backend.loiXoaTuyen = true;
      await tester.scrollUntilVisible(
        find.byKey(const Key('tuyen-delete-10')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const Key('tuyen-delete-10')));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 80));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tuyen-delete-10')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tuyen-delete-confirm')));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Không thể xóa tuyến'), findsOneWidget);
      expect(find.textContaining('Không thể xóa tuyến vì'), findsOneWidget);
      expect(find.text('Tuyến thử'), findsOneWidget);
    },
  );

  testWidgets('chọn tất cả học sinh và phân công cùng lúc', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final backend = FakeOperationsBackend(
      tuyen: [
        {
          'id': 10,
          'ten_tuyen': 'Tuyến thử',
          'xe_id': 1,
          'tai_xe_id': 1,
          'bao_mau_id': null,
        },
      ],
      diemDung: [
        {
          'id': 100,
          'tuyen_id': 10,
          'thu_tu': 1,
          'ten': 'Điểm A',
          'vi_do': 10.7,
          'kinh_do': 106.7,
          'gio_du_kien': '06:30',
        },
      ],
      xe: [
        {'id': 1, 'bien_so': '51B-111.11', 'suc_chua': 29},
      ],
      taiXe: [
        {
          'id': 1,
          'nguoi_dung_id': 3,
          'ho_ten': 'Trần Văn Tài Xế',
          'email': 'taixe@example.test',
          'so_gplx': 'GPLX-1',
        },
      ],
      hocSinh: [
        {
          'id': 1,
          'ma_hs': 'HS001',
          'ho_ten': 'Phạm Gia Bảo',
          'lop_id': 1,
          'ten_lop': '10A1',
          'ten_truong': 'Trường A',
        },
        {
          'id': 2,
          'ma_hs': 'HS002',
          'ho_ten': 'Trần Ngọc Minh Châu',
          'lop_id': 1,
          'ten_lop': '10A1',
          'ten_truong': 'Trường A',
        },
        {
          'id': 3,
          'ma_hs': 'HS003',
          'ho_ten': 'Lê Minh An',
          'lop_id': 1,
          'ten_lop': '10A1',
          'ten_truong': 'Trường A',
        },
      ],
    );
    await pumpTuyenPage(tester, backend);

    expect(find.text('Chi tiết tuyến: Tuyến thử'), findsOneWidget);
    expect(find.text('Phân công học sinh'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final nutChonHocSinh = find.byKey(const Key('assignment-students'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(nutChonHocSinh);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assignment-student-2')));
    await tester.tap(find.byKey(const Key('assignment-students-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Học sinh (2)'), findsOneWidget);

    await tester.tap(nutChonHocSinh);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assignment-students-select-all')));
    await tester.tap(find.byKey(const Key('assignment-students-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Học sinh (3)'), findsOneWidget);

    await chon(tester, const Key('assignment-stop'), 'Điểm A');
    final nutPhanCong = find.byKey(const Key('assignment-submit'));
    await tester.ensureVisible(nutPhanCong);
    await tester.tap(nutPhanCong);
    await tester.pumpAndSettle();

    expect(backend.assignments, hasLength(3));
    expect(backend.assignments.map((item) => item['hoc_sinh_id']).toSet(), {
      1,
      2,
      3,
    });
    expect(backend.assignments.every((item) => item['tuyen_id'] == 10), isTrue);
    expect(
      backend.assignments.every((item) => item['diem_dung_id'] == 100),
      isTrue,
    );
  });

  testWidgets(
    'xóa một phân công rồi chọn tất cả để xóa các phân công còn lại',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final backend = FakeOperationsBackend(
        tuyen: [
          {
            'id': 10,
            'ten_tuyen': 'Tuyến thử',
            'xe_id': 1,
            'tai_xe_id': 1,
            'bao_mau_id': null,
          },
          {
            'id': 11,
            'ten_tuyen': 'Tuyến khác',
            'xe_id': 1,
            'tai_xe_id': 1,
            'bao_mau_id': null,
          },
        ],
        diemDung: [
          {
            'id': 100,
            'tuyen_id': 10,
            'thu_tu': 1,
            'ten': 'Điểm A',
            'vi_do': 10.7,
            'kinh_do': 106.7,
          },
          {
            'id': 101,
            'tuyen_id': 11,
            'thu_tu': 1,
            'ten': 'Điểm B',
            'vi_do': 10.8,
            'kinh_do': 106.8,
          },
        ],
        assignments: [
          {
            'hoc_sinh_id': 1,
            'tuyen_id': 10,
            'diem_dung_id': 100,
            'chieu': 'DON_SANG',
          },
          {
            'hoc_sinh_id': 2,
            'tuyen_id': 10,
            'diem_dung_id': 100,
            'chieu': 'DON_SANG',
          },
          {
            'hoc_sinh_id': 3,
            'tuyen_id': 11,
            'diem_dung_id': 101,
            'chieu': 'DON_SANG',
          },
        ],
        xe: [
          {'id': 1, 'bien_so': '51B-111.11', 'suc_chua': 29},
        ],
        taiXe: [
          {
            'id': 1,
            'nguoi_dung_id': 3,
            'ho_ten': 'Trần Văn Tài Xế',
            'email': 'taixe@example.test',
            'so_gplx': 'GPLX-1',
          },
        ],
        hocSinh: [
          {
            'id': 1,
            'ma_hs': 'HS001',
            'ho_ten': 'Phạm Gia Bảo',
            'lop_id': 1,
            'ten_lop': '10A1',
            'ten_truong': 'Trường A',
          },
          {
            'id': 2,
            'ma_hs': 'HS002',
            'ho_ten': 'Trần Ngọc Minh Châu',
            'lop_id': 1,
            'ten_lop': '10A1',
            'ten_truong': 'Trường A',
          },
          {
            'id': 3,
            'ma_hs': 'HS003',
            'ho_ten': 'Lê Minh An',
            'lop_id': 1,
            'ten_lop': '10A1',
            'ten_truong': 'Trường A',
          },
        ],
      );
      await pumpTuyenPage(tester, backend);

      final nutXoa = find.byKey(const Key('assignment-delete-1-DON_SANG'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(nutXoa);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('assignment-delete-confirm')));
      await tester.pumpAndSettle();

      expect(
        backend.assignments.any(
          (item) =>
              item['hoc_sinh_id'] == 1 &&
              item['tuyen_id'] == 10 &&
              item['chieu'] == 'DON_SANG',
        ),
        isFalse,
      );
      expect(backend.assignments, hasLength(2));

      final nutChonTatCa = find.byKey(const Key('assignment-select-all'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(nutChonTatCa);
      final nutXoaDaChon = find.byKey(const Key('assignment-delete-selected'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(nutXoaDaChon);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('assignment-delete-confirm')));
      await tester.pumpAndSettle();

      expect(backend.assignments, hasLength(1));
      expect(backend.assignments.single['tuyen_id'], 11);
      expect(find.text('Chưa có đăng ký.'), findsOneWidget);
    },
  );
}
