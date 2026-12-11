import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_cropper_platform_interface/image_cropper_platform_interface.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:xe_truong_admin/fleet/quan_ly_service.dart';
import 'package:xe_truong_admin/screens/fleet/tai_xe_page.dart';

class _TestImagePickerPlatform extends ImagePickerPlatform {
  _TestImagePickerPlatform({this.path, this.error});

  final String? path;
  final Object? error;

  @override
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) async {
    if (error case final value?) throw value;
    return path == null ? null : XFile(path!);
  }
}

class _TestImageCropperPlatform extends ImageCropperPlatform {
  _TestImageCropperPlatform(this.error);

  final Object error;

  @override
  Future<CroppedFile?> cropImage({
    required String sourcePath,
    int? maxWidth,
    int? maxHeight,
    CropAspectRatio? aspectRatio,
    ImageCompressFormat compressFormat = ImageCompressFormat.jpg,
    int compressQuality = 90,
    List<PlatformUiSettings>? uiSettings,
  }) async => throw error;

  @override
  Future<CroppedFile?> recoverImage() async => null;
}

Future<void> _moBuocAnh(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  const taiXe = TaiXe(
    id: 9,
    nguoiDungId: 3,
    email: 'taixe@xetruong.vn',
    hoTen: 'Trần Văn Tài Xế',
    soGplx: '790123456789',
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              key: const Key('open-driver-form'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) =>
                    TaiXeFormDialog(taiXe: taiXe, onSubmit: (_) async {}),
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
  for (var step = 0; step < 3; step++) {
    await tester.tap(find.byKey(const Key('tai-xe-form-save')));
    await tester.pumpAndSettle();
  }
  expect(find.text('Bước 4 / 4  ·  Ảnh hồ sơ'), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lỗi khi cắt ảnh được báo và giữ biểu mẫu hoạt động', (
    tester,
  ) async {
    final pickerGoc = ImagePickerPlatform.instance;
    final cropperGoc = ImageCropperPlatform.instance;
    ImagePickerPlatform.instance = _TestImagePickerPlatform(
      path: 'portrait.png',
    );
    ImageCropperPlatform.instance = _TestImageCropperPlatform(
      PlatformException(code: 'crop-error', message: 'Crop unavailable'),
    );
    addTearDown(() {
      ImagePickerPlatform.instance = pickerGoc;
      ImageCropperPlatform.instance = cropperGoc;
    });

    await _moBuocAnh(tester);
    await tester.tap(find.byKey(const Key('tai-xe-photo-anh_chan_dung')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Chọn từ thư viện'), findsOneWidget);
    await tester.ensureVisible(find.text('Chọn từ thư viện'));
    await tester.tap(find.text('Chọn từ thư viện'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.text('Không thể mở hoặc xử lý ảnh. Vui lòng thử lại.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('tai-xe-photo-anh_chan_dung')),
          )
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('lỗi plugin ảnh hiện thông báo và giữ biểu mẫu hoạt động', (
    tester,
  ) async {
    final pickerGoc = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _TestImagePickerPlatform(
      error: PlatformException(
        code: 'picker-error',
        message: 'Picker unavailable',
      ),
    );
    addTearDown(() {
      ImagePickerPlatform.instance = pickerGoc;
    });

    await _moBuocAnh(tester);
    await tester.tap(find.byKey(const Key('tai-xe-photo-anh_chan_dung')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Chọn từ thư viện'), findsOneWidget);
    await tester.ensureVisible(find.text('Chọn từ thư viện'));
    await tester.tap(find.text('Chọn từ thư viện'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.text('Không thể mở hoặc xử lý ảnh. Vui lòng thử lại.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('tai-xe-photo-anh_chan_dung')),
          )
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });
}
