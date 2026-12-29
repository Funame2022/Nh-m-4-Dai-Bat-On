import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';

class DriverDocumentsScreen extends StatefulWidget {
  const DriverDocumentsScreen({required this.driver, super.key});

  final Map<String, dynamic> driver;

  @override
  State<DriverDocumentsScreen> createState() => _DriverDocumentsScreenState();
}

enum _DocumentSource { camera, gallery, file }

class _PickedDocument {
  const _PickedDocument({
    required this.bytes,
    required this.contentType,
    required this.fileName,
  });

  final List<int> bytes;
  final String contentType;
  final String fileName;
}

class _DriverDocumentsScreenState extends State<DriverDocumentsScreen> {
  static const _documentLabels = {
    'CCCD_TREN': 'CCCD mặt trước',
    'CCCD_DUOI': 'CCCD mặt sau',
    'GPLX_TREN': 'GPLX mặt trước',
    'GPLX_DUOI': 'GPLX mặt sau',
    'KHAM_SUCKHOE': 'Giấy khám sức khỏe',
    'XET_NGHIEM_MA_TUY': 'Phiếu xét nghiệm ma túy',
    'BIEN_BAN_NONG_DO_CON': 'Biên bản nồng độ cồn theo chuyến',
    'ANH_CHAN_DUNG': 'Ảnh chân dung',
    'NGHIEPVU_VANTAI': 'Chứng chỉ nghiệp vụ vận tải',
    'HOPDONG': 'Hợp đồng lao động',
    'DAO_TAO': 'Chứng nhận đào tạo',
    'SO_CAP_CUU': 'Chứng nhận sơ cấp cứu',
  };
  static const _fieldLabels = {
    'ho_ten': 'Họ và tên',
    'ngay_sinh': 'Ngày sinh',
    'ma_cccd': 'Số CCCD',
    'ngay_cap_cccd': 'Ngày cấp CCCD',
    'han_cccd': 'Hạn CCCD',
    'que_quan': 'Quê quán',
    'dia_chi_thuong_tru': 'Địa chỉ thường trú',
    'so_gplx': 'Số GPLX',
    'hang_gplx': 'Hạng GPLX',
    'ngay_cap_gplx': 'Ngày cấp GPLX',
    'han_gplx': 'Hạn GPLX',
    'ngay_kham_suc_khoe': 'Ngày khám sức khỏe',
    'han_kham_suc_khoe': 'Hạn giấy khám sức khỏe',
    'ngay_lay_mau': 'Ngày lấy mẫu',
    'ngay_ky_xet_nghiem': 'Ngày ký / lập biên bản',
    'han_xet_nghiem': 'Hạn phiếu xét nghiệm',
  };
  static const _profileFields = {
    'ho_ten',
    'ngay_sinh',
    'ma_cccd',
    'ngay_cap_cccd',
    'han_cccd',
    'que_quan',
    'dia_chi_thuong_tru',
    'so_gplx',
    'hang_gplx',
    'ngay_cap_gplx',
    'han_gplx',
  };
  static const _fallbackFieldsByDocument = {
    'CCCD_TREN': ['ho_ten', 'ngay_sinh', 'ma_cccd', 'han_cccd'],
    'CCCD_DUOI': ['que_quan', 'dia_chi_thuong_tru'],
    'GPLX_TREN': ['so_gplx', 'hang_gplx', 'ngay_cap_gplx', 'han_gplx'],
    'GPLX_DUOI': ['so_gplx', 'hang_gplx', 'han_gplx'],
    'KHAM_SUCKHOE': ['ngay_kham_suc_khoe', 'han_kham_suc_khoe'],
    'XET_NGHIEM_MA_TUY': [
      'ngay_lay_mau',
      'ngay_ky_xet_nghiem',
      'han_xet_nghiem',
    ],
    'BIEN_BAN_NONG_DO_CON': ['ngay_ky_xet_nghiem'],
  };

  late Future<Map<String, dynamic>> _future;
  final Set<int> _busyDocumentIds = {};
  bool _savingPolicy = false;

  int get _driverId => int.parse(widget.driver['id'].toString());

  @override
  void initState() {
    super.initState();
    _future = ApiService.getDriverCredentialDocuments(_driverId);
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.getDriverCredentialDocuments(_driverId);
    });
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  Future<void> _openOriginal(Map<String, dynamic> document) async {
    try {
      final result = await ApiService.getCredentialViewUrl(
        _driverId,
        int.parse(document['id'].toString()),
      );
      final signedUrl = result['signedUrl']?.toString();
      if (signedUrl == null ||
          signedUrl.isEmpty ||
          !await launchUrl(
            Uri.parse(signedUrl),
            mode: LaunchMode.externalApplication,
          )) {
        _showMessage('Không thể mở file gốc trên thiết bị.', isError: true);
      }
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _uploadDocument() async {
    final type = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Chọn giấy tờ / tài liệu'),
        children: [
          for (final entry in _documentLabels.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, entry.key),
              child: Text(entry.value),
            ),
        ],
      ),
    );
    if (type == null || !mounted) return;

    final details = await _requestUploadDetails(type);
    if (details == null || !mounted) return;
    if (details['hanSuDung']?.isEmpty == true &&
        (type == 'KHAM_SUCKHOE' || type == 'XET_NGHIEM_MA_TUY')) {
      try {
        final code = type == 'KHAM_SUCKHOE'
            ? 'KHOE_NGAY_HIEU_LUC'
            : 'MA_TUY_NGAY_HIEU_LUC';
        final policies = await ApiService.getDriverDocumentExpiryPolicies();
        final matches = policies
            .whereType<Map<String, dynamic>>()
            .where(
              (item) =>
                  item['ma_cau_hinh'] == code &&
                  item['xac_nhan_luc'] != null &&
                  item['nguoi_xac_nhan_id'] != null,
            )
            .toList();
        final policy = matches.isEmpty ? null : matches.first;
        if (policy == null) {
          _showMessage(
            'Chưa có thời hạn được Admin xác nhận. Hãy cấu hình bằng nút điều chỉnh trước khi tải file.',
            isError: true,
          );
          return;
        }
        final anchorDate = switch (policy['moc_ngay']) {
          'NGAY_KHAM' => details['ngayCap'],
          'NGAY_LAY_MAU' => details['ngayLayMau'],
          'NGAY_KY' => details['ngayKy'],
          _ => null,
        };
        if (anchorDate == null || anchorDate.isEmpty) {
          _showMessage(
            'Thiếu ngày gốc theo cấu hình thời hạn đã chọn.',
            isError: true,
          );
          return;
        }
      } catch (error) {
        final message = error is ApiException
            ? switch (error.code) {
                'STORAGE_NOT_CONFIGURED' => 'Tính năng lưu trữ giấy tờ chưa được cấu hình. Vui lòng liên hệ quản trị viên.',
                'UPLOAD_TAI_LIEU_THAT_BAI' =>
                  'Không thể tải tài liệu lên kho bảo mật. Vui lòng thử lại.',
                _ => error.toString(),
              }
            : error.toString();
        _showMessage(message, isError: true);
        return;
      }
    }

    final picked = await _pickUploadFile();
    if (picked == null) return;
    final bytes = picked.bytes;
    final contentType = picked.contentType;
    final maxSize = contentType == 'application/pdf'
        ? 20 * 1024 * 1024
        : 10 * 1024 * 1024;
    if (contentType.isEmpty || bytes.isEmpty || bytes.length > maxSize) {
      _showMessage(
        contentType.isEmpty
            ? 'Định dạng file không được hỗ trợ.'
            : 'File vượt quá giới hạn ${maxSize ~/ (1024 * 1024)} MB.',
        isError: true,
      );
      return;
    }

    setState(() => _savingPolicy = true);
    try {
      final document = await ApiService.uploadDriverCredential(
        driverId: _driverId,
        documentType: type,
        fileName: picked.fileName,
        contentType: contentType,
        bytes: bytes,
        issuedDate: _emptyToNull(details['ngayCap']),
        expiryDate: _emptyToNull(details['hanSuDung']),
        sampleDate: _emptyToNull(details['ngayLayMau']),
        signedDate: _emptyToNull(details['ngayKy']),
        tripId: int.tryParse(details['chuyenDiId'] ?? ''),
        confirmConfiguredExpiry: details['xacNhanHanTheoCauHinh'] == 'true',
      );
      final documentId = int.tryParse(document['id']?.toString() ?? '');
      if (documentId != null) {
        await _processOcr(documentId, type);
      } else {
        _showMessage('Đã tải file; không nhận được mã tài liệu để chạy OCR.');
      }
      _reload();
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingPolicy = false);
    }
  }

  Future<_PickedDocument?> _pickUploadFile() async {
    final source = await showModalBottomSheet<_DocumentSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Chọn nguồn giấy tờ',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, _DocumentSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Chụp ảnh trực tiếp'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.pop(context, _DocumentSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Chọn ảnh trong album'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, _DocumentSource.file),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Chọn file PDF hoặc tài liệu'),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return null;
    try {
      if (source == _DocumentSource.file) {
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'heic', 'pdf'],
          compressionQuality: 82,
        );
        if (picked.isEmpty) return null;
        final file = picked.single;
        final extension = file.extension?.toLowerCase() ?? '';
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'heic' => 'image/heic',
          'pdf' => 'application/pdf',
          _ => '',
        };
        return _PickedDocument(
          bytes: await file.readAsBytes(),
          contentType: contentType,
          fileName: file.name,
        );
      }
      final image = await ImagePicker().pickImage(
        source: source == _DocumentSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 4096,
        maxHeight: 4096,
      );
      if (image == null) return null;
      final extension = image.name.split('.').last.toLowerCase();
      final contentType = switch (extension) {
        'png' => 'image/png',
        'heic' => 'image/heic',
        _ => 'image/jpeg',
      };
      return _PickedDocument(
        bytes: await image.readAsBytes(),
        contentType: contentType,
        fileName: image.name,
      );
    } catch (_) {
      if (!mounted) return null;
      _showMessage(
        'Không thể mở Camera/Thư viện. Hãy kiểm tra quyền trong Cài đặt thiết bị.',
        isError: true,
      );
      return null;
    }
  }

  String? _emptyToNull(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();

  Future<Map<String, String>?> _requestUploadDetails(String type) async {
    final needsTrip = type == 'BIEN_BAN_NONG_DO_CON';
    final fields = <String, TextEditingController>{
      if (type == 'KHAM_SUCKHOE') 'ngayCap': TextEditingController(),
      if (type == 'XET_NGHIEM_MA_TUY') ...{
        'ngayLayMau': TextEditingController(),
        'ngayKy': TextEditingController(),
      },
      if (needsTrip) ...{
        'chuyenDiId': TextEditingController(),
        'ngayCap': TextEditingController(),
      },
      if (type == 'GPLX_TREN' ||
          type == 'CCCD_TREN' ||
          type == 'KHAM_SUCKHOE' ||
          type == 'XET_NGHIEM_MA_TUY')
        'hanSuDung': TextEditingController(),
    };
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thông tin trên giấy tờ'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in fields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: entry.value,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: switch (entry.key) {
                        'ngayCap' => 'Ngày cấp / khám (YYYY-MM-DD)',
                        'hanSuDung' =>
                          'Ngày hết hạn nếu in trên giấy (YYYY-MM-DD)',
                        'ngayLayMau' => 'Ngày lấy mẫu (YYYY-MM-DD)',
                        'ngayKy' => 'Ngày ký (YYYY-MM-DD)',
                        'chuyenDiId' => 'Mã chuyến đi',
                        _ => entry.key,
                      },
                    ),
                  ),
                ),
              if (type == 'KHAM_SUCKHOE' || type == 'XET_NGHIEM_MA_TUY')
                const Text(
                  'Nếu giấy tờ không in hạn dùng, hệ thống sẽ áp dụng thời hạn '
                  'được Admin cấu hình và xác nhận.',
                ),
              if (needsTrip)
                const Text(
                  'Biên bản nồng độ cồn chỉ có hiệu lực cho chuyến đã chọn.',
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              final result = {
                for (final entry in fields.entries)
                  entry.key: entry.value.text.trim(),
                'xacNhanHanTheoCauHinh': 'true',
              };
              if (needsTrip &&
                  (result['chuyenDiId']!.isEmpty ||
                      result['ngayCap']!.isEmpty)) {
                return;
              }
              Navigator.pop(context, result);
            },
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
    for (final controller in fields.values) {
      controller.dispose();
    }
    return values;
  }

  Future<void> _processOcr(int documentId, String documentType) async {
    final job = await ApiService.requestDriverDocumentOcr(
      driverId: _driverId,
      documentId: documentId,
    );
    final jobId = job['id']?.toString();
    if (jobId == null || jobId.isEmpty) {
      _showMessage(
        'Tài liệu đã tải lên nhưng không thể theo dõi OCR.',
        isError: true,
      );
      return;
    }
    _showMessage('Đang kiểm tra chất lượng ảnh và đọc giấy tờ…');
    Map<String, dynamic> result = job;
    for (var attempt = 0; attempt < 90; attempt++) {
      if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 1));
      result = await ApiService.getDriverOcrJob(
        driverId: _driverId,
        jobId: jobId,
      );
      final status = result['trang_thai']?.toString();
      if (const {
        'QUALITY_FAILED',
        'NEEDS_MANUAL_INPUT',
        'READY_FOR_REVIEW',
        'FAILED',
      }.contains(status)) {
        break;
      }
    }
    if (!mounted) return;
    final status = result['trang_thai']?.toString();
    if (status == 'QUALITY_FAILED') {
      final issues =
          (result['ket_qua_chat_luong']?['issues'] as List?)
              ?.map((issue) => issue['code']?.toString())
              .whereType<String>()
              .toSet()
              .join(', ') ??
          'Ảnh chưa đọc được';
      _showMessage(
        'Ảnh được giữ lại nhưng không đạt chất lượng ($issues). Hãy chụp lại '
        'hoặc nhập tay và đối chiếu bản gốc.',
        isError: true,
      );
      final fallbackFields =
          _fallbackFieldsByDocument[documentType] ?? const <String>[];
      if (fallbackFields.isNotEmpty) {
        await _enterManualFields(documentId, fallbackFields);
      }
      return;
    }
    if (status == 'FAILED') {
      _showMessage(
        'Dịch vụ xử lý giấy tờ chưa hoàn tất. File gốc vẫn được giữ; có thể thử lại.',
        isError: true,
      );
      await _offerManualFallback(documentId, documentType);
      return;
    }
    if (!const {'NEEDS_MANUAL_INPUT', 'READY_FOR_REVIEW'}.contains(status)) {
      _showMessage(
        'Đang chờ dịch vụ xử lý. File gốc đã lưu và có thể kiểm tra lại sau.',
      );
      await _offerManualFallback(documentId, documentType);
      return;
    }

    final fields = result['ket_qua_truong'];
    if (fields is! Map) {
      _showMessage('Kết quả OCR không hợp lệ; cần nhập tay.', isError: true);
      return;
    }
    final approved = await _chooseOcrFields(fields);
    if (approved != null && approved.isNotEmpty) {
      await ApiService.confirmDriverOcrFields(
        driverId: _driverId,
        jobId: jobId,
        fields: approved,
      );
    }
    final manualKeys = fields.entries
        .where(
          (entry) =>
              entry.value is Map &&
              (entry.value['status']?.toString() == 'MANUAL_REQUIRED' ||
                  (approved != null &&
                      entry.value['status']?.toString() ==
                          'OCR_REVIEW_REQUIRED' &&
                      !approved.contains(entry.key.toString()))),
        )
        .map((entry) => entry.key.toString())
        .toList();
    if (manualKeys.isNotEmpty) {
      await _enterManualFields(documentId, manualKeys);
    }
    _reload();
  }

  Future<void> _offerManualFallback(int documentId, String documentType) async {
    final fields = _fallbackFieldsByDocument[documentType] ?? const <String>[];
    if (fields.isNotEmpty) {
      await _enterManualFields(documentId, fields);
    }
  }

  Future<List<String>?> _chooseOcrFields(Map fields) async {
    final candidates = fields.entries
        .where(
          (entry) =>
              entry.value is Map &&
              entry.value['status']?.toString() == 'OCR_REVIEW_REQUIRED',
        )
        .toList();
    if (candidates.isEmpty) return const [];
    final selected = <String>{};
    return showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Đối chiếu kết quả OCR'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Chọn từng giá trị sau khi so sánh với ảnh gốc. '
                    'Không chọn giá trị chưa được xác nhận.',
                  ),
                  const SizedBox(height: 10),
                  for (final entry in candidates)
                    CheckboxListTile(
                      value: selected.contains(entry.key.toString()),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selected.add(entry.key.toString());
                        } else {
                          selected.remove(entry.key.toString());
                        }
                      }),
                      title: Text(
                        _fieldLabels[entry.key] ?? entry.key.toString(),
                      ),
                      subtitle: Text(entry.value['value']?.toString() ?? ''),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Để sau'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected.toList()),
              child: const Text('Xác nhận mục đã chọn'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _enterManualFields(
    int documentId,
    List<String> fieldNames,
  ) async {
    final controllers = {
      for (final name in fieldNames) name: TextEditingController(),
    };
    final reasonController = TextEditingController();
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nhập tay thông tin chưa đọc được'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Ảnh gốc được giữ nguyên. Đối chiếu từng mục trước khi nhập; '
                  'lý do sẽ được ghi vào lịch sử kiểm tra.',
                ),
                const SizedBox(height: 12),
                for (final entry in controllers.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: entry.value,
                      decoration: InputDecoration(
                        labelText: _fieldLabels[entry.key] ?? entry.key,
                      ),
                    ),
                  ),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(
                    labelText: 'Lý do nhập tay (bắt buộc)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              for (final entry in controllers.entries)
                entry.key: entry.value.text.trim(),
              '_reason': reasonController.text.trim(),
            }),
            child: const Text('Lưu nhập tay'),
          ),
        ],
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    reasonController.dispose();
    if (values == null) return;
    final reason = values.remove('_reason') ?? '';
    if (reason.length < 3) {
      _showMessage('Lý do nhập tay cần có ít nhất 3 ký tự.', isError: true);
      return;
    }
    final profile = <String, Map<String, String>>{};
    final document = <String, Map<String, String>>{};
    for (final entry in values.entries) {
      if (entry.value.isEmpty) continue;
      final target = _profileFields.contains(entry.key) ? profile : document;
      target[entry.key] = {'value': entry.value, 'reason': reason};
    }
    if (profile.isNotEmpty) {
      await ApiService.saveDriverManualFields(
        driverId: _driverId,
        fields: profile,
        sourceDocumentId: documentId,
      );
    }
    if (document.isNotEmpty) {
      await ApiService.saveDriverDocumentManualFields(
        driverId: _driverId,
        documentId: documentId,
        fields: document,
      );
    }
    if (profile.isEmpty && document.isEmpty) {
      _showMessage('Chưa có giá trị nhập tay nào được lưu.');
    }
  }

  Future<void> _verifyDocument(Map<String, dynamic> document) async {
    final documentId = int.parse(document['id'].toString());
    if (!await _confirm(
      'Xác minh tài liệu',
      'Chỉ xác minh sau khi đã đối chiếu nội dung với file gốc.',
    )) {
      return;
    }
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/tai-xe/$_driverId/ho-so-tai-lieu/$documentId/xac-minh',
        body: const {},
      );
      _showMessage('Đã xác minh tài liệu.');
      _reload();
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _submitForReview() async {
    try {
      await ApiService.submitDriverProfileForReview(_driverId);
      _showMessage('Hồ sơ đã được gửi chờ Admin khác duyệt.');
      _reload();
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _review(String decision) async {
    String? reason;
    if (decision == 'TRA_BO_SUNG') {
      reason = await _askReason();
      if (reason == null) return;
    }
    try {
      final result = await ApiService.reviewDriverProfile(
        driverId: _driverId,
        decision: decision,
        reason: reason,
      );
      final message = decision == 'TRA_BO_SUNG'
          ? 'Đã yêu cầu bổ sung.'
          : result['trangThaiHoSo'] == 'PENDING_REVIEW'
          ? 'Đã hoàn tất bước duyệt này; hồ sơ cần Admin độc lập duyệt tiếp.'
          : 'Đã duyệt và kích hoạt hồ sơ.';
      _showMessage(message);
      _reload();
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<String?> _askReason() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Yêu cầu bổ sung'),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Lý do (ít nhất 10 ký tự)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Gửi'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value != null && value.length >= 10 ? value : null;
  }

  Future<void> _configurePolicies() async {
    final policy = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Cấu hình thời hạn hồ sơ'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'KHOE_NGAY_HIEU_LUC'),
            child: Text('Giấy khám sức khỏe'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'MA_TUY_NGAY_HIEU_LUC'),
            child: Text('Phiếu xét nghiệm ma túy'),
          ),
        ],
      ),
    );
    if (policy == null || !mounted) return;
    final daysController = TextEditingController();
    String anchor = policy == 'KHOE_NGAY_HIEU_LUC'
        ? 'NGAY_KHAM'
        : 'NGAY_LAY_MAU';
    final config = await showDialog<(int, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Xác nhận thời hạn áp dụng'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: daysController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Số ngày hiệu lực',
                ),
              ),
              if (policy == 'MA_TUY_NGAY_HIEU_LUC')
                DropdownButtonFormField<String>(
                  initialValue: anchor,
                  items: const [
                    DropdownMenuItem(
                      value: 'NGAY_LAY_MAU',
                      child: Text('Tính từ ngày lấy mẫu'),
                    ),
                    DropdownMenuItem(
                      value: 'NGAY_KY',
                      child: Text('Tính từ ngày ký'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => anchor = value);
                  },
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                final days = int.tryParse(daysController.text.trim());
                if (days != null && days > 0 && days <= 3650) {
                  Navigator.pop(context, (days, anchor));
                }
              },
              child: const Text('Lưu & xác nhận'),
            ),
          ],
        ),
      ),
    );
    daysController.dispose();
    if (config == null) return;
    setState(() => _savingPolicy = true);
    try {
      await ApiService.setDriverDocumentExpiryPolicy(
        policyCode: policy,
        validDays: config.$1,
        dateAnchor: config.$2,
      );
      _showMessage('Đã lưu cấu hình hạn dùng và ghi nhận xác nhận Admin.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingPolicy = false);
    }
  }

  Future<void> _processExisting(Map<String, dynamic> document) async {
    final id = int.parse(document['id'].toString());
    if (_busyDocumentIds.contains(id)) return;
    setState(() => _busyDocumentIds.add(id));
    try {
      await _processOcr(id, document['loai_tai_lieu']?.toString() ?? '');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyDocumentIds.remove(id));
        _reload();
      }
    }
  }

  String _statusText(String? value) => switch (value) {
    'DAT' => 'Đã xác minh',
    'CHO_XAC_MINH' => 'Chờ xác minh',
    'TU_CHOI' => 'Bị từ chối',
    'BI_THU_HOI' => 'Đã thu hồi',
    _ => value ?? 'Chưa rõ',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ giấy tờ tài xế'),
        actions: [
          IconButton(
            tooltip: 'Cấu hình thời hạn',
            onPressed: _savingPolicy ? null : _configurePolicies,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Không tải được hồ sơ giấy tờ.'),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: _reload,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          final data = snapshot.data!;
          final status = data['trangThaiHoSo']?.toString() ?? 'DRAFT';
          final documents = (data['taiLieu'] as List? ?? const [])
              .whereType<Map>()
              .map((entry) => Map<String, dynamic>.from(entry))
              .toList();
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.driver['ho_ten']?.toString() ?? 'Tài xế',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text('Trạng thái hồ sơ: $status'),
                        const SizedBox(height: 8),
                        const Text(
                          'Tài khoản chỉ được kích hoạt sau khi giấy tờ đạt chất lượng '
                          'và hồ sơ được duyệt. Mỗi kết quả OCR phải được đối chiếu '
                          'với file gốc.',
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _savingPolicy ? null : _uploadDocument,
                              icon: const Icon(Icons.upload_file_rounded),
                              label: const Text('Tải giấy tờ lên'),
                            ),
                            if (status != 'PENDING_REVIEW' &&
                                status != 'ACTIVE')
                              FilledButton.icon(
                                onPressed: _submitForReview,
                                icon: const Icon(Icons.send_rounded),
                                label: const Text('Gửi duyệt hồ sơ'),
                              ),
                            if (status == 'PENDING_REVIEW') ...[
                              FilledButton.icon(
                                onPressed: () => _review('DUYET'),
                                icon: const Icon(Icons.verified_rounded),
                                label: const Text('Duyệt'),
                              ),
                              OutlinedButton(
                                onPressed: () => _review('TRA_BO_SUNG'),
                                child: const Text('Yêu cầu bổ sung'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Giấy tờ đã tải lên',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (documents.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Chưa có file gốc nào được tải lên.'),
                    ),
                  ),
                for (final document in documents)
                  Card(
                    child: ListTile(
                      title: Text(
                        _documentLabels[document['loai_tai_lieu']] ??
                            document['loai_tai_lieu']?.toString() ??
                            'Tài liệu',
                      ),
                      subtitle: Text(
                        '${_statusText(document['trang_thai']?.toString())}'
                        ' · Chất lượng ${_statusText(document['trang_thai_chat_luong']?.toString())}'
                        '${document['han_su_dung'] == null ? '' : ' · Hạn ${document['han_su_dung']}'}'
                        '${document['ocr_trang_thai'] == null ? '' : ' · OCR ${document['ocr_trang_thai']}'}',
                      ),
                      isThreeLine: true,
                      leading: Icon(
                        document['trang_thai'] == 'DAT'
                            ? Icons.verified_user_outlined
                            : Icons.description_outlined,
                        color: document['trang_thai'] == 'DAT'
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Thao tác tài liệu',
                        onSelected: (action) async {
                          switch (action) {
                            case 'view':
                              await _openOriginal(document);
                            case 'ocr':
                              await _processExisting(document);
                            case 'verify':
                              await _verifyDocument(document);
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'view',
                            child: Text('Mở file gốc'),
                          ),
                          PopupMenuItem(
                            value: 'ocr',
                            child: Text(
                              document['loai_tai_lieu'] == 'ANH_CHAN_DUNG'
                                  ? 'Kiểm tra chất lượng ảnh'
                                  : 'Kiểm tra ảnh & chạy OCR',
                            ),
                          ),
                          if (document['trang_thai'] != 'DAT')
                            const PopupMenuItem(
                              value: 'verify',
                              child: Text('Xác minh sau khi đối chiếu'),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
