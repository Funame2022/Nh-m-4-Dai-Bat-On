import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../fleet/quan_ly_service.dart';
import '../../operations/quan_ly_operations_service.dart';
import '../../widgets/brand_background.dart';
import '../../widgets/trang_thai_danh_sach.dart';
import 'map_picker_screen.dart';

String _rutGonGio(String? value) {
  final parts = value?.split(':') ?? const [];
  if (parts.length < 2) return value ?? '';
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour > 23 || minute > 59) {
    return value!;
  }
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}

class _TruongChonGio extends StatelessWidget {
  const _TruongChonGio({
    required this.buttonKey,
    required this.giaTri,
    required this.onChanged,
    required this.enabled,
    this.clearKey,
  });

  final Key buttonKey;
  final String giaTri;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final Key? clearKey;

  DateTime _thoiGianHienTai() {
    final now = DateTime.now();
    final parts = giaTri.split(':');
    final hour = int.tryParse(parts[0]) ?? now.hour;
    final minute = parts.length > 1
        ? int.tryParse(parts[1]) ?? now.minute
        : now.minute;
    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  String _dinhDangGio(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  Future<void> _moBoChon(BuildContext context) async {
    var giaTriDangChon = _thoiGianHienTai();
    final ketQua = await showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          SizedBox(
            height: 216,
            child: CupertinoDatePicker(
              mode: CupertinoDatePickerMode.time,
              use24hFormat: true,
              initialDateTime: giaTriDangChon,
              onDateTimeChanged: (value) => giaTriDangChon = value,
            ),
          ),
          CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(giaTriDangChon),
            child: const Text('Xong'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
      ),
    );
    if (ketQua != null) onChanged(_dinhDangGio(ketQua));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final coGio = giaTri.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: buttonKey,
            onPressed: enabled ? () => _moBoChon(context) : null,
            icon: const Icon(Icons.schedule_outlined),
            label: Text(
              coGio ? 'Giờ dự kiến · $giaTri' : 'Chọn giờ dự kiến',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
            ),
          ),
        ),
        if (coGio)
          IconButton(
            key: clearKey,
            tooltip: 'Xóa giờ dự kiến',
            onPressed: enabled ? () => onChanged('') : null,
            color: colors.onSurfaceVariant,
            icon: const Icon(Icons.close_rounded),
          ),
      ],
    );
  }
}

class TuyenPage extends StatefulWidget {
  const TuyenPage({
    super.key,
    required this.operationsService,
    required this.fleetService,
  });

  final QuanLyOperationsService operationsService;
  final QuanLyService fleetService;

  @override
  State<TuyenPage> createState() => _TuyenPageState();
}

class _TuyenPageState extends State<TuyenPage> {
  List<Tuyen> _tuyen = [];
  List<Xe> _xe = [];
  List<TaiXe> _taiXe = [];
  List<BaoMau> _baoMau = [];
  List<HocSinh> _hocSinh = [];

  int? _selectedId;
  List<DiemDung> _diemDung = [];
  List<DangKyTuyen> _dangKy = [];
  bool _dangTai = true;
  String? _loi;
  bool _dangTaiChiTiet = false;
  String? _loiChiTiet;
  bool _dangXuLyDiemDung = false;
  final Set<int> _hocSinhChon = {};
  final Set<String> _dangKyChon = {};
  bool _dangXuLyDangKy = false;
  int? _diemDungChon;
  String _chieuChon = 'DON_SANG';

  @override
  void initState() {
    super.initState();
    _taiTatCa();
  }

  Future<void> _taiTatCa({int? selectId}) async {
    setState(() {
      _dangTai = true;
      _loi = null;
    });

    try {
      final tuyen = await widget.operationsService.layDanhSachTuyen();
      final xe = await widget.fleetService.layDanhSachXe();
      final taiXe = await widget.fleetService.layDanhSachTaiXe();
      final baoMau = await widget.operationsService.layDanhSachBaoMau();
      final hocSinh = await widget.operationsService.layDanhSachHocSinh();
      if (!mounted) return;

      setState(() {
        _tuyen = tuyen;
        _xe = xe;
        _taiXe = taiXe;
        _baoMau = baoMau;
        _hocSinh = hocSinh;
      });

      final idCanChon =
          selectId ?? _selectedId ?? (tuyen.isNotEmpty ? tuyen.first.id : null);
      if (idCanChon != null && tuyen.any((item) => item.id == idCanChon)) {
        await _chonTuyen(idCanChon);
      } else {
        setState(() {
          _selectedId = null;
          _diemDung = [];
          _dangKy = [];
          _hocSinhChon.clear();
          _diemDungChon = null;
        });
      }
    } on QuanLyApiException catch (e) {
      if (!mounted) return;
      setState(() => _loi = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loi = 'Không thể tải dữ liệu tuyến.');
    } finally {
      if (mounted) setState(() => _dangTai = false);
    }
  }

  Future<void> _chonTuyen(int id) async {
    setState(() {
      if (_selectedId != id) _dangKyChon.clear();
      _selectedId = id;
      _dangTaiChiTiet = true;
      _loiChiTiet = null;
    });

    try {
      final diemDung = await widget.operationsService.layDanhSachDiemDung(id);
      final dangKy = await widget.operationsService.layDanhSachDangKyTuyen(
        tuyenId: id,
      );
      if (!mounted) return;

      setState(() {
        _diemDung = diemDung;
        _dangKy = dangKy;
        _dangKyChon.removeWhere(
          (khoa) => !dangKy.any((item) => _khoaDangKy(item) == khoa),
        );
        if (_hocSinhChon.isEmpty ||
            _hocSinhChon.any(
              (id) => !_hocSinh.any((hocSinh) => hocSinh.id == id),
            )) {
          _hocSinhChon
            ..clear()
            ..addAll(_hocSinh.isEmpty ? const [] : [_hocSinh.first.id]);
        }
        if (_diemDungChon == null ||
            !diemDung.any((diem) => diem.id == _diemDungChon)) {
          _diemDungChon = diemDung.isNotEmpty ? diemDung.first.id : null;
        }
      });
    } on QuanLyApiException catch (e) {
      if (!mounted) return;
      setState(() => _loiChiTiet = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loiChiTiet = 'Không thể tải chi tiết tuyến.');
    } finally {
      if (mounted) setState(() => _dangTaiChiTiet = false);
    }
  }

  Future<void> _moTaoTuyen() async {
    final tuyenMoi = await showDialog<Tuyen>(
      context: context,
      builder: (context) => TuyenFormDialog(
        danhSachXe: _xe,
        danhSachTaiXe: _taiXe,
        danhSachBaoMau: _baoMau,
        onSubmit: (duLieu) => widget.operationsService.taoTuyen(
          tenTuyen: duLieu.tenTuyen,
          xeId: duLieu.xeId,
          taiXeId: duLieu.taiXeId,
          baoMauId: duLieu.baoMauId,
          danhSachDiemDung: duLieu.danhSachDiemDung,
        ),
      ),
    );
    if (!mounted || tuyenMoi == null) return;
    await _taiTatCa(selectId: tuyenMoi.id);
    if (mounted) _thongBao('Đã thêm tuyến.');
  }

  Future<void> _moSuaTuyen(Tuyen tuyen) async {
    final daSua = await showDialog<Tuyen>(
      context: context,
      builder: (context) => TuyenFormDialog(
        tuyen: tuyen,
        danhSachXe: _xe,
        danhSachTaiXe: _taiXe,
        danhSachBaoMau: _baoMau,
        onSubmit: (duLieu) => widget.operationsService.capNhatTuyen(
          tuyen.id,
          tenTuyen: duLieu.tenTuyen,
          xeId: duLieu.xeId,
          taiXeId: duLieu.taiXeId,
          baoMauId: duLieu.baoMauId,
        ),
      ),
    );
    if (!mounted || daSua == null) return;
    await _taiTatCa(selectId: daSua.id);
    if (mounted) _thongBao('Đã cập nhật tuyến.');
  }

  Future<void> _xoaTuyen(Tuyen tuyen) async {
    final xacNhan = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tuyến'),
        content: Text('Bạn chắc chắn muốn xóa tuyến ${tuyen.tenTuyen}?'),
        actions: [
          TextButton(
            key: const Key('tuyen-delete-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('tuyen-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || xacNhan != true) return;

    try {
      await widget.operationsService.xoaTuyen(tuyen.id);
      if (!mounted) return;
      setState(() {
        _selectedId = null;
        _diemDung = [];
        _dangKy = [];
      });
      await _taiTatCa();
      if (mounted) _thongBao('Đã xóa tuyến.');
    } on QuanLyApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409) {
        await _hienThiKhongTheXoaTuyen(e.message);
      } else {
        _thongBao(e.message, laLoi: true);
      }
    } catch (_) {
      if (mounted) _thongBao('Không thể xóa tuyến.', laLoi: true);
    }
  }

  Future<void> _hienThiKhongTheXoaTuyen(String thongDiep) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Không thể xóa tuyến'),
        content: Text(thongDiep),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  Future<void> _moSuaDiemDung(DiemDung diemDung) async {
    final tuyenId = _selectedId;
    if (tuyenId == null) return;

    final thanhCong = await showDialog<bool>(
      context: context,
      builder: (context) => DiemDungFormDialog(
        diemDung: diemDung,
        onSubmit: (duLieu) => widget.operationsService.capNhatDiemDung(
          tuyenId,
          diemDung.id,
          thuTu: duLieu.thuTu,
          ten: duLieu.ten,
          viDo: duLieu.viDo,
          kinhDo: duLieu.kinhDo,
          gioDuKien: duLieu.gioDuKien,
        ),
      ),
    );
    if (!mounted || thanhCong != true) return;
    await _chonTuyen(tuyenId);
    if (mounted) _thongBao('Đã cập nhật điểm dừng.');
  }

  Future<void> _xoaDiemDung(DiemDung diemDung) async {
    final tuyenId = _selectedId;
    if (tuyenId == null || _dangXuLyDiemDung) return;

    final xacNhan = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa điểm dừng'),
        content: Text('Bạn chắc chắn muốn xóa điểm dừng ${diemDung.ten}?'),
        actions: [
          TextButton(
            key: Key('diem-dung-delete-cancel-${diemDung.id}'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: Key('diem-dung-delete-confirm-${diemDung.id}'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || xacNhan != true) return;

    setState(() => _dangXuLyDiemDung = true);
    try {
      await widget.operationsService.xoaDiemDung(tuyenId, diemDung.id);
      if (!mounted) return;
      await _chonTuyen(tuyenId);
      if (mounted) _thongBao('Đã xóa điểm dừng.');
    } on QuanLyApiException catch (e) {
      if (mounted) _thongBao(e.message, laLoi: true);
    } catch (_) {
      if (mounted) _thongBao('Không thể xóa điểm dừng.', laLoi: true);
    } finally {
      if (mounted) setState(() => _dangXuLyDiemDung = false);
    }
  }

  Future<void> _sapXepDiemDung(int oldIndex, int newIndex) async {
    final tuyenId = _selectedId;
    if (tuyenId == null ||
        _dangXuLyDiemDung ||
        oldIndex == newIndex ||
        oldIndex < 0 ||
        oldIndex >= _diemDung.length) {
      return;
    }

    final danhSachCu = List<DiemDung>.of(_diemDung);
    final danhSachMoi = List<DiemDung>.of(_diemDung);
    final diemDung = danhSachMoi.removeAt(oldIndex);
    danhSachMoi.insert(newIndex, diemDung);
    setState(() {
      _diemDung = danhSachMoi;
      _dangXuLyDiemDung = true;
    });

    try {
      final daSapXep = await widget.operationsService.sapXepDiemDung(
        tuyenId,
        danhSachMoi.map((item) => item.id).toList(),
      );
      if (!mounted) return;
      setState(() => _diemDung = daSapXep);
      _thongBao('Đã cập nhật thứ tự điểm dừng.');
    } on QuanLyApiException catch (e) {
      if (mounted) {
        setState(() => _diemDung = danhSachCu);
        _thongBao(e.message, laLoi: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _diemDung = danhSachCu);
        _thongBao('Không thể đổi thứ tự điểm dừng.', laLoi: true);
      }
    } finally {
      if (mounted) setState(() => _dangXuLyDiemDung = false);
    }
  }

  Future<void> _moThemDiemDung() async {
    final tuyenId = _selectedId;
    if (tuyenId == null) return;

    final thuTuTiepTheo = _diemDung.isEmpty
        ? 1
        : _diemDung.map((diem) => diem.thuTu).reduce((a, b) => a > b ? a : b) +
              1;

    final thanhCong = await showDialog<bool>(
      context: context,
      builder: (context) => DiemDungFormDialog(
        thuTuMacDinh: thuTuTiepTheo,
        onSubmit: (duLieu) => widget.operationsService.themDiemDung(
          tuyenId,
          thuTu: duLieu.thuTu,
          ten: duLieu.ten,
          viDo: duLieu.viDo,
          kinhDo: duLieu.kinhDo,
          gioDuKien: duLieu.gioDuKien,
        ),
      ),
    );
    if (!mounted || thanhCong != true) return;
    await _chonTuyen(tuyenId);
    if (mounted) _thongBao('Đã thêm điểm dừng.');
  }

  Future<void> _ganHocSinh() async {
    final tuyenId = _selectedId;
    final diemDungId = _diemDungChon;
    if (tuyenId == null || _hocSinhChon.isEmpty || diemDungId == null) {
      if (_hocSinhChon.isEmpty && mounted) {
        _thongBao('Chọn ít nhất một học sinh để phân công.', laLoi: true);
      }
      return;
    }

    final hocSinhIds = _hocSinhChon.toList();
    var soLuongThanhCong = 0;
    setState(() => _dangXuLyDangKy = true);
    try {
      for (final hocSinhId in hocSinhIds) {
        try {
          await widget.operationsService.taoDangKyTuyen(
            hocSinhId: hocSinhId,
            tuyenId: tuyenId,
            diemDungId: diemDungId,
            chieu: _chieuChon,
          );
          soLuongThanhCong++;
        } catch (_) {
          // Keep processing the remaining students if one assignment fails.
        }
      }
      if (!mounted) return;
      await _chonTuyen(tuyenId);
      if (mounted) {
        _thongBao(
          'Đã phân công $soLuongThanhCong/${hocSinhIds.length} học sinh.'
          '${soLuongThanhCong < hocSinhIds.length ? ' Một số học sinh chưa được phân công.' : ''}',
          laLoi: soLuongThanhCong < hocSinhIds.length,
        );
      }
    } finally {
      if (mounted) setState(() => _dangXuLyDangKy = false);
    }
  }

  Future<void> _moChonHocSinh() async {
    final ketQua = await showDialog<Set<int>>(
      context: context,
      builder: (context) {
        final chon = Set<int>.of(_hocSinhChon);
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final daChonTatCa =
                _hocSinh.isNotEmpty &&
                _hocSinh.every((hocSinh) => chon.contains(hocSinh.id));
            return AlertDialog(
              title: const Text('Chọn học sinh'),
              content: SizedBox(
                width: 360,
                height: MediaQuery.sizeOf(context).height * 0.55,
                child: ListView(
                  children: [
                    CheckboxListTile(
                      key: const Key('assignment-students-select-all'),
                      tristate: true,
                      value: daChonTatCa
                          ? true
                          : chon.isNotEmpty
                          ? null
                          : false,
                      title: Text('Chọn tất cả (${_hocSinh.length})'),
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (_) {
                        setDialogState(() {
                          if (chon.length == _hocSinh.length) {
                            chon.clear();
                          } else {
                            chon
                              ..clear()
                              ..addAll(_hocSinh.map((hocSinh) => hocSinh.id));
                          }
                        });
                      },
                    ),
                    const Divider(),
                    ..._hocSinh.map(
                      (hocSinh) => CheckboxListTile(
                        key: Key('assignment-student-${hocSinh.id}'),
                        value: chon.contains(hocSinh.id),
                        title: Text(hocSinh.hoTen),
                        subtitle: Text(
                          '${hocSinh.tenLop} · ${hocSinh.tenTruong}',
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (value) {
                          setDialogState(() {
                            if (value == true) {
                              chon.add(hocSinh.id);
                            } else {
                              chon.remove(hocSinh.id);
                            }
                          });
                        },
                      ),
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
                  key: const Key('assignment-students-confirm'),
                  onPressed: () => Navigator.pop(context, chon),
                  child: Text('Áp dụng (${chon.length})'),
                ),
              ],
            );
          },
        );
      },
    );
    if (!mounted || ketQua == null) return;
    setState(() {
      _hocSinhChon
        ..clear()
        ..addAll(ketQua);
    });
  }

  String _khoaDangKy(DangKyTuyen dangKy) =>
      '${dangKy.hocSinhId}-${dangKy.chieu}';

  Future<bool> _xacNhanXoaDangKy(int soLuong) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(
              soLuong == 1 ? 'Xóa phân công?' : 'Xóa $soLuong phân công?',
            ),
            content: Text(
              soLuong == 1
                  ? 'Phân công học sinh này sẽ bị xóa khỏi tuyến.'
                  : 'Các phân công đã chọn sẽ bị xóa khỏi tuyến.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                key: const Key('assignment-delete-confirm'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Xóa'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _xoaDangKy(DangKyTuyen dangKy) async {
    if (!await _xacNhanXoaDangKy(1) || !mounted) return;
    await _xoaNhieuDangKy([dangKy]);
  }

  Future<void> _xoaDangKyDaChon() async {
    final danhSach = _dangKy
        .where((dangKy) => _dangKyChon.contains(_khoaDangKy(dangKy)))
        .toList();
    if (danhSach.isEmpty ||
        !await _xacNhanXoaDangKy(danhSach.length) ||
        !mounted) {
      return;
    }
    await _xoaNhieuDangKy(danhSach);
  }

  Future<void> _xoaNhieuDangKy(List<DangKyTuyen> danhSach) async {
    final tuyenId = _selectedId;
    if (tuyenId == null) return;

    var soLuongThanhCong = 0;
    setState(() => _dangXuLyDangKy = true);
    try {
      for (final dangKy in danhSach) {
        try {
          await widget.operationsService.xoaDangKyTuyen(
            hocSinhId: dangKy.hocSinhId,
            tuyenId: dangKy.tuyenId,
            chieu: dangKy.chieu,
          );
          soLuongThanhCong++;
        } catch (_) {
          // Keep processing the remaining deletions if one fails.
        }
      }
      if (!mounted) return;
      await _chonTuyen(tuyenId);
      if (mounted) {
        _thongBao(
          'Đã xóa $soLuongThanhCong/${danhSach.length} phân công.'
          '${soLuongThanhCong < danhSach.length ? ' Một số phân công chưa được xóa.' : ''}',
          laLoi: soLuongThanhCong < danhSach.length,
        );
      }
    } finally {
      if (mounted) setState(() => _dangXuLyDangKy = false);
    }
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

  Tuyen? _tuyenDangChon() {
    for (final tuyen in _tuyen) {
      if (tuyen.id == _selectedId) return tuyen;
    }
    return null;
  }

  String _nhanChieu(String chieu) {
    return chieu == 'TRA_CHIEU'
        ? 'Trả chiều (TRA_CHIEU)'
        : 'Đón sáng (DON_SANG)';
  }

  Widget _noiDung(BuildContext context) {
    if (_dangTai && _tuyen.isEmpty) {
      return const TrangThaiDangTai(thongDiep: 'Đang tải danh sách tuyến...');
    }

    if (_loi != null && _tuyen.isEmpty) {
      return TrangThaiLoi(
        thongDiep: _loi!,
        onThuLai: _taiTatCa,
        retryKey: const Key('tuyen-retry'),
      );
    }

    if (_tuyen.isEmpty) {
      return TrangThaiRong(
        icon: Icons.route_outlined,
        thongDiep: 'Chưa có tuyến nào trong hệ thống.',
        onLamMoi: _taiTatCa,
        refreshKey: const Key('tuyen-refresh'),
      );
    }

    final tuyen = _tuyenDangChon();
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () => _taiTatCa(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Text('Danh sách tuyến', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_dangTai) const LinearProgressIndicator(),
          if (_loi != null) _BangLoi(thongDiep: _loi!, onThuLai: _taiTatCa),
          const SizedBox(height: 8),
          ..._tuyen.map(
            (tuyen) => _TheTuyen(
              tuyen: tuyen,
              dangChon: tuyen.id == _selectedId,
              onChon: () => _chonTuyen(tuyen.id),
              onSua: () => _moSuaTuyen(tuyen),
              onXoa: () => _xoaTuyen(tuyen),
            ),
          ),
          if (tuyen != null) ...[
            const SizedBox(height: 24),
            _chiTietTuyen(context, tuyen),
          ],
        ],
      ),
    );
  }

  Widget _chiTietTuyen(BuildContext context, Tuyen tuyen) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Chi tiết tuyến: ${tuyen.tenTuyen}',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            Text('Xe: ${tuyen.bienSo ?? tuyen.xeId}'),
            Text('Tài xế: ${tuyen.tenTaiXe ?? tuyen.taiXeId}'),
            Text('Bảo mẫu: ${tuyen.tenBaoMau ?? 'Chưa phân công'}'),
          ],
        ),
        const SizedBox(height: 16),
        if (_dangTaiChiTiet) const LinearProgressIndicator(),
        if (_loiChiTiet != null)
          _BangLoi(
            thongDiep: _loiChiTiet!,
            onThuLai: () => _chonTuyen(tuyen.id),
          ),
        _tieuDeDiemDung(
          context: context,
          headerKey: const Key('diem-dung-section-header'),
          actionKey: const Key('diem-dung-add'),
          onThem: _moThemDiemDung,
        ),
        const SizedBox(height: 8),
        if (_diemDung.isEmpty)
          const Text('Chưa có điểm dừng.')
        else
          ReorderableListView.builder(
            key: Key('diem-dung-reorder-list-${tuyen.id}'),
            itemCount: _diemDung.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: _dangXuLyDiemDung ? (_, _) {} : _sapXepDiemDung,
            itemBuilder: (context, index) {
              final diem = _diemDung[index];
              return Card(
                key: Key('diem-dung-card-${diem.id}'),
                child: ListTile(
                  key: Key('diem-dung-row-${diem.id}'),
                  leading: Tooltip(
                    message: 'Kéo để đổi thứ tự',
                    child: ReorderableDragStartListener(
                      key: Key('diem-dung-drag-${diem.id}'),
                      index: index,
                      child: const Icon(Icons.drag_indicator),
                    ),
                  ),
                  title: Text(diem.ten),
                  subtitle: Text(
                    'Thứ tự ${diem.thuTu} • '
                    '${diem.viDo}, ${diem.kinhDo} • '
                    '${diem.gioDuKien ?? 'Chưa có giờ'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('diem-dung-edit-${diem.id}'),
                        tooltip: 'Sửa điểm dừng',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _dangXuLyDiemDung
                            ? null
                            : () => _moSuaDiemDung(diem),
                      ),
                      IconButton(
                        key: Key('diem-dung-delete-${diem.id}'),
                        tooltip: 'Xóa điểm dừng',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _dangXuLyDiemDung
                            ? null
                            : () => _xoaDiemDung(diem),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 24),
        Text(
          'Đăng ký hiện tại (${_dangKy.length})',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_dangKy.isEmpty)
          const Text('Chưa có đăng ký.')
        else ...[
          Row(
            children: [
              Checkbox(
                key: const Key('assignment-select-all'),
                value:
                    _dangKy.isNotEmpty &&
                    _dangKy.every(
                      (dangKy) => _dangKyChon.contains(_khoaDangKy(dangKy)),
                    ),
                onChanged: _dangXuLyDangKy
                    ? null
                    : (chonTatCa) {
                        setState(() {
                          if (chonTatCa == true) {
                            _dangKyChon
                              ..clear()
                              ..addAll(_dangKy.map(_khoaDangKy));
                          } else {
                            _dangKyChon.clear();
                          }
                        });
                      },
              ),
              const Expanded(child: Text('Chọn tất cả')),
              if (_dangKyChon.isNotEmpty)
                FilledButton.tonalIcon(
                  key: const Key('assignment-delete-selected'),
                  onPressed: _dangXuLyDangKy ? null : _xoaDangKyDaChon,
                  icon: const Icon(Icons.delete_outline),
                  label: Text('Xóa đã chọn (${_dangKyChon.length})'),
                ),
            ],
          ),
          ..._dangKy.map(
            (dangKy) => Card(
              child: ListTile(
                key: Key('assignment-row-${dangKy.hocSinhId}-${dangKy.chieu}'),
                leading: Checkbox(
                  key: Key(
                    'assignment-select-${dangKy.hocSinhId}-${dangKy.chieu}',
                  ),
                  value: _dangKyChon.contains(_khoaDangKy(dangKy)),
                  onChanged: _dangXuLyDangKy
                      ? null
                      : (chon) {
                          setState(() {
                            final khoa = _khoaDangKy(dangKy);
                            if (chon == true) {
                              _dangKyChon.add(khoa);
                            } else {
                              _dangKyChon.remove(khoa);
                            }
                          });
                        },
                ),
                title: Text(
                  '${dangKy.hoTen ?? 'Học sinh ${dangKy.hocSinhId}'} • '
                  '${_nhanChieu(dangKy.chieu)}',
                ),
                subtitle: Text(
                  'Điểm dừng: ${dangKy.tenDiemDung ?? dangKy.diemDungId}',
                ),
                trailing: IconButton(
                  key: Key(
                    'assignment-delete-${dangKy.hocSinhId}-${dangKy.chieu}',
                  ),
                  tooltip: 'Xóa phân công',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _dangXuLyDangKy ? null : () => _xoaDangKy(dangKy),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text('Phân công học sinh', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Nếu học sinh đã có đăng ký cùng chiều, đăng ký mới sẽ thay thế '
          'đăng ký cũ.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (_hocSinh.isEmpty || _diemDung.isEmpty)
          const Text('Chưa có học sinh hoặc điểm dừng để phân công.')
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: OutlinedButton.icon(
                  key: const Key('assignment-students'),
                  onPressed: _dangXuLyDangKy ? null : _moChonHocSinh,
                  icon: const Icon(Icons.people_alt_outlined),
                  label: Text('Học sinh (${_hocSinhChon.length})'),
                ),
              ),
              SizedBox(
                width: 240,
                child: _DropdownChon<int>(
                  key: const Key('assignment-stop'),
                  nhan: 'Điểm dừng',
                  giaTri: _diemDungChon,
                  items: _diemDung
                      .map(
                        (diem) => DropdownMenuItem<int>(
                          value: diem.id,
                          child: Text(diem.ten),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _diemDungChon = value),
                ),
              ),
              SizedBox(
                width: 220,
                child: _DropdownChon<String>(
                  key: const Key('assignment-chieu'),
                  nhan: 'Chiều',
                  giaTri: _chieuChon,
                  items: const [
                    DropdownMenuItem<String>(
                      value: 'DON_SANG',
                      child: Text('Đón sáng (DON_SANG)'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'TRA_CHIEU',
                      child: Text('Trả chiều (TRA_CHIEU)'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _chieuChon = value);
                  },
                ),
              ),
              FilledButton.icon(
                key: const Key('assignment-submit'),
                onPressed: _dangXuLyDangKy ? null : _ganHocSinh,
                icon: _dangXuLyDangKy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.person_add_alt_1_outlined),
                label: Text(
                  _hocSinhChon.length > 1
                      ? 'Phân công ${_hocSinhChon.length}'
                      : 'Phân công',
                ),
              ),
            ],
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
        key: const Key('tuyen-add'),
        onPressed: _moTaoTuyen,
        icon: const Icon(Icons.add),
        label: const Text('Thêm tuyến'),
      ),
    );
  }
}

class _TheTuyen extends StatelessWidget {
  const _TheTuyen({
    required this.tuyen,
    required this.dangChon,
    required this.onChon,
    required this.onSua,
    required this.onXoa,
  });

  final Tuyen tuyen;
  final bool dangChon;
  final VoidCallback onChon;
  final VoidCallback onSua;
  final VoidCallback onXoa;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        key: Key('tuyen-row-${tuyen.id}'),
        selected: dangChon,
        onTap: onChon,
        leading: const CircleAvatar(child: Icon(Icons.route_outlined)),
        title: Text(tuyen.tenTuyen),
        subtitle: Text(
          'Xe: ${tuyen.bienSo ?? tuyen.xeId} • '
          'Tài xế: ${tuyen.tenTaiXe ?? tuyen.taiXeId} • '
          'Bảo mẫu: ${tuyen.tenBaoMau ?? 'Chưa phân công'}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: Key('tuyen-edit-${tuyen.id}'),
              tooltip: 'Sửa tuyến',
              icon: const Icon(Icons.edit_outlined),
              onPressed: onSua,
            ),
            IconButton(
              key: Key('tuyen-delete-${tuyen.id}'),
              tooltip: 'Xóa tuyến',
              icon: const Icon(Icons.delete_outline),
              onPressed: onXoa,
            ),
          ],
        ),
      ),
    );
  }
}

Widget _tieuDeDiemDung({
  required BuildContext context,
  required Key headerKey,
  required Key actionKey,
  required VoidCallback? onThem,
}) {
  final theme = Theme.of(context);
  return LayoutBuilder(
    key: headerKey,
    builder: (context, constraints) {
      final nutThem = TextButton.icon(
        key: actionKey,
        onPressed: onThem,
        icon: const Icon(Icons.add),
        label: const Text('Thêm điểm dừng'),
      );
      final tieuDe = Text('Điểm dừng', style: theme.textTheme.titleMedium);

      if (constraints.maxWidth < 420) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tieuDe,
            Align(alignment: Alignment.centerRight, child: nutThem),
          ],
        );
      }
      return Row(children: [tieuDe, const Spacer(), nutThem]);
    },
  );
}

class _BangLoi extends StatelessWidget {
  const _BangLoi({required this.thongDiep, required this.onThuLai});

  final String thongDiep;
  final VoidCallback onThuLai;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              thongDiep,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
          TextButton(onPressed: onThuLai, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}

class _DropdownChon<T> extends StatelessWidget {
  const _DropdownChon({
    super.key,
    required this.nhan,
    required this.giaTri,
    required this.items,
    required this.onChanged,
  });

  final String nhan;
  final T? giaTri;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: nhan,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: giaTri,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class TuyenFormData {
  const TuyenFormData({
    required this.tenTuyen,
    required this.xeId,
    required this.taiXeId,
    this.baoMauId,
    this.danhSachDiemDung = const [],
  });

  final String tenTuyen;
  final int xeId;
  final int taiXeId;
  final int? baoMauId;
  final List<DiemDungMoi> danhSachDiemDung;
}

class TuyenFormDialog extends StatefulWidget {
  const TuyenFormDialog({
    super.key,
    this.tuyen,
    required this.danhSachXe,
    required this.danhSachTaiXe,
    required this.danhSachBaoMau,
    required this.onSubmit,
  });

  final Tuyen? tuyen;
  final List<Xe> danhSachXe;
  final List<TaiXe> danhSachTaiXe;
  final List<BaoMau> danhSachBaoMau;
  final Future<Tuyen> Function(TuyenFormData duLieu) onSubmit;

  @override
  State<TuyenFormDialog> createState() => _TuyenFormDialogState();
}

class _TuyenFormDialogState extends State<TuyenFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tenController;
  final List<_DongDiemDung> _dsDiemDung = [];
  int? _xeId;
  int? _taiXeId;
  int? _baoMauId;
  bool _dangLuu = false;
  String? _loi;

  bool get _laSua => widget.tuyen != null;

  @override
  void initState() {
    super.initState();
    _tenController = TextEditingController(text: widget.tuyen?.tenTuyen ?? '');
    _xeId =
        widget.tuyen?.xeId ??
        (widget.danhSachXe.isNotEmpty ? widget.danhSachXe.first.id : null);
    final taiXeHoatDong = widget.danhSachTaiXe.where(
      (taiXe) => taiXe.dangHoatDong,
    );
    _taiXeId =
        widget.tuyen?.taiXeId ??
        (taiXeHoatDong.isNotEmpty ? taiXeHoatDong.first.id : null);
    _baoMauId = widget.tuyen?.baoMauId;
    if (!_laSua) _dsDiemDung.add(_DongDiemDung());
  }

  @override
  void dispose() {
    _tenController.dispose();
    for (final dong in _dsDiemDung) {
      dong.dispose();
    }
    super.dispose();
  }

  void _themDiemDung() {
    setState(() {
      _dsDiemDung.add(_DongDiemDung());
    });
  }

  void _xoaDiemDung(int index) {
    if (_dsDiemDung.length <= 1) return;
    setState(() {
      _dsDiemDung.removeAt(index).dispose();
    });
  }

  Future<void> _chonViTriDiemDung(int index, _DongDiemDung dong) async {
    final viTri = await MapPickerScreen.mo(context, initial: dong.viTri);
    if (!mounted || viTri == null) return;
    setState(() => dong.viTri = viTri);
  }

  Future<void> _luu() async {
    if (_dangLuu) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_xeId == null || _taiXeId == null) {
      setState(() => _loi = 'Vui lòng chọn xe và tài xế.');
      return;
    }

    final danhSachDiemDung = <DiemDungMoi>[];
    if (!_laSua) {
      for (final entry in _dsDiemDung.asMap().entries) {
        final thuTu = entry.key + 1;
        final dong = entry.value;
        if (dong.viTri == null) {
          setState(() => _loi = 'Vui lòng chọn vị trí cho tất cả điểm dừng.');
          return;
        }
        danhSachDiemDung.add(
          DiemDungMoi(
            thuTu: thuTu,
            ten: dong.ten.text.trim(),
            viDo: dong.viTri!.latitude,
            kinhDo: dong.viTri!.longitude,
            gioDuKien: dong.gio.text.trim().isEmpty
                ? null
                : dong.gio.text.trim(),
          ),
        );
      }
    }

    setState(() {
      _dangLuu = true;
      _loi = null;
    });

    try {
      final tuyen = await widget.onSubmit(
        TuyenFormData(
          tenTuyen: _tenController.text.trim(),
          xeId: _xeId!,
          taiXeId: _taiXeId!,
          baoMauId: _baoMauId,
          danhSachDiemDung: danhSachDiemDung,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(tuyen);
    } on QuanLyApiException catch (e) {
      if (mounted) setState(() => _loi = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _loi = 'Không thể lưu tuyến. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _dangLuu = false);
    }
  }

  Widget _dongDiemDung(int index, _DongDiemDung dong) {
    return Card(
      key: Key('tuyen-form-stop-$index-card'),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final manHinhHep = constraints.maxWidth < 420;
            final nutChonViTri = OutlinedButton.icon(
              key: Key('tuyen-form-stop-$index-chon-vi-tri'),
              onPressed: _dangLuu
                  ? null
                  : () => _chonViTriDiemDung(index, dong),
              icon: const Icon(Icons.map_outlined),
              label: Text(
                dong.viTri == null
                    ? 'Chọn vị trí trên bản đồ'
                    : 'Đổi vị trí trên bản đồ',
              ),
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
              ),
            );
            final truongGio = SizedBox(
              width: manHinhHep ? null : 176,
              child: _TruongChonGio(
                buttonKey: Key('tuyen-form-stop-$index-gio'),
                clearKey: Key('tuyen-form-stop-$index-gio-clear'),
                giaTri: _rutGonGio(dong.gio.text),
                onChanged: (value) => setState(() => dong.gio.text = value),
                enabled: !_dangLuu,
              ),
            );
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Điểm dừng ${index + 1}',
                        key: Key('tuyen-form-stop-$index-header'),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      key: Key('tuyen-form-remove-stop-$index'),
                      tooltip: 'Xóa điểm dừng',
                      onPressed: _dangLuu || _dsDiemDung.length <= 1
                          ? null
                          : () => _xoaDiemDung(index),
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
                TextFormField(
                  key: Key('tuyen-form-stop-$index-ten'),
                  controller: dong.ten,
                  enabled: !_dangLuu,
                  decoration: const InputDecoration(
                    labelText: 'Tên điểm dừng *',
                  ),
                  validator: (value) {
                    if ((value?.trim() ?? '').isEmpty) {
                      return 'Vui lòng nhập tên điểm dừng';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                if (manHinhHep) ...[
                  SizedBox(width: double.infinity, child: nutChonViTri),
                  const SizedBox(height: 8),
                  truongGio,
                ] else
                  Row(
                    children: [
                      Expanded(child: nutChonViTri),
                      const SizedBox(width: 8),
                      truongGio,
                    ],
                  ),
                if (dong.viTri != null) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Tọa độ: ${dong.viTri!.latitude.toStringAsFixed(6)}, '
                      '${dong.viTri!.longitude.toStringAsFixed(6)}',
                      key: Key('tuyen-form-stop-$index-toa-do'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baoMauHopLe =
        widget.danhSachBaoMau.any((baoMau) => baoMau.id == _baoMauId)
        ? _baoMauId
        : null;
    final kichThuocManHinh = MediaQuery.sizeOf(context);
    final chieuCaoNoiDung = math.max(
      0.0,
      math.min(
        560.0,
        kichThuocManHinh.height - MediaQuery.viewInsetsOf(context).bottom - 200,
      ),
    );

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      title: Text(_laSua ? 'Sửa tuyến' : 'Thêm tuyến'),
      content: SizedBox(
        width: math.min(680.0, kichThuocManHinh.width - 80),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: chieuCaoNoiDung),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('tuyen-form-ten'),
                    controller: _tenController,
                    enabled: !_dangLuu,
                    decoration: const InputDecoration(labelText: 'Tên tuyến *'),
                    validator: (value) {
                      if ((value?.trim() ?? '').isEmpty) {
                        return 'Vui lòng nhập tên tuyến';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DropdownChon<int>(
                          key: const Key('tuyen-form-xe'),
                          nhan: 'Xe *',
                          giaTri: _xeId,
                          items: widget.danhSachXe
                              .map(
                                (xe) => DropdownMenuItem<int>(
                                  value: xe.id,
                                  child: Text(xe.bienSo),
                                ),
                              )
                              .toList(),
                          onChanged: _dangLuu
                              ? (_) {}
                              : (value) => setState(() => _xeId = value),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DropdownChon<int>(
                          key: const Key('tuyen-form-tai-xe'),
                          nhan: 'Tài xế *',
                          giaTri: _taiXeId,
                          items: widget.danhSachTaiXe
                              .where(
                                (taiXe) =>
                                    taiXe.dangHoatDong ||
                                    taiXe.id == widget.tuyen?.taiXeId,
                              )
                              .map(
                                (taiXe) => DropdownMenuItem<int>(
                                  value: taiXe.id,
                                  child: Text(
                                    taiXe.dangHoatDong
                                        ? taiXe.hoTen
                                        : '${taiXe.hoTen} (ngừng hoạt động)',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _dangLuu
                              ? (_) {}
                              : (value) => setState(() => _taiXeId = value),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _DropdownChon<int?>(
                    key: const Key('tuyen-form-bao-mau'),
                    nhan: 'Bảo mẫu',
                    giaTri: baoMauHopLe,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Không phân công'),
                      ),
                      ...widget.danhSachBaoMau.map(
                        (baoMau) => DropdownMenuItem<int?>(
                          value: baoMau.id,
                          child: Text(baoMau.hoTen),
                        ),
                      ),
                    ],
                    onChanged: _dangLuu
                        ? (_) {}
                        : (value) => setState(() => _baoMauId = value),
                  ),
                  if (!_laSua) ...[
                    const SizedBox(height: 20),
                    _tieuDeDiemDung(
                      context: context,
                      headerKey: const Key('tuyen-form-stop-header'),
                      actionKey: const Key('tuyen-form-add-stop'),
                      onThem: _dangLuu ? null : _themDiemDung,
                    ),
                    ..._dsDiemDung.asMap().entries.map(
                      (entry) => _dongDiemDung(entry.key, entry.value),
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    Text(
                      'Sửa điểm dừng ở phần chi tiết tuyến sau khi lưu.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (_loi != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _loi!,
                      key: const Key('tuyen-form-error'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('tuyen-form-cancel'),
          onPressed: _dangLuu ? null : () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('tuyen-form-save'),
          onPressed: _dangLuu ? null : _luu,
          child: _dangLuu
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Lưu'),
        ),
      ],
    );
  }
}

class _DongDiemDung {
  _DongDiemDung({String? ten, String? gio})
    : ten = TextEditingController(text: ten ?? ''),
      gio = TextEditingController(text: gio ?? '');

  final TextEditingController ten;
  LatLng? viTri;
  final TextEditingController gio;

  void dispose() {
    ten.dispose();
    gio.dispose();
  }
}

class DiemDungFormData {
  const DiemDungFormData({
    required this.thuTu,
    required this.ten,
    required this.viDo,
    required this.kinhDo,
    this.gioDuKien,
  });

  final int thuTu;
  final String ten;
  final double viDo;
  final double kinhDo;
  final String? gioDuKien;
}

class DiemDungFormDialog extends StatefulWidget {
  const DiemDungFormDialog({
    super.key,
    this.diemDung,
    this.thuTuMacDinh,
    required this.onSubmit,
  });

  final DiemDung? diemDung;
  final int? thuTuMacDinh;
  final Future<DiemDung> Function(DiemDungFormData duLieu) onSubmit;

  @override
  State<DiemDungFormDialog> createState() => _DiemDungFormDialogState();
}

class _DiemDungFormDialogState extends State<DiemDungFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tenController;
  late final TextEditingController _gioController;
  LatLng? _viTri;
  bool _dangLuu = false;
  String? _loi;

  bool get _laThem => widget.diemDung == null;

  @override
  void initState() {
    super.initState();
    _tenController = TextEditingController(text: widget.diemDung?.ten ?? '');
    _gioController = TextEditingController(
      text: _rutGonGio(widget.diemDung?.gioDuKien),
    );
    final diemDung = widget.diemDung;
    _viTri = diemDung == null ? null : LatLng(diemDung.viDo, diemDung.kinhDo);
  }

  @override
  void dispose() {
    _tenController.dispose();
    _gioController.dispose();
    super.dispose();
  }

  Future<void> _chonViTri() async {
    final viTri = await MapPickerScreen.mo(context, initial: _viTri);
    if (!mounted || viTri == null) return;
    setState(() => _viTri = viTri);
  }

  Future<void> _luu() async {
    if (_dangLuu) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final viTri = _viTri;
    if (viTri == null) {
      setState(() => _loi = 'Vui lòng chọn vị trí trên bản đồ.');
      return;
    }

    setState(() {
      _dangLuu = true;
      _loi = null;
    });

    try {
      await widget.onSubmit(
        DiemDungFormData(
          thuTu: widget.diemDung?.thuTu ?? widget.thuTuMacDinh ?? 1,
          ten: _tenController.text.trim(),
          viDo: viTri.latitude,
          kinhDo: viTri.longitude,
          gioDuKien: _gioController.text.trim().isEmpty
              ? null
              : _gioController.text.trim(),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on QuanLyApiException catch (e) {
      if (mounted) setState(() => _loi = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _loi = 'Không thể lưu điểm dừng. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _dangLuu = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kichThuocManHinh = MediaQuery.sizeOf(context);
    final chieuCaoNoiDung = math.max(
      0.0,
      math.min(
        480.0,
        kichThuocManHinh.height - MediaQuery.viewInsetsOf(context).bottom - 180,
      ),
    );
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      title: Text(_laThem ? 'Thêm điểm dừng' : 'Sửa điểm dừng'),
      content: SizedBox(
        width: math.min(420.0, kichThuocManHinh.width - 80),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: chieuCaoNoiDung),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('diem-dung-form-ten'),
                    controller: _tenController,
                    enabled: !_dangLuu,
                    decoration: const InputDecoration(labelText: 'Tên điểm *'),
                    validator: (value) {
                      if ((value?.trim() ?? '').isEmpty) {
                        return 'Vui lòng nhập tên điểm dừng';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('diem-dung-form-chon-vi-tri'),
                    onPressed: _dangLuu ? null : _chonViTri,
                    icon: const Icon(Icons.map_outlined),
                    label: Text(
                      _viTri == null
                          ? 'Chọn vị trí trên bản đồ'
                          : 'Đổi vị trí trên bản đồ',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _viTri == null
                        ? 'Chưa chọn vị trí'
                        : 'Tọa độ: ${_viTri!.latitude.toStringAsFixed(6)}, '
                              '${_viTri!.longitude.toStringAsFixed(6)}',
                    key: const Key('diem-dung-form-toa-do'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tọa độ chỉ hiển thị vị trí bạn đã chọn.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _TruongChonGio(
                    buttonKey: const Key('diem-dung-form-gio'),
                    clearKey: const Key('diem-dung-form-gio-clear'),
                    giaTri: _gioController.text,
                    onChanged: (value) =>
                        setState(() => _gioController.text = value),
                    enabled: !_dangLuu,
                  ),
                  if (_loi != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _loi!,
                      key: const Key('diem-dung-form-error'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('diem-dung-form-cancel'),
          onPressed: _dangLuu ? null : () => Navigator.of(context).pop(false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('diem-dung-form-save'),
          onPressed: _dangLuu ? null : _luu,
          child: _dangLuu
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Lưu'),
        ),
      ],
    );
  }
}
