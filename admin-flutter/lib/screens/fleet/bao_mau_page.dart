import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:http/http.dart' as http;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../fleet/quan_ly_service.dart' show QuanLyApiException;
import '../../operations/quan_ly_operations_service.dart';
import '../../widgets/trang_thai_danh_sach.dart';

class BaoMauPage extends StatefulWidget {
  const BaoMauPage({super.key, required this.service});

  final QuanLyOperationsService service;

  @override
  State<BaoMauPage> createState() => _BaoMauPageState();
}

class _BaoMauPageState extends State<BaoMauPage> {
  bool _dangTai = true;
  bool _chiHienHoatDong = false;
  String _tuKhoa = '';
  String? _loi;
  List<BaoMau> _danhSach = [];

  @override
  void initState() {
    super.initState();
    _taiDanhSach();
  }

  Future<void> _taiDanhSach() async {
    setState(() {
      _dangTai = true;
      _loi = null;
    });
    try {
      final danhSach = await widget.service.layDanhSachBaoMau();
      if (!mounted) return;
      setState(() {
        _danhSach = danhSach;
        _dangTai = false;
      });
    } on QuanLyApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loi = e.message;
        _dangTai = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loi = 'Không thể tải danh sách bảo mẫu.';
        _dangTai = false;
      });
    }
  }

  Future<void> _moBieuMau([BaoMau? baoMau]) async {
    if (baoMau != null) {
      try {
        baoMau = await widget.service.layChiTietBaoMau(baoMau.id);
      } on QuanLyApiException catch (e) {
        if (mounted) _thongBao(e.message, laLoi: true);
        return;
      } catch (_) {
        if (mounted) _thongBao('Không thể tải hồ sơ bảo mẫu.', laLoi: true);
        return;
      }
    }
    if (!mounted) return;
    final hoSoBanDau = baoMau;
    BaoMau? baoMauMoi;
    final taiLieuDaXuLy = <String>{};
    final ketQua = await showDialog<bool>(
      context: context,
      builder: (_) => _BaoMauFormDialog(
        baoMau: hoSoBanDau,
        onSubmit: (duLieu) async {
          if (hoSoBanDau == null && baoMauMoi == null) {
            baoMauMoi = await widget.service.taoBaoMau(
              email: duLieu.email,
              matKhau: duLieu.matKhau!,
              hoTen: duLieu.hoTen,
              sdt: duLieu.sdt,
              ngayVaoLam: duLieu.ngayVaoLam,
              nguoiLienHeKhanCap: duLieu.nguoiLienHeKhanCap,
              sdtLienHeKhanCap: duLieu.sdtLienHeKhanCap,
              chungChiSoCuu: duLieu.chungChiSoCuu,
              hanChungChiSoCuu: duLieu.hanChungChiSoCuu,
              maCccd: duLieu.maCccd,
              ngayCapCccd: duLieu.ngayCapCccd,
              hanCccd: duLieu.hanCccd,
            );
          } else {
            final id = hoSoBanDau?.id ?? baoMauMoi!.id;
            await widget.service.capNhatBaoMau(
              id,
              email: duLieu.email,
              hoTen: duLieu.hoTen,
              sdt: duLieu.sdt,
              ngayVaoLam: duLieu.ngayVaoLam,
              trangThai: duLieu.trangThai,
              nguoiLienHeKhanCap: duLieu.nguoiLienHeKhanCap,
              sdtLienHeKhanCap: duLieu.sdtLienHeKhanCap,
              chungChiSoCuu: duLieu.chungChiSoCuu,
              hanChungChiSoCuu: duLieu.hanChungChiSoCuu,
              maCccd: duLieu.maCccd,
              ngayCapCccd: duLieu.ngayCapCccd,
              hanCccd: duLieu.hanCccd,
            );
          }

          final id = hoSoBanDau?.id ?? baoMauMoi!.id;
          for (final loai in duLieu.taiLieuCanXoa) {
            if (taiLieuDaXuLy.contains(loai)) continue;
            await widget.service.xoaTaiLieuBaoMau(id: id, loai: loai);
            taiLieuDaXuLy.add(loai);
          }
          for (final entry in duLieu.anhMoi.entries) {
            if (taiLieuDaXuLy.contains(entry.key)) continue;
            await widget.service.taiLenTaiLieuBaoMau(
              id: id,
              loai: entry.key,
              noiDung: entry.value,
              mimeType: duLieu.mimeAnh[entry.key]!,
            );
            taiLieuDaXuLy.add(entry.key);
          }
        },
      ),
    );
    if (!mounted || ketQua != true) return;
    await _taiDanhSach();
    if (!mounted) return;
    _thongBao(
      hoSoBanDau == null
          ? 'Đã tạo hồ sơ bảo mẫu.'
          : 'Đã cập nhật hồ sơ bảo mẫu.',
    );
  }

  Future<void> _moChiTiet(BaoMau baoMau) async {
    try {
      final hoSo = await widget.service.layChiTietBaoMau(baoMau.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _BaoMauChiTietDialog(baoMau: hoSo),
      );
    } on QuanLyApiException catch (e) {
      if (mounted) _thongBao(e.message, laLoi: true);
    } catch (_) {
      if (mounted) _thongBao('Không thể tải hồ sơ bảo mẫu.', laLoi: true);
    }
  }

  Future<void> _doiTrangThai(BaoMau baoMau) async {
    try {
      final hoSo = await widget.service.layChiTietBaoMau(baoMau.id);
      await widget.service.capNhatBaoMau(
        hoSo.id,
        email: hoSo.email,
        hoTen: hoSo.hoTen,
        sdt: hoSo.sdt,
        ngayVaoLam: hoSo.ngayVaoLam,
        trangThai: hoSo.dangHoatDong ? 'NGUNG_HOAT_DONG' : 'DANG_HOAT_DONG',
        nguoiLienHeKhanCap: hoSo.nguoiLienHeKhanCap,
        sdtLienHeKhanCap: hoSo.sdtLienHeKhanCap,
        chungChiSoCuu: hoSo.chungChiSoCuu,
        hanChungChiSoCuu: hoSo.hanChungChiSoCuu,
        maCccd: hoSo.maCccd,
        ngayCapCccd: hoSo.ngayCapCccd,
        hanCccd: hoSo.hanCccd,
      );
      if (!mounted) return;
      await _taiDanhSach();
      if (mounted) {
        _thongBao(
          hoSo.dangHoatDong
              ? 'Đã ngừng hoạt động bảo mẫu.'
              : 'Đã kích hoạt lại bảo mẫu.',
        );
      }
    } on QuanLyApiException catch (e) {
      if (mounted) _thongBao(e.message, laLoi: true);
    } catch (_) {
      if (mounted) _thongBao('Không thể cập nhật trạng thái.', laLoi: true);
    }
  }

  Future<void> _moThe(BaoMau baoMau) => showDialog<void>(
    context: context,
    builder: (_) => _TheBaoMauDialog(baoMau: baoMau),
  );

  void _thongBao(String thongDiep, {bool laLoi = false}) {
    final colors = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(thongDiep),
          backgroundColor: laLoi ? colors.error : null,
        ),
      );
  }

  String? _nhanHanChungChi(BaoMau baoMau) {
    final han = baoMau.hanChungChiSoCuu;
    if (han == null) return null;
    final now = DateTime.now();
    final homNay = DateTime(now.year, now.month, now.day);
    final ngayHetHan = DateTime(han.year, han.month, han.day);
    final soNgay = ngayHetHan.difference(homNay).inDays;
    if (soNgay < 0) return 'Chứng chỉ đã hết hạn';
    if (soNgay <= 30) return 'Chứng chỉ sắp hết hạn';
    return null;
  }

  List<BaoMau> get _ketQua {
    final tuKhoa = _tuKhoa.trim().toLowerCase();
    return _danhSach.where((baoMau) {
      if (_chiHienHoatDong && !baoMau.dangHoatDong) return false;
      if (tuKhoa.isEmpty) return true;
      return baoMau.hoTen.toLowerCase().contains(tuKhoa) ||
          baoMau.email.toLowerCase().contains(tuKhoa) ||
          (baoMau.sdt ?? '').contains(tuKhoa);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dangHoatDong = _danhSach.where((item) => item.dangHoatDong).length;
    final chungChiHetHan = _danhSach
        .where((item) => _nhanHanChungChi(item) == 'Chứng chỉ đã hết hạn')
        .length;
    final chungChiSapHetHan = _danhSach
        .where((item) => _nhanHanChungChi(item) == 'Chứng chỉ sắp hết hạn')
        .length;
    final ketQua = _ketQua;

    if (_dangTai) {
      return const TrangThaiDangTai(thongDiep: 'Đang tải hồ sơ bảo mẫu...');
    }
    if (_loi != null) {
      return TrangThaiLoi(
        retryKey: const Key('bao-mau-retry'),
        thongDiep: _loi!,
        onThuLai: _taiDanhSach,
      );
    }

    return RefreshIndicator(
      onRefresh: _taiDanhSach,
      child: ListView(
        key: const Key('bao-mau-list'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Card(
            elevation: 0,
            color: colors.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor: colors.secondary,
                    foregroundColor: colors.onSecondary,
                    child: const Icon(Icons.health_and_safety_outlined),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Đội ngũ bảo mẫu',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$dangHoatDong đang hoạt động · ${_danhSach.length} hồ sơ',
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('bao-mau-add'),
                    onPressed: () => _moBieuMau(),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('Thêm'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                key: const Key('bao-mau-active-count'),
                avatar: const Icon(Icons.verified_user_outlined, size: 18),
                label: Text('$dangHoatDong đang hoạt động'),
              ),
              Chip(
                key: const Key('bao-mau-expired-count'),
                avatar: const Icon(Icons.event_busy_outlined, size: 18),
                label: Text('$chungChiHetHan chứng chỉ hết hạn'),
              ),
              Chip(
                key: const Key('bao-mau-expiring-count'),
                avatar: const Icon(Icons.schedule_outlined, size: 18),
                label: Text('$chungChiSapHetHan sắp hết hạn'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('bao-mau-search'),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Tìm theo tên, email hoặc số điện thoại',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _tuKhoa = value),
          ),
          const SizedBox(height: 8),
          FilterChip(
            key: const Key('bao-mau-filter-active'),
            selected: _chiHienHoatDong,
            label: const Text('Chỉ đang hoạt động'),
            avatar: const Icon(Icons.verified_user_outlined, size: 18),
            onSelected: (value) => setState(() => _chiHienHoatDong = value),
          ),
          const SizedBox(height: 8),
          if (ketQua.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 44),
              child: Column(
                children: [
                  Icon(
                    Icons.person_search_outlined,
                    size: 42,
                    color: colors.outline,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _danhSach.isEmpty
                        ? 'Chưa có hồ sơ bảo mẫu.'
                        : 'Không tìm thấy hồ sơ phù hợp.',
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
            )
          else
            ...ketQua.map(
              (baoMau) => _TheBaoMau(
                baoMau: baoMau,
                onSua: () => _moBieuMau(baoMau),
                onChiTiet: () => _moChiTiet(baoMau),
                onMoThe: () => _moThe(baoMau),
                onToggleTrangThai: () => _doiTrangThai(baoMau),
              ),
            ),
        ],
      ),
    );
  }
}

class _TheBaoMau extends StatelessWidget {
  const _TheBaoMau({
    required this.baoMau,
    required this.onSua,
    required this.onChiTiet,
    required this.onMoThe,
    required this.onToggleTrangThai,
  });

  final BaoMau baoMau;
  final VoidCallback onSua;
  final VoidCallback onChiTiet;
  final VoidCallback onMoThe;
  final VoidCallback onToggleTrangThai;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mauTrangThai = baoMau.dangHoatDong ? colors.primary : colors.error;
    return Card(
      key: Key('bao-mau-card-${baoMau.id}'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: mauTrangThai.withValues(alpha: 0.12),
              foregroundColor: mauTrangThai,
              backgroundImage: baoMau.taiLieuUrls['anh_chan_dung'] == null
                  ? null
                  : NetworkImage(baoMau.taiLieuUrls['anh_chan_dung']!),
              child: baoMau.taiLieuUrls['anh_chan_dung'] == null
                  ? Text(
                      baoMau.hoTen.isEmpty ? '?' : baoMau.hoTen.trim()[0],
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    baoMau.hoTen,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${baoMau.maNhanVien} · ${baoMau.email}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  if (baoMau.sdt?.isNotEmpty == true) ...[
                    const SizedBox(height: 3),
                    Text(baoMau.sdt!, style: theme.textTheme.bodySmall),
                  ],
                  if (baoMau.chungChiSoCuu?.isNotEmpty == true) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.medical_services_outlined,
                          size: 16,
                          color: colors.secondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            baoMau.chungChiSoCuu!,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Chip(
                    key: Key('bao-mau-status-${baoMau.id}'),
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      baoMau.dangHoatDong
                          ? 'Đang hoạt động'
                          : 'Ngừng hoạt động',
                    ),
                    side: BorderSide(
                      color: mauTrangThai.withValues(alpha: 0.3),
                    ),
                    backgroundColor: mauTrangThai.withValues(alpha: 0.08),
                    labelStyle: TextStyle(color: mauTrangThai),
                  ),
                  Chip(
                    key: Key('bao-mau-photos-${baoMau.id}'),
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.photo_library_outlined, size: 16),
                    label: Text('${baoMau.soAnhHoSo}/4 ảnh hồ sơ'),
                  ),
                  if (baoMau.hanChungChiSoCuu != null)
                    _NhanHanChungChi(baoMau: baoMau),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('bao-mau-details-${baoMau.id}'),
                  tooltip: 'Chi tiết hồ sơ',
                  visualDensity: VisualDensity.compact,
                  onPressed: onChiTiet,
                  icon: const Icon(Icons.info_outline_rounded),
                ),
                IconButton(
                  key: Key('bao-mau-card-${baoMau.id}'),
                  tooltip: 'Thẻ nhân viên',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMoThe,
                  icon: const Icon(Icons.badge_outlined),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Thao tác hồ sơ',
                  onSelected: (value) {
                    if (value == 'edit') onSua();
                    if (value == 'toggle') onToggleTrangThai();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Sửa hồ sơ'),
                    ),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(
                        baoMau.dangHoatDong
                            ? 'Ngừng hoạt động'
                            : 'Kích hoạt lại',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NhanHanChungChi extends StatelessWidget {
  const _NhanHanChungChi({required this.baoMau});

  final BaoMau baoMau;

  @override
  Widget build(BuildContext context) {
    final han = baoMau.hanChungChiSoCuu!;
    final now = DateTime.now();
    final ngayConLai = DateTime(
      han.year,
      han.month,
      han.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    final canhBao = ngayConLai < 0
        ? 'Chứng chỉ đã hết hạn'
        : ngayConLai <= 30
        ? 'Chứng chỉ sắp hết hạn'
        : null;
    final colors = Theme.of(context).colorScheme;
    final color = ngayConLai < 0
        ? colors.error
        : ngayConLai <= 30
        ? colors.tertiary
        : colors.onSurfaceVariant;
    return Chip(
      key: Key('bao-mau-certificate-${baoMau.id}'),
      visualDensity: VisualDensity.compact,
      avatar: Icon(
        canhBao == null ? Icons.event_available_outlined : Icons.warning_amber,
        size: 16,
        color: color,
      ),
      label: Text(
        canhBao ?? 'Hạn ${_dinhDangNgayChungChi(han)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      side: BorderSide(color: color.withValues(alpha: 0.35)),
      backgroundColor: color.withValues(alpha: 0.08),
      labelStyle: TextStyle(color: color),
    );
  }

  String _dinhDangNgayChungChi(DateTime ngay) =>
      '${ngay.day.toString().padLeft(2, '0')}/'
      '${ngay.month.toString().padLeft(2, '0')}/${ngay.year}';
}

class _BaoMauFormDialog extends StatefulWidget {
  const _BaoMauFormDialog({this.baoMau, required this.onSubmit});

  final BaoMau? baoMau;
  final Future<void> Function(BaoMauFormData duLieu) onSubmit;

  @override
  State<_BaoMauFormDialog> createState() => _BaoMauFormDialogState();
}

class _BaoMauFormDialogState extends State<_BaoMauFormDialog> {
  final _formKeys = List.generate(4, (_) => GlobalKey<FormState>());
  late final PageController _pageController;
  late final TextEditingController _email;
  late final TextEditingController _matKhau;
  late final TextEditingController _hoTen;
  late final TextEditingController _sdt;
  late final TextEditingController _maCccd;
  late final TextEditingController _nguoiLienHe;
  late final TextEditingController _sdtLienHe;
  late final TextEditingController _chungChi;
  late DateTime? _ngayVaoLam;
  late DateTime? _hanChungChi;
  late DateTime? _ngayCapCccd;
  late DateTime? _hanCccd;
  late String _trangThai;
  final Map<String, Uint8List> _anhMoi = {};
  final Map<String, String> _mimeAnh = {};
  final Set<String> _taiLieuCanXoa = {};
  bool _dangLuu = false;
  bool _dangChonAnh = false;
  bool _dangXuLyAnh = false;
  int _buocHienTai = 0;
  String? _loi;

  bool get _laSua => widget.baoMau != null;
  static const _tenBuoc = [
    'Thông tin cơ bản',
    'Căn cước',
    'Liên hệ & chứng chỉ',
    'Ảnh hồ sơ',
  ];

  @override
  void initState() {
    super.initState();
    final baoMau = widget.baoMau;
    _pageController = PageController();
    _email = TextEditingController(text: baoMau?.email ?? '');
    _matKhau = TextEditingController();
    _hoTen = TextEditingController(text: baoMau?.hoTen ?? '');
    _sdt = TextEditingController(text: baoMau?.sdt ?? '');
    _maCccd = TextEditingController(text: baoMau?.maCccd ?? '');
    _nguoiLienHe = TextEditingController(
      text: baoMau?.nguoiLienHeKhanCap ?? '',
    );
    _sdtLienHe = TextEditingController(text: baoMau?.sdtLienHeKhanCap ?? '');
    _chungChi = TextEditingController(text: baoMau?.chungChiSoCuu ?? '');
    _ngayVaoLam = baoMau?.ngayVaoLam;
    _hanChungChi = baoMau?.hanChungChiSoCuu;
    _ngayCapCccd = baoMau?.ngayCapCccd;
    _hanCccd = baoMau?.hanCccd;
    _trangThai = baoMau?.trangThai ?? 'DANG_HOAT_DONG';
  }

  @override
  void dispose() {
    _pageController.dispose();
    _email.dispose();
    _matKhau.dispose();
    _hoTen.dispose();
    _sdt.dispose();
    _maCccd.dispose();
    _nguoiLienHe.dispose();
    _sdtLienHe.dispose();
    _chungChi.dispose();
    super.dispose();
  }

  String _ngay(DateTime? value) => value == null
      ? 'Chưa chọn'
      : '${value.day.toString().padLeft(2, '0')}/'
            '${value.month.toString().padLeft(2, '0')}/${value.year}';

  Future<void> _chonNgay({
    required String tieuDe,
    required DateTime? giaTri,
    required ValueChanged<DateTime?> onChon,
  }) async {
    final now = DateTime.now();
    final ngay = await showDatePicker(
      context: context,
      initialDate: giaTri ?? now,
      firstDate: DateTime(1980),
      lastDate: DateTime(now.year + 30),
      helpText: tieuDe,
    );
    if (ngay != null && mounted) setState(() => onChon(ngay));
  }

  Widget _nutNgay({
    required String nhan,
    required DateTime? ngay,
    required ValueChanged<DateTime?> onChon,
    required String khoa,
  }) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          key: Key(khoa),
          onPressed: _dangLuu
              ? null
              : () => _chonNgay(tieuDe: nhan, giaTri: ngay, onChon: onChon),
          icon: const Icon(Icons.event_outlined),
          label: Text(ngay == null ? nhan : '$nhan: ${_ngay(ngay)}'),
        ),
      ),
      if (ngay != null)
        IconButton(
          tooltip: 'Xóa $nhan',
          onPressed: _dangLuu ? null : () => setState(() => onChon(null)),
          icon: const Icon(Icons.close),
        ),
    ],
  );

  Future<ImageSource?> _chonNguonAnh() => showDialog<ImageSource>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Chọn ảnh'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Chụp ảnh'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Chọn từ thư viện'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );

  Future<void> _chonAnh(String loai) async {
    if (_dangChonAnh || _dangLuu) return;
    setState(() {
      _dangChonAnh = true;
      _loi = null;
    });
    try {
      final nguon = await _chonNguonAnh();
      if (nguon == null || !mounted) return;
      setState(() => _dangXuLyAnh = true);
      final picked = await ImagePicker().pickImage(
        source: nguon,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (picked == null || !mounted) return;
      final laChanDung = loai == 'anh_chan_dung';
      final cropper = ImageCropper();
      final cropped = await cropper.cropImage(
        sourcePath: picked.path,
        maxWidth: 1600,
        maxHeight: 1600,
        compressQuality: 85,
        aspectRatio: laChanDung
            ? const CropAspectRatio(ratioX: 3, ratioY: 4)
            : null,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Cắt ảnh',
            lockAspectRatio: laChanDung,
          ),
          IOSUiSettings(title: 'Cắt ảnh', aspectRatioLockEnabled: laChanDung),
        ],
      );
      try {
        await cropper.recoverImage();
      } catch (_) {}
      if (cropped == null || !mounted) return;

      final ten = cropped.path.toLowerCase();
      final mime = ten.endsWith('.png')
          ? 'image/png'
          : ten.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      final bytes = await cropped.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() => _loi = 'Ảnh không có dữ liệu. Vui lòng chọn ảnh khác.');
        return;
      }
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() => _loi = 'Ảnh vượt quá giới hạn 5 MB.');
        return;
      }
      setState(() {
        _anhMoi[loai] = bytes;
        _mimeAnh[loai] = mime;
        _taiLieuCanXoa.remove(loai);
        _loi = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loi = 'Không thể mở hoặc xử lý ảnh. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _dangChonAnh = false;
          _dangXuLyAnh = false;
        });
      }
    }
  }

  Widget _oTaiLieu(String loai, String nhan) {
    final urlHienTai = widget.baoMau?.taiLieuUrls[loai];
    final bytes = _anhMoi[loai];
    final daXoa = _taiLieuCanXoa.contains(loai);
    final coAnh = bytes != null || (!daXoa && urlHienTai != null);
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 38,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  nhan,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ),
            AspectRatio(
              aspectRatio: 1.55,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                  ),
                  child: bytes != null
                      ? Image.memory(
                          key: Key('bao-mau-photo-preview-$loai'),
                          bytes,
                          fit: BoxFit.contain,
                          cacheWidth: 720,
                        )
                      : (!daXoa && urlHienTai != null)
                      ? Image.network(
                          urlHienTai,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined, size: 32),
                        )
                      : const Icon(Icons.add_a_photo_outlined, size: 30),
                ),
              ),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: Key('bao-mau-photo-$loai'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: _dangLuu || _dangChonAnh
                  ? null
                  : coAnh
                  ? () => setState(() {
                      _anhMoi.remove(loai);
                      _mimeAnh.remove(loai);
                      if (urlHienTai != null) _taiLieuCanXoa.add(loai);
                    })
                  : () => _chonAnh(loai),
              icon: _dangXuLyAnh
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      coAnh ? Icons.delete_outline : Icons.upload_outlined,
                      size: 18,
                    ),
              label: Text(
                _dangXuLyAnh
                    ? 'Đang xử lý ảnh'
                    : coAnh
                    ? 'Gỡ ảnh'
                    : 'Chọn ảnh',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (daXoa)
              TextButton(
                onPressed: _dangLuu || _dangChonAnh
                    ? null
                    : () => setState(() => _taiLieuCanXoa.remove(loai)),
                child: const Text('Hoàn tác'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _luu() async {
    if (_dangLuu) return;
    FocusScope.of(context).unfocus();
    if (_buocHienTai < _tenBuoc.length - 1) {
      if (!(_formKeys[_buocHienTai].currentState?.validate() ?? false)) return;
      setState(() {
        _buocHienTai += 1;
        _loi = null;
      });
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (!(_formKeys[_buocHienTai].currentState?.validate() ?? false)) return;
    setState(() {
      _dangLuu = true;
      _loi = null;
    });
    try {
      final sdt = _sdt.text.trim();
      final nguoiLienHe = _nguoiLienHe.text.trim();
      final sdtLienHe = _sdtLienHe.text.trim();
      final maCccd = _maCccd.text.trim();
      await widget.onSubmit(
        BaoMauFormData(
          email: _email.text.trim(),
          matKhau: _laSua ? null : _matKhau.text,
          hoTen: _hoTen.text.trim(),
          sdt: sdt.isEmpty ? null : sdt,
          ngayVaoLam: _ngayVaoLam,
          trangThai: _trangThai,
          nguoiLienHeKhanCap: nguoiLienHe.isEmpty ? null : nguoiLienHe,
          sdtLienHeKhanCap: sdtLienHe.isEmpty ? null : sdtLienHe,
          chungChiSoCuu: _chungChi.text.trim().isEmpty
              ? null
              : _chungChi.text.trim(),
          hanChungChiSoCuu: _hanChungChi,
          maCccd: maCccd.isEmpty ? null : maCccd,
          ngayCapCccd: _ngayCapCccd,
          hanCccd: _hanCccd,
          anhMoi: Map.of(_anhMoi),
          mimeAnh: Map.of(_mimeAnh),
          taiLieuCanXoa: Set.of(_taiLieuCanXoa),
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on QuanLyApiException catch (e) {
      if (mounted) setState(() => _loi = e.message);
    } catch (_) {
      if (mounted) setState(() => _loi = 'Không thể lưu hồ sơ bảo mẫu.');
    } finally {
      if (mounted) setState(() => _dangLuu = false);
    }
  }

  Widget _formBuoc(int buoc, List<Widget> noiDung) => Form(
    key: _formKeys[buoc],
    child: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(2, 10, 4, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: noiDung,
      ),
    ),
  );

  Widget _buildBuoc(int buoc, ThemeData theme) {
    switch (buoc) {
      case 0:
        return _formBuoc(0, [
          TextFormField(
            key: const Key('bao-mau-form-email'),
            controller: _email,
            enabled: !_dangLuu,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Email đăng nhập',
              helperText: _laSua ? 'Email này dùng để đăng nhập.' : null,
              prefixIcon: const Icon(Icons.alternate_email),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
                  ? null
                  : 'Email không hợp lệ';
            },
          ),
          if (!_laSua) ...[
            const SizedBox(height: 18),
            TextFormField(
              key: const Key('bao-mau-form-password'),
              controller: _matKhau,
              enabled: !_dangLuu,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu tạm thời',
                helperText: 'Ít nhất 6 ký tự',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              validator: (value) => (value?.length ?? 0) < 6
                  ? 'Mật khẩu phải có ít nhất 6 ký tự'
                  : null,
            ),
          ],
          const SizedBox(height: 18),
          TextFormField(
            key: const Key('bao-mau-form-name'),
            controller: _hoTen,
            enabled: !_dangLuu,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Họ và tên',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Vui lòng nhập họ tên' : null,
          ),
          const SizedBox(height: 18),
          TextFormField(
            key: const Key('bao-mau-form-phone'),
            controller: _sdt,
            enabled: !_dangLuu,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
        ]);
      case 1:
        return _formBuoc(1, [
          TextFormField(
            key: const Key('bao-mau-form-cccd'),
            controller: _maCccd,
            enabled: !_dangLuu,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Số CCCD/CMND',
              helperText: 'Thông tin chỉ lưu trong hồ sơ bảo mật.',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            validator: (value) {
              final so = value?.trim() ?? '';
              return so.isEmpty ||
                      RegExp(r'^(?:[0-9]{9}|[0-9]{12})$').hasMatch(so)
                  ? null
                  : 'Nhập 9 hoặc 12 chữ số';
            },
          ),
          const SizedBox(height: 14),
          _nutNgay(
            nhan: 'Ngày cấp CCCD',
            ngay: _ngayCapCccd,
            onChon: (value) => _ngayCapCccd = value,
            khoa: 'bao-mau-form-cccd-issued',
          ),
          const SizedBox(height: 10),
          _nutNgay(
            nhan: 'Hạn CCCD',
            ngay: _hanCccd,
            onChon: (value) => _hanCccd = value,
            khoa: 'bao-mau-form-cccd-expiry',
          ),
        ]);
      case 2:
        return _formBuoc(2, [
          Text(
            'Liên hệ khi khẩn cấp',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const Key('bao-mau-form-emergency-name'),
            controller: _nguoiLienHe,
            enabled: !_dangLuu,
            decoration: const InputDecoration(
              labelText: 'Họ tên người liên hệ',
              prefixIcon: Icon(Icons.contact_emergency_outlined),
            ),
            validator: (value) =>
                (value?.trim().isNotEmpty ?? false) ==
                    _sdtLienHe.text.trim().isNotEmpty
                ? null
                : 'Nhập đủ tên và số điện thoại',
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('bao-mau-form-emergency-phone'),
            controller: _sdtLienHe,
            enabled: !_dangLuu,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại liên hệ',
              prefixIcon: Icon(Icons.phone_in_talk_outlined),
            ),
            validator: (value) =>
                (value?.trim().isNotEmpty ?? false) ==
                    _nguoiLienHe.text.trim().isNotEmpty
                ? null
                : 'Nhập đủ tên và số điện thoại',
          ),
          const SizedBox(height: 20),
          Text(
            'Chăm sóc và an toàn học sinh',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const Key('bao-mau-form-first-aid'),
            controller: _chungChi,
            enabled: !_dangLuu,
            decoration: const InputDecoration(
              labelText: 'Chứng chỉ sơ cứu / chăm sóc trẻ',
              prefixIcon: Icon(Icons.medical_services_outlined),
            ),
          ),
          const SizedBox(height: 14),
          _nutNgay(
            nhan: 'Hạn chứng chỉ',
            ngay: _hanChungChi,
            onChon: (value) => _hanChungChi = value,
            khoa: 'bao-mau-form-first-aid-expiry',
          ),
          const SizedBox(height: 16),
          _nutNgay(
            nhan: 'Ngày vào làm',
            ngay: _ngayVaoLam,
            onChon: (value) => _ngayVaoLam = value,
            khoa: 'bao-mau-form-hire-date',
          ),
          if (_laSua) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const Key('bao-mau-form-status'),
              initialValue: _trangThai,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Trạng thái làm việc',
                prefixIcon: Icon(Icons.work_outline),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'DANG_HOAT_DONG',
                  child: Text('Đang hoạt động'),
                ),
                DropdownMenuItem(
                  value: 'NGUNG_HOAT_DONG',
                  child: Text('Ngừng hoạt động'),
                ),
              ],
              onChanged: _dangLuu
                  ? null
                  : (value) {
                      if (value != null) setState(() => _trangThai = value);
                    },
            ),
          ],
        ]);
      default:
        return _formBuoc(3, [
          Text(
            'Ảnh giấy tờ được lưu riêng trong hồ sơ.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              final width = (constraints.maxWidth - spacing) / 2;
              return Wrap(
                spacing: spacing,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: width,
                    child: _oTaiLieu('anh_chan_dung', 'Ảnh chân dung 3×4'),
                  ),
                  SizedBox(
                    width: width,
                    child: _oTaiLieu('cccd_truoc', 'CCCD mặt trước'),
                  ),
                  SizedBox(
                    width: width,
                    child: _oTaiLieu('cccd_sau', 'CCCD mặt sau'),
                  ),
                  SizedBox(
                    width: width,
                    child: _oTaiLieu('chung_chi_so_cuu', 'Chứng chỉ sơ cứu'),
                  ),
                ],
              );
            },
          ),
        ]);
    }
  }

  Widget _buildTieuDe(ThemeData theme) {
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _laSua ? 'Cập nhật bảo mẫu' : 'Thêm bảo mẫu',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: List.generate(_tenBuoc.length, (index) {
            final active = index == _buocHienTai;
            final complete = index < _buocHienTai;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index == _tenBuoc.length - 1 ? 0 : 6,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 4,
                  decoration: BoxDecoration(
                    color: active || complete
                        ? colors.primary
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 10),
        Text(
          'Bước ${_buocHienTai + 1} / ${_tenBuoc.length}  ·  ${_tenBuoc[_buocHienTai]}',
          key: const Key('bao-mau-form-step-label'),
          style: theme.textTheme.labelLarge?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          switch (_buocHienTai) {
            0 => 'Thông tin đăng nhập và liên hệ của bảo mẫu.',
            1 => 'Thông tin định danh được giới hạn trong hồ sơ.',
            2 => 'Thông tin công việc và chăm sóc an toàn học sinh.',
            _ => 'Ảnh chân dung, CCCD và chứng chỉ.',
          },
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Future<void> _quayLai() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _buocHienTai -= 1;
      _loi = null;
    });
    await _pageController.previousPage(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final targetHeight = switch (_buocHienTai) {
      0 => 560.0,
      1 => 560.0,
      2 => 710.0,
      _ => 760.0,
    };
    final dialogHeight = (screen.height - keyboard - 48).clamp(
      280.0,
      targetHeight,
    );
    final dialogWidth = (screen.width - 32).clamp(0.0, 520.0);
    final nutHuy = TextButton(
      key: const Key('bao-mau-form-cancel'),
      onPressed: _dangLuu ? null : () => Navigator.of(context).pop(false),
      child: const Text('Hủy'),
    );
    final nutQuayLai = TextButton(
      key: const Key('bao-mau-form-back'),
      onPressed: _dangLuu ? null : _quayLai,
      child: const Text('Quay lại'),
    );
    final nutTiepTuc = FilledButton(
      key: const Key('bao-mau-form-save'),
      onPressed: _dangLuu ? null : _luu,
      child: _dangLuu
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(
              _buocHienTai == _tenBuoc.length - 1 ? 'Lưu hồ sơ' : 'Tiếp tục',
            ),
    );
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
        ),
      ),
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTieuDe(theme),
                const SizedBox(height: 8),
                Divider(color: theme.colorScheme.outlineVariant),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: List.generate(
                      _tenBuoc.length,
                      (index) => _buildBuoc(index, theme),
                    ),
                  ),
                ),
                if (_loi != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _loi!,
                          key: const Key('bao-mau-form-error'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 380) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(children: [nutHuy, const Spacer(), nutTiepTuc]),
                          if (_buocHienTai > 0)
                            Align(
                              alignment: Alignment.centerRight,
                              child: nutQuayLai,
                            ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        nutHuy,
                        const Spacer(),
                        if (_buocHienTai > 0) ...[
                          nutQuayLai,
                          const SizedBox(width: 8),
                        ],
                        nutTiepTuc,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BaoMauFormData {
  const BaoMauFormData({
    required this.email,
    this.matKhau,
    required this.hoTen,
    this.sdt,
    this.ngayVaoLam,
    required this.trangThai,
    this.nguoiLienHeKhanCap,
    this.sdtLienHeKhanCap,
    this.chungChiSoCuu,
    this.hanChungChiSoCuu,
    this.maCccd,
    this.ngayCapCccd,
    this.hanCccd,
    required this.anhMoi,
    required this.mimeAnh,
    required this.taiLieuCanXoa,
  });

  final String email;
  final String? matKhau;
  final String hoTen;
  final String? sdt;
  final DateTime? ngayVaoLam;
  final String trangThai;
  final String? nguoiLienHeKhanCap;
  final String? sdtLienHeKhanCap;
  final String? chungChiSoCuu;
  final DateTime? hanChungChiSoCuu;
  final String? maCccd;
  final DateTime? ngayCapCccd;
  final DateTime? hanCccd;
  final Map<String, Uint8List> anhMoi;
  final Map<String, String> mimeAnh;
  final Set<String> taiLieuCanXoa;
}

class _BaoMauChiTietDialog extends StatelessWidget {
  const _BaoMauChiTietDialog({required this.baoMau});

  final BaoMau baoMau;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      title: Text(baoMau.hoTen),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${baoMau.maNhanVien} · ${baoMau.email}'),
              if (baoMau.sdt?.isNotEmpty == true) Text(baoMau.sdt!),
              const Divider(height: 28),
              Text('Hồ sơ định danh', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              SelectableText('CCCD/CMND: ${baoMau.maCccd ?? 'Chưa cập nhật'}'),
              Text('Ngày cấp CCCD: ${_ngayChiTiet(baoMau.ngayCapCccd)}'),
              Text('Hạn CCCD: ${_ngayChiTiet(baoMau.hanCccd)}'),
              const SizedBox(height: 18),
              Text('Công việc và chứng chỉ', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Text('Ngày vào làm: ${_ngayChiTiet(baoMau.ngayVaoLam)}'),
              Text(
                'Trạng thái: ${baoMau.dangHoatDong ? 'Đang hoạt động' : 'Ngừng hoạt động'}',
              ),
              Text('Chứng chỉ: ${baoMau.chungChiSoCuu ?? 'Chưa cập nhật'}'),
              Text('Hạn chứng chỉ: ${_ngayChiTiet(baoMau.hanChungChiSoCuu)}'),
              const SizedBox(height: 18),
              Text('Liên hệ khẩn cấp', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Text(baoMau.nguoiLienHeKhanCap ?? 'Chưa cập nhật'),
              Text(baoMau.sdtLienHeKhanCap ?? ''),
              const SizedBox(height: 18),
              Text('Ảnh hồ sơ', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final entry in const [
                    ('anh_chan_dung', 'Chân dung'),
                    ('cccd_truoc', 'CCCD mặt trước'),
                    ('cccd_sau', 'CCCD mặt sau'),
                    ('chung_chi_so_cuu', 'Chứng chỉ sơ cứu'),
                  ])
                    if (baoMau.taiLieuUrls[entry.$1] != null)
                      SizedBox(
                        width: 150,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(entry.$2, style: theme.textTheme.labelMedium),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.network(
                                baoMau.taiLieuUrls[entry.$1]!,
                                width: 150,
                                height: 110,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 150,
                                  height: 110,
                                  color: colors.surfaceContainerHighest,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
    );
  }

  String _ngayChiTiet(DateTime? ngay) => ngay == null
      ? 'Chưa cập nhật'
      : '${ngay.day.toString().padLeft(2, '0')}/'
            '${ngay.month.toString().padLeft(2, '0')}/${ngay.year}';
}

class _TheBaoMauDialog extends StatefulWidget {
  const _TheBaoMauDialog({required this.baoMau});

  final BaoMau baoMau;

  @override
  State<_TheBaoMauDialog> createState() => _TheBaoMauDialogState();
}

class _TheBaoMauDialogState extends State<_TheBaoMauDialog> {
  final _theKey = GlobalKey();
  late final Future<Uint8List?> _anhChanDung;
  bool _dangIn = false;
  String? _loi;

  @override
  void initState() {
    super.initState();
    _anhChanDung = _taiAnh();
  }

  Future<Uint8List?> _taiAnh() async {
    final url = widget.baoMau.taiLieuUrls['anh_chan_dung'];
    if (url == null) return null;
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200 ? response.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  Widget _anh({required double size}) => FutureBuilder<Uint8List?>(
    future: _anhChanDung,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      if (bytes == null) return Icon(Icons.person_outline, size: size * 0.55);
      return Image.memory(
        bytes,
        width: size,
        height: size * 1.25,
        fit: BoxFit.cover,
      );
    },
  );

  Future<void> _inThe() async {
    if (_dangIn) return;
    setState(() {
      _dangIn = true;
      _loi = null;
    });
    try {
      await _anhChanDung;
      await WidgetsBinding.instance.endOfFrame;
      final render = _theKey.currentContext?.findRenderObject();
      if (render is! RenderRepaintBoundary) {
        throw StateError('Không thể dựng thẻ nhân viên.');
      }
      final image = await render.toImage(pixelRatio: 3);
      try {
        final byteData = await image.toByteData(format: ImageByteFormat.png);
        if (byteData == null) throw StateError('Không thể tạo ảnh thẻ.');
        final document = pw.Document();
        document.addPage(
          pw.Page(
            pageFormat: const PdfPageFormat(
              85.6 * PdfPageFormat.mm,
              54 * PdfPageFormat.mm,
            ),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(
              pw.MemoryImage(byteData.buffer.asUint8List()),
              fit: pw.BoxFit.fill,
            ),
          ),
        );
        await Printing.layoutPdf(
          name: 'the-nhan-vien-${widget.baoMau.maNhanVien}.pdf',
          onLayout: (_) async => document.save(),
        );
      } finally {
        image.dispose();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loi = 'Không thể tạo hoặc in thẻ. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _dangIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final baoMau = widget.baoMau;
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Xem trước thẻ nhân viên'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: _theKey,
              child: SizedBox(
                width: 360,
                height: 228,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 112,
                        height: double.infinity,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(19),
                          ),
                        ),
                        child: Center(child: _anh(size: 112)),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'THẺ NHÂN VIÊN',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                baoMau.hoTen,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(baoMau.maNhanVien),
                              const SizedBox(height: 4),
                              const Text('Bảo mẫu'),
                              if (baoMau.sdt?.isNotEmpty == true) ...[
                                const SizedBox(height: 4),
                                Text(baoMau.sdt!),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_loi != null) ...[
              const SizedBox(height: 12),
              Text(
                _loi!,
                style: TextStyle(color: colors.error),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _dangIn ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton.icon(
          key: const Key('bao-mau-card-print'),
          onPressed: _dangIn ? null : _inThe,
          icon: _dangIn
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.print_outlined),
          label: const Text('In / lưu PDF'),
        ),
      ],
    );
  }
}
