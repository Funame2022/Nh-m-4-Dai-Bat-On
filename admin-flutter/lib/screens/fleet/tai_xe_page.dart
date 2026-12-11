import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../fleet/quan_ly_service.dart';
import '../../widgets/brand_background.dart';
import '../../widgets/trang_thai_danh_sach.dart';

class TaiXePage extends StatefulWidget {
  const TaiXePage({super.key, required this.service});

  final QuanLyService service;

  @override
  State<TaiXePage> createState() => _TaiXePageState();
}

class _TaiXePageState extends State<TaiXePage> {
  List<TaiXe> _danhSach = [];
  bool _dangTai = true;
  String? _loi;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    setState(() {
      _dangTai = true;
      _loi = null;
    });

    try {
      final danhSach = await widget.service.layDanhSachTaiXe();
      if (!mounted) return;
      setState(() => _danhSach = danhSach);
    } on QuanLyApiException catch (e) {
      if (!mounted) return;
      setState(() => _loi = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loi = 'Không thể tải danh sách tài xế.');
    } finally {
      if (mounted) setState(() => _dangTai = false);
    }
  }

  Future<void> _moTao() async {
    TaiXe? taiXeMoi;
    final taiLieuDaXuLy = <String>{};
    final thanhCong = await showDialog<bool>(
      context: context,
      builder: (context) => TaiXeFormDialog(
        onSubmit: (duLieu) async {
          if (taiXeMoi == null) {
            taiXeMoi = await widget.service.taoTaiXe(
              email: duLieu.email!,
              matKhau: duLieu.matKhau!,
              hoTen: duLieu.hoTen,
              sdt: duLieu.sdt,
              soGplx: duLieu.soGplx,
              hanGplx: duLieu.hanGplx,
              ngayVaoLam: duLieu.ngayVaoLam,
              trangThai: duLieu.trangThai,
              maCccd: duLieu.maCccd,
              ngayCapCccd: duLieu.ngayCapCccd,
              hanCccd: duLieu.hanCccd,
              hangGplx: duLieu.hangGplx,
              ngayCapGplx: duLieu.ngayCapGplx,
              nguoiLienHeKhanCap: duLieu.nguoiLienHeKhanCap,
              sdtLienHeKhanCap: duLieu.sdtLienHeKhanCap,
            );
          } else {
            await widget.service.capNhatTaiXe(
              taiXeMoi!.id,
              email: duLieu.email,
              hoTen: duLieu.hoTen,
              sdt: duLieu.sdt,
              soGplx: duLieu.soGplx,
              hanGplx: duLieu.hanGplx,
              ngayVaoLam: duLieu.ngayVaoLam,
              trangThai: duLieu.trangThai,
              maCccd: duLieu.maCccd,
              ngayCapCccd: duLieu.ngayCapCccd,
              hanCccd: duLieu.hanCccd,
              hangGplx: duLieu.hangGplx,
              ngayCapGplx: duLieu.ngayCapGplx,
              nguoiLienHeKhanCap: duLieu.nguoiLienHeKhanCap,
              sdtLienHeKhanCap: duLieu.sdtLienHeKhanCap,
            );
          }
          for (final entry in duLieu.anhMoi.entries) {
            if (taiLieuDaXuLy.contains(entry.key)) continue;
            await widget.service.taiLenTaiLieu(
              id: taiXeMoi!.id,
              loai: entry.key,
              noiDung: entry.value,
              mimeType: duLieu.mimeAnh[entry.key]!,
            );
            taiLieuDaXuLy.add(entry.key);
          }
        },
      ),
    );
    if (!mounted || thanhCong != true) return;
    await _tai();
    if (mounted) _thongBao('Đã thêm tài xế.');
  }

  Future<void> _moSua(TaiXe taiXe) async {
    late final TaiXe hoSo;
    try {
      hoSo = await widget.service.layChiTietTaiXe(taiXe.id);
    } on QuanLyApiException catch (e) {
      if (mounted) _thongBao(e.message, laLoi: true);
      return;
    } catch (_) {
      if (mounted) _thongBao('Không thể tải hồ sơ tài xế.', laLoi: true);
      return;
    }
    if (!mounted) return;
    final taiLieuDaXuLy = <String>{};
    final thanhCong = await showDialog<bool>(
      context: context,
      builder: (context) => TaiXeFormDialog(
        taiXe: hoSo,
        onSubmit: (duLieu) async {
          await widget.service.capNhatTaiXe(
            hoSo.id,
            email: duLieu.email,
            hoTen: duLieu.hoTen,
            sdt: duLieu.sdt,
            soGplx: duLieu.soGplx,
            hanGplx: duLieu.hanGplx,
            ngayVaoLam: duLieu.ngayVaoLam,
            trangThai: duLieu.trangThai,
            maCccd: duLieu.maCccd,
            ngayCapCccd: duLieu.ngayCapCccd,
            hanCccd: duLieu.hanCccd,
            hangGplx: duLieu.hangGplx,
            ngayCapGplx: duLieu.ngayCapGplx,
            nguoiLienHeKhanCap: duLieu.nguoiLienHeKhanCap,
            sdtLienHeKhanCap: duLieu.sdtLienHeKhanCap,
          );
          for (final loai in duLieu.taiLieuCanXoa) {
            if (taiLieuDaXuLy.contains(loai)) continue;
            await widget.service.xoaTaiLieuTaiXe(id: hoSo.id, loai: loai);
            taiLieuDaXuLy.add(loai);
          }
          for (final entry in duLieu.anhMoi.entries) {
            if (taiLieuDaXuLy.contains(entry.key)) continue;
            await widget.service.taiLenTaiLieu(
              id: hoSo.id,
              loai: entry.key,
              noiDung: entry.value,
              mimeType: duLieu.mimeAnh[entry.key]!,
            );
            taiLieuDaXuLy.add(entry.key);
          }
        },
      ),
    );
    if (!mounted || thanhCong != true) return;
    await _tai();
    if (mounted) _thongBao('Đã cập nhật tài xế.');
  }

  Future<void> _moThe(TaiXe taiXe) => showDialog<void>(
    context: context,
    builder: (context) => _TheNhanVienDialog(taiXe: taiXe),
  );

  Future<void> _xoa(TaiXe taiXe) async {
    final xacNhan = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tài xế'),
        content: Text(
          'Tài khoản ${taiXe.email} sẽ bị xóa. Bạn chắc chắn muốn tiếp tục?',
        ),
        actions: [
          TextButton(
            key: const Key('tai-xe-delete-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('tai-xe-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa tài khoản'),
          ),
        ],
      ),
    );
    if (!mounted || xacNhan != true) return;

    try {
      await widget.service.xoaTaiXe(taiXe.id);
      if (!mounted) return;
      await _tai();
      if (mounted) _thongBao('Đã xóa tài xế.');
    } on QuanLyApiException catch (e) {
      if (!mounted) return;
      if (_laLoiTaiXeDangDuocTuyenSuDung(e)) {
        await _hienThiKhongTheXoa(taiXe);
      } else {
        _thongBao(e.message, laLoi: true);
      }
    } catch (_) {
      if (mounted) _thongBao('Không thể xóa tài xế.', laLoi: true);
    }
  }

  bool _laLoiTaiXeDangDuocTuyenSuDung(QuanLyApiException e) {
    return e.statusCode == 400 && e.message.contains('tuyen_tai_xe_id_fkey');
  }

  Future<void> _hienThiKhongTheXoa(TaiXe taiXe) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Không thể xóa tài xế'),
        content: Text(
          'Tài xế ${taiXe.hoTen} đang được phân công cho một tuyến. '
          'Vui lòng phân công tài xế khác hoặc gỡ tài xế khỏi tuyến '
          'trước khi xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  void _thongBao(String thongDiep, {bool laLoi = false}) {
    final theme = Theme.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(thongDiep),
          backgroundColor: laLoi ? theme.colorScheme.error : null,
        ),
      );
  }

  String? _canhBaoHanGplx(TaiXe taiXe) {
    final han = taiXe.hanGplx;
    if (han == null) return 'Chưa cập nhật hạn GPLX';
    final today = DateTime.now();
    final homNay = DateTime(today.year, today.month, today.day);
    final ngayHetHan = DateTime(han.year, han.month, han.day);
    final soNgay = ngayHetHan.difference(homNay).inDays;
    if (soNgay < 0) return 'GPLX đã hết hạn';
    if (soNgay <= 30) return 'GPLX sắp hết hạn trong $soNgay ngày';
    return null;
  }

  String _nhanHanGplx(TaiXe taiXe) {
    final han = taiXe.hanGplx;
    if (han == null) return 'Chưa có hạn GPLX';
    final today = DateTime.now();
    final homNay = DateTime(today.year, today.month, today.day);
    final ngayHetHan = DateTime(han.year, han.month, han.day);
    final soNgay = ngayHetHan.difference(homNay).inDays;
    if (soNgay < 0) return 'GPLX hết hạn';
    if (soNgay <= 30) return 'GPLX còn $soNgay ngày';
    return 'GPLX ${dinhDangNgay(han)}';
  }

  Widget _nhanNho(
    BuildContext context, {
    required IconData icon,
    required String text,
    Color? color,
  }) {
    final colors = Theme.of(context).colorScheme;
    final tint = color ?? colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: tint),
          const SizedBox(width: 4),
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: tint, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _noiDung(BuildContext context) {
    if (_dangTai && _danhSach.isEmpty) {
      return const TrangThaiDangTai(thongDiep: 'Đang tải danh sách tài xế...');
    }

    if (_loi != null && _danhSach.isEmpty) {
      return TrangThaiLoi(
        thongDiep: _loi!,
        onThuLai: _tai,
        retryKey: const Key('tai-xe-retry'),
      );
    }

    if (_danhSach.isEmpty) {
      return TrangThaiRong(
        icon: Icons.person_outline,
        thongDiep: 'Chưa có tài xế nào trong hệ thống.',
        onLamMoi: _tai,
        refreshKey: const Key('tai-xe-refresh'),
      );
    }

    final theme = Theme.of(context);
    return Column(
      children: [
        if (_dangTai) const LinearProgressIndicator(),
        if (_loi != null)
          Container(
            color: theme.colorScheme.errorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _loi!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
                TextButton(onPressed: _tai, child: const Text('Thử lại')),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _tai,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: _danhSach.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final taiXe = _danhSach[index];
                final canhBaoGplx = _canhBaoHanGplx(taiXe);
                final mauTrangThai = taiXe.dangHoatDong
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant;
                return Card(
                  key: Key('tai-xe-row-${taiXe.id}'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundImage:
                              taiXe.taiLieuUrls['anh_chan_dung'] == null
                              ? null
                              : NetworkImage(
                                  taiXe.taiLieuUrls['anh_chan_dung']!,
                                ),
                          child: taiXe.taiLieuUrls['anh_chan_dung'] == null
                              ? const Icon(Icons.person_outline)
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                taiXe.hoTen,
                                key: Key('tai-xe-name-${taiXe.id}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${taiXe.maNhanVien}  ·  ${taiXe.sdt ?? taiXe.email}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _nhanNho(
                                    context,
                                    icon: taiXe.dangHoatDong
                                        ? Icons.check_circle_outline
                                        : Icons.pause_circle_outline,
                                    text: taiXe.dangHoatDong
                                        ? 'Đang làm'
                                        : 'Đã nghỉ',
                                    color: mauTrangThai,
                                  ),
                                  _nhanNho(
                                    context,
                                    icon: Icons.folder_open_outlined,
                                    text: 'Hồ sơ ${taiXe.soAnhHoSo}/5',
                                    color: taiXe.soAnhHoSo == 5
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.tertiary,
                                  ),
                                  _nhanNho(
                                    context,
                                    icon: Icons.credit_card_outlined,
                                    text: _nhanHanGplx(taiXe),
                                    color: canhBaoGplx == null
                                        ? theme.colorScheme.onSurfaceVariant
                                        : theme.colorScheme.error,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: Key('tai-xe-card-${taiXe.id}'),
                              tooltip: 'Xem trước thẻ nhân viên',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.badge_outlined),
                              onPressed: () => _moThe(taiXe),
                            ),
                            PopupMenuButton<String>(
                              key: Key('tai-xe-menu-${taiXe.id}'),
                              tooltip: 'Thao tác tài xế',
                              icon: const Icon(Icons.more_vert),
                              onSelected: (value) {
                                if (value == 'edit') {
                                  _moSua(taiXe);
                                } else if (value == 'delete') {
                                  _xoa(taiXe);
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  key: Key('tai-xe-edit-${taiXe.id}'),
                                  value: 'edit',
                                  child: const ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(Icons.edit_outlined),
                                    title: Text('Sửa hồ sơ'),
                                  ),
                                ),
                                PopupMenuItem(
                                  key: Key('tai-xe-delete-${taiXe.id}'),
                                  value: 'delete',
                                  child: const ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(Icons.delete_outline),
                                    title: Text('Xóa tài xế'),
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
              },
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: BrandBackground(child: _noiDung(context)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('tai-xe-add'),
        onPressed: _moTao,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Thêm tài xế'),
      ),
    );
  }
}

class TaiXeFormData {
  const TaiXeFormData({
    this.email,
    this.matKhau,
    required this.hoTen,
    this.sdt,
    required this.soGplx,
    this.hanGplx,
    this.ngayVaoLam,
    required this.trangThai,
    this.maCccd,
    this.ngayCapCccd,
    this.hanCccd,
    this.hangGplx,
    this.ngayCapGplx,
    this.nguoiLienHeKhanCap,
    this.sdtLienHeKhanCap,
    required this.anhMoi,
    required this.mimeAnh,
    required this.taiLieuCanXoa,
  });

  final String? email;
  final String? matKhau;
  final String hoTen;
  final String? sdt;
  final String soGplx;
  final DateTime? hanGplx;
  final DateTime? ngayVaoLam;
  final String trangThai;
  final String? maCccd;
  final DateTime? ngayCapCccd;
  final DateTime? hanCccd;
  final String? hangGplx;
  final DateTime? ngayCapGplx;
  final String? nguoiLienHeKhanCap;
  final String? sdtLienHeKhanCap;
  final Map<String, Uint8List> anhMoi;
  final Map<String, String> mimeAnh;
  final Set<String> taiLieuCanXoa;
}

class TaiXeFormDialog extends StatefulWidget {
  const TaiXeFormDialog({super.key, this.taiXe, required this.onSubmit});

  final TaiXe? taiXe;
  final Future<void> Function(TaiXeFormData duLieu) onSubmit;

  @override
  State<TaiXeFormDialog> createState() => _TaiXeFormDialogState();
}

class _TaiXeFormDialogState extends State<TaiXeFormDialog> {
  final _formKeys = List.generate(4, (_) => GlobalKey<FormState>());
  late final PageController _pageController;
  late final TextEditingController _emailController;
  late final TextEditingController _matKhauController;
  late final TextEditingController _hoTenController;
  late final TextEditingController _sdtController;
  late final TextEditingController _soGplxController;
  late final TextEditingController _maCccdController;
  late final TextEditingController _hangGplxController;
  late final TextEditingController _nguoiLienHeController;
  late final TextEditingController _sdtLienHeController;
  DateTime? _hanGplx;
  DateTime? _ngayVaoLam;
  DateTime? _ngayCapCccd;
  DateTime? _hanCccd;
  DateTime? _ngayCapGplx;
  late String _trangThai;
  final Map<String, Uint8List> _anhMoi = {};
  final Map<String, String> _mimeAnh = {};
  final Set<String> _taiLieuCanXoa = {};
  bool _dangLuu = false;
  bool _dangChonAnh = false;
  bool _dangXuLyAnh = false;
  int _buocHienTai = 0;
  String? _loi;

  bool get _laSua => widget.taiXe != null;
  static const _tenBuoc = [
    'Thông tin cơ bản',
    'GPLX & công việc',
    'Căn cước & liên hệ',
    'Ảnh hồ sơ',
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _emailController = TextEditingController(text: widget.taiXe?.email ?? '');
    _matKhauController = TextEditingController();
    _hoTenController = TextEditingController(text: widget.taiXe?.hoTen ?? '');
    _sdtController = TextEditingController(text: widget.taiXe?.sdt ?? '');
    _soGplxController = TextEditingController(text: widget.taiXe?.soGplx ?? '');
    _maCccdController = TextEditingController(text: widget.taiXe?.maCccd ?? '');
    _hangGplxController = TextEditingController(
      text: widget.taiXe?.hangGplx ?? '',
    );
    _nguoiLienHeController = TextEditingController(
      text: widget.taiXe?.nguoiLienHeKhanCap ?? '',
    );
    _sdtLienHeController = TextEditingController(
      text: widget.taiXe?.sdtLienHeKhanCap ?? '',
    );
    _hanGplx = widget.taiXe?.hanGplx;
    _ngayVaoLam = widget.taiXe?.ngayVaoLam;
    _ngayCapCccd = widget.taiXe?.ngayCapCccd;
    _hanCccd = widget.taiXe?.hanCccd;
    _ngayCapGplx = widget.taiXe?.ngayCapGplx;
    _trangThai = widget.taiXe?.trangThai ?? 'DANG_HOAT_DONG';
  }

  @override
  void dispose() {
    _pageController.dispose();
    _emailController.dispose();
    _matKhauController.dispose();
    _hoTenController.dispose();
    _sdtController.dispose();
    _soGplxController.dispose();
    _maCccdController.dispose();
    _hangGplxController.dispose();
    _nguoiLienHeController.dispose();
    _sdtLienHeController.dispose();
    super.dispose();
  }

  Future<void> _chonNgay(
    DateTime? hienTai,
    ValueChanged<DateTime?> onChanged,
  ) async {
    final now = DateTime.now();
    final chon = await showDatePicker(
      context: context,
      initialDate: hienTai ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 20),
    );
    if (chon != null && mounted) {
      setState(() => onChanged(chon));
    }
  }

  Widget _nutChonNgay(
    String nhan,
    DateTime? ngay,
    ValueChanged<DateTime?> onChanged,
    String khoa,
  ) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          key: Key(khoa),
          onPressed: _dangLuu ? null : () => _chonNgay(ngay, onChanged),
          icon: const Icon(Icons.event_outlined),
          label: Text(ngay == null ? nhan : '$nhan: ${dinhDangNgay(ngay)}'),
        ),
      ),
      if (ngay != null)
        IconButton(
          tooltip: 'Xóa $nhan',
          onPressed: _dangLuu ? null : () => setState(() => onChanged(null)),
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
      final laAnhChanDung = loai == 'anh_chan_dung';
      final cropper = ImageCropper();
      final cropped = await cropper.cropImage(
        sourcePath: picked.path,
        maxWidth: 1600,
        maxHeight: 1600,
        compressQuality: 85,
        aspectRatio: laAnhChanDung
            ? const CropAspectRatio(ratioX: 3, ratioY: 4)
            : null,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Cắt ảnh',
            lockAspectRatio: laAnhChanDung,
          ),
          IOSUiSettings(
            title: 'Cắt ảnh',
            aspectRatioLockEnabled: laAnhChanDung,
          ),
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

  Widget _oTaiLieu(String loai, String nhan, {bool anhChanDung = false}) {
    final taiXe = widget.taiXe;
    final urlHienTai = taiXe?.taiLieuUrls[loai];
    final bytes = _anhMoi[loai];
    final daXoa = _taiLieuCanXoa.contains(loai);
    final coAnh = bytes != null || (!daXoa && urlHienTai != null);

    final theme = Theme.of(context);
    Widget xemTruoc() => ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
        ),
        child: bytes != null
            ? Image.memory(
                key: Key('tai-xe-photo-preview-$loai'),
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
    );
    final nutAnh = OutlinedButton.icon(
      key: Key('tai-xe-photo-$loai'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10),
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
    );
    final nutHoanTac = daXoa
        ? TextButton(
            onPressed: _dangLuu || _dangChonAnh
                ? null
                : () => setState(() => _taiLieuCanXoa.remove(loai)),
            child: const Text('Hoàn tác'),
          )
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: anhChanDung
            ? Row(
                children: [
                  SizedBox(width: 88, height: 112, child: xemTruoc()),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nhan,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 10),
                        nutAnh,
                        ?nutHoanTac,
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 42),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        nhan,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ),
                  AspectRatio(aspectRatio: 1.55, child: xemTruoc()),
                  const SizedBox(height: 8),
                  nutAnh,
                  if (nutHoanTac case final nut?)
                    Align(alignment: Alignment.centerLeft, child: nut),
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
      await _pageController.animateToPage(
        _buocHienTai,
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
      final sdt = _sdtController.text.trim();
      final maCccd = _maCccdController.text.trim();
      final nguoiLienHe = _nguoiLienHeController.text.trim();
      final sdtLienHe = _sdtLienHeController.text.trim();
      await widget.onSubmit(
        TaiXeFormData(
          email: _emailController.text.trim(),
          matKhau: _laSua ? null : _matKhauController.text,
          hoTen: _hoTenController.text.trim(),
          sdt: sdt.isEmpty ? null : sdt,
          soGplx: _soGplxController.text.trim(),
          hanGplx: _hanGplx,
          ngayVaoLam: _ngayVaoLam,
          trangThai: _trangThai,
          maCccd: maCccd.isEmpty ? null : maCccd,
          ngayCapCccd: _ngayCapCccd,
          hanCccd: _hanCccd,
          hangGplx: _hangGplxController.text.trim().isEmpty
              ? null
              : _hangGplxController.text.trim(),
          ngayCapGplx: _ngayCapGplx,
          nguoiLienHeKhanCap: nguoiLienHe.isEmpty ? null : nguoiLienHe,
          sdtLienHeKhanCap: sdtLienHe.isEmpty ? null : sdtLienHe,
          anhMoi: Map.of(_anhMoi),
          mimeAnh: Map.of(_mimeAnh),
          taiLieuCanXoa: Set.of(_taiLieuCanXoa),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on QuanLyApiException catch (e) {
      if (mounted) setState(() => _loi = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _loi = 'Không thể lưu tài xế. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _dangLuu = false);
    }
  }

  Widget _formBuoc(int buoc, List<Widget> noiDung) => Form(
    key: _formKeys[buoc],
    child: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(2, 16, 4, 24),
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
            key: const Key('tai-xe-form-email'),
            controller: _emailController,
            enabled: !_dangLuu,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Email đăng nhập',
              helperText: _laSua ? 'Dùng để đăng nhập. Có thể đổi sau.' : null,
              prefixIcon: const Icon(Icons.alternate_email),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return 'Vui lòng nhập email';
              if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                return 'Email không hợp lệ';
              }
              return null;
            },
          ),
          if (_laSua) const SizedBox(height: 18),
          if (!_laSua) ...[
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('tai-xe-form-password'),
              controller: _matKhauController,
              enabled: !_dangLuu,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu tạm thời',
                helperText: 'Ít nhất 6 ký tự',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              validator: (value) {
                if (value == null || value.length < 6) {
                  return 'Mật khẩu phải có ít nhất 6 ký tự';
                }
                return null;
              },
            ),
            const SizedBox(height: 18),
          ],
          TextFormField(
            key: const Key('tai-xe-form-name'),
            controller: _hoTenController,
            enabled: !_dangLuu,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Họ và tên',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) {
                return 'Vui lòng nhập họ tên';
              }
              return null;
            },
          ),
          const SizedBox(height: 18),
          TextFormField(
            key: const Key('tai-xe-form-phone'),
            controller: _sdtController,
            enabled: !_dangLuu,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
        ]);
      case 1:
        return _formBuoc(1, [
          TextFormField(
            key: const Key('tai-xe-form-license'),
            controller: _soGplxController,
            enabled: !_dangLuu,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Số giấy phép lái xe',
              prefixIcon: Icon(Icons.credit_card_outlined),
            ),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) {
                return 'Vui lòng nhập số giấy phép lái xe';
              }
              return null;
            },
          ),
          const SizedBox(height: 18),
          TextFormField(
            key: const Key('tai-xe-form-license-class'),
            controller: _hangGplxController,
            enabled: !_dangLuu,
            decoration: const InputDecoration(
              labelText: 'Hạng giấy phép',
              prefixIcon: Icon(Icons.drive_eta_outlined),
            ),
          ),
          const SizedBox(height: 14),
          _nutChonNgay(
            'Ngày cấp GPLX',
            _ngayCapGplx,
            (value) => _ngayCapGplx = value,
            'tai-xe-form-license-issued',
          ),
          const SizedBox(height: 8),
          _nutChonNgay(
            'Hạn GPLX',
            _hanGplx,
            (value) => _hanGplx = value,
            'tai-xe-form-expiry',
          ),
          const SizedBox(height: 16),
          _nutChonNgay(
            'Ngày bắt đầu làm việc',
            _ngayVaoLam,
            (value) => _ngayVaoLam = value,
            'tai-xe-form-hire-date',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('tai-xe-form-status'),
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
        ]);
      case 2:
        return _formBuoc(2, [
          TextFormField(
            key: const Key('tai-xe-form-cccd'),
            controller: _maCccdController,
            enabled: !_dangLuu,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Số CCCD/CMND',
              prefixIcon: Icon(Icons.badge_outlined),
              helperText: 'Thông tin này chỉ lưu trong hồ sơ bảo mật.',
            ),
            validator: (value) {
              final so = value?.trim() ?? '';
              if (so.isNotEmpty &&
                  !RegExp(r'^(?:\d{9}|\d{12})$').hasMatch(so)) {
                return 'Nhập 9 hoặc 12 chữ số';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          _nutChonNgay(
            'Ngày cấp CCCD',
            _ngayCapCccd,
            (value) => _ngayCapCccd = value,
            'tai-xe-form-cccd-issued',
          ),
          const SizedBox(height: 8),
          _nutChonNgay(
            'Hạn CCCD',
            _hanCccd,
            (value) => _hanCccd = value,
            'tai-xe-form-cccd-expiry',
          ),
          const SizedBox(height: 20),
          Text('Liên hệ khi khẩn cấp', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          TextFormField(
            key: const Key('tai-xe-form-emergency-name'),
            controller: _nguoiLienHeController,
            enabled: !_dangLuu,
            decoration: const InputDecoration(
              labelText: 'Họ tên người liên hệ',
              prefixIcon: Icon(Icons.contact_emergency_outlined),
            ),
            validator: (value) {
              final ten = value?.trim() ?? '';
              final sdt = _sdtLienHeController.text.trim();
              if (ten.isNotEmpty != sdt.isNotEmpty) {
                return 'Nhập đủ họ tên và số điện thoại';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('tai-xe-form-emergency-phone'),
            controller: _sdtLienHeController,
            enabled: !_dangLuu,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Số điện thoại liên hệ',
              prefixIcon: Icon(Icons.phone_in_talk_outlined),
            ),
            validator: (value) {
              final ten = _nguoiLienHeController.text.trim();
              final sdt = value?.trim() ?? '';
              if (ten.isNotEmpty != sdt.isNotEmpty) {
                return 'Nhập đủ họ tên và số điện thoại';
              }
              return null;
            },
          ),
        ]);
      default:
        return _formBuoc(3, [
          Text(
            'Giấy tờ tài xế',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Có thể bổ sung hoặc thay ảnh sau khi lưu hồ sơ.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 12) / 2;
              return Wrap(
                spacing: 12,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: constraints.maxWidth,
                    child: _oTaiLieu(
                      'anh_chan_dung',
                      'Ảnh chân dung 3×4',
                      anhChanDung: true,
                    ),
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
                    child: _oTaiLieu('gplx_truoc', 'GPLX mặt trước'),
                  ),
                  SizedBox(
                    width: width,
                    child: _oTaiLieu('gplx_sau', 'GPLX mặt sau'),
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
          _laSua ? 'Cập nhật tài xế' : 'Thêm tài xế',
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
          key: const Key('tai-xe-form-step-label'),
          style: theme.textTheme.labelLarge?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          switch (_buocHienTai) {
            0 => 'Thông tin liên hệ và tài khoản đăng nhập.',
            1 => 'Thông tin giấy phép và tình trạng công việc.',
            2 => 'Thông tin định danh và liên hệ khẩn cấp.',
            _ => 'Ảnh giấy tờ được lưu riêng trong hồ sơ.',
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
    final dialogHeight = (screen.height - keyboard - 48).clamp(240.0, 620.0);
    final dialogWidth = (screen.width - 32).clamp(0.0, 520.0);
    final nutHuy = TextButton(
      key: const Key('tai-xe-form-cancel'),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      onPressed: _dangLuu ? null : () => Navigator.of(context).pop(false),
      child: const Text('Hủy'),
    );
    final nutQuayLai = TextButton(
      key: const Key('tai-xe-form-back'),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      onPressed: _dangLuu ? null : _quayLai,
      child: const Text('Quay lại'),
    );
    final nutHuyGon = IconButton(
      key: const Key('tai-xe-form-cancel'),
      tooltip: 'Hủy',
      onPressed: _dangLuu ? null : () => Navigator.of(context).pop(false),
      icon: const Icon(Icons.close_rounded),
    );
    final nutQuayLaiGon = IconButton(
      key: const Key('tai-xe-form-back'),
      tooltip: 'Quay lại',
      onPressed: _dangLuu ? null : _quayLai,
      icon: const Icon(Icons.arrow_back_rounded),
    );
    final nutTiepTuc = FilledButton(
      key: const Key('tai-xe-form-save'),
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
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
          key: const Key('tai-xe-form-container'),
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
                          key: const Key('tai-xe-form-error'),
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
                      return Row(
                        key: const Key('tai-xe-form-actions'),
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          nutHuyGon,
                          if (_buocHienTai > 0) nutQuayLaiGon,
                          nutTiepTuc,
                        ],
                      );
                    }
                    return Row(
                      key: const Key('tai-xe-form-actions'),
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

class _TheNhanVienDialog extends StatefulWidget {
  const _TheNhanVienDialog({required this.taiXe});

  final TaiXe taiXe;

  @override
  State<_TheNhanVienDialog> createState() => _TheNhanVienDialogState();
}

class _TheNhanVienDialogState extends State<_TheNhanVienDialog> {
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
    final url = widget.taiXe.taiLieuUrls['anh_chan_dung'];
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
      if (bytes == null) {
        return Icon(Icons.person_outline, size: size * 0.55);
      }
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
        final bytes = byteData.buffer.asUint8List();
        final document = pw.Document();
        document.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(
              85.6 * PdfPageFormat.mm,
              54 * PdfPageFormat.mm,
            ),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.fill),
          ),
        );
        await Printing.layoutPdf(
          name: 'the-nhan-vien-${widget.taiXe.maNhanVien}.pdf',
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
    final taiXe = widget.taiXe;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Xem trước thẻ nhân viên'),
      content: Column(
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
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(19),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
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
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              taiXe.hoTen,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(taiXe.maNhanVien),
                            const SizedBox(height: 4),
                            const Text('Tài xế'),
                            if (taiXe.sdt?.isNotEmpty == true) ...[
                              const SizedBox(height: 4),
                              Text(taiXe.sdt!),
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
      actions: [
        TextButton(
          onPressed: _dangIn ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton.icon(
          key: const Key('tai-xe-card-print'),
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
