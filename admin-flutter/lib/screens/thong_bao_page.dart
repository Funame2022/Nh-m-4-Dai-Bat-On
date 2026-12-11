import 'dart:async';

import 'package:flutter/material.dart';

import '../models/nguoi_dung.dart';
import '../operations/thong_bao_service.dart';

typedef MoMucTieuThongBao = Future<void> Function(ThongBao thongBao);

class ThongBaoPage extends StatefulWidget {
  const ThongBaoPage({
    super.key,
    required this.service,
    required this.nguoiDung,
    this.onOpenTarget,
    this.onUnreadChanged,
    this.onSessionExpired,
  });

  final ThongBaoService service;
  final NguoiDung nguoiDung;
  final MoMucTieuThongBao? onOpenTarget;
  final ValueChanged<int>? onUnreadChanged;
  final Future<void> Function()? onSessionExpired;

  @override
  State<ThongBaoPage> createState() => _ThongBaoPageState();
}

class _ThongBaoPageState extends State<ThongBaoPage> {
  static const _nhanLoai = <String, String>{
    'TRIP_STARTED': 'Chuyến xe bắt đầu',
    'TRIP_COMPLETED': 'Chuyến xe kết thúc',
    'STUDENT_BOARDED': 'Điểm danh học sinh',
    'STUDENT_DROPPED_OFF': 'Điểm danh học sinh',
    'ATTENDANCE_RECORDED': 'Điểm danh',
    'ROUTE_ASSIGNED': 'Phân công tuyến',
    'TRIP_ALERT': 'Cảnh báo vận hành',
    'PROFILE_EXPIRING': 'Hồ sơ nhân sự',
  };

  List<ThongBao> _notifications = [];
  int _unreadCount = 0;
  bool _dangTai = true;
  bool _dangDanhDauTatCa = false;
  String? _loi;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _tai();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _tai(imSilent: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _tai({bool imSilent = false}) async {
    if (!imSilent && mounted) {
      setState(() {
        _dangTai = true;
        _loi = null;
      });
      widget.onUnreadChanged?.call(_unreadCount);
    }
    try {
      final hopThu = await widget.service.layHopThu();
      if (!mounted) return;
      setState(() {
        _notifications = hopThu.notifications;
        _unreadCount = hopThu.unreadCount;
        _dangTai = false;
        _loi = null;
      });
    } on ThongBaoApiException catch (error) {
      if (error.statusCode == 401) {
        await widget.onSessionExpired?.call();
        return;
      }
      if (!mounted) return;
      setState(() {
        _dangTai = false;
        _loi = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _dangTai = false;
        _loi = 'Không thể tải hộp thư. Kiểm tra kết nối rồi thử lại.';
      });
    }
  }

  Future<void> _doc(ThongBao thongBao) async {
    if (thongBao.daDoc) return;
    try {
      await widget.service.danhDauDaDoc(thongBao.id);
      if (!mounted) return;
      setState(() {
        _notifications = _notifications
            .map(
              (item) => item.id == thongBao.id
                  ? ThongBao(
                      id: item.id,
                      loai: item.loai,
                      loaiDoiTuong: item.loaiDoiTuong,
                      doiTuongId: item.doiTuongId,
                      mucDo: item.mucDo,
                      tieuDe: item.tieuDe,
                      noiDung: item.noiDung,
                      taoLuc: item.taoLuc,
                      daDocLuc: DateTime.now(),
                    )
                  : item,
            )
            .toList(growable: false);
        _unreadCount = (_unreadCount - 1).clamp(0, 1 << 31);
      });
      widget.onUnreadChanged?.call(_unreadCount);
    } on ThongBaoApiException catch (error) {
      if (error.statusCode == 401) await widget.onSessionExpired?.call();
      if (mounted) _hienSnack(error.message, laLoi: true);
    } catch (_) {
      if (mounted) {
        _hienSnack('Không thể cập nhật trạng thái đã đọc.', laLoi: true);
      }
    }
  }

  Future<void> _docTatCa() async {
    if (_dangDanhDauTatCa || _unreadCount == 0) return;
    setState(() => _dangDanhDauTatCa = true);
    try {
      await widget.service.danhDauTatCaDaDoc();
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _notifications = _notifications
            .map(
              (item) => item.daDoc
                  ? item
                  : ThongBao(
                      id: item.id,
                      loai: item.loai,
                      loaiDoiTuong: item.loaiDoiTuong,
                      doiTuongId: item.doiTuongId,
                      mucDo: item.mucDo,
                      tieuDe: item.tieuDe,
                      noiDung: item.noiDung,
                      taoLuc: item.taoLuc,
                      daDocLuc: now,
                    ),
            )
            .toList(growable: false);
        _unreadCount = 0;
        _dangDanhDauTatCa = false;
      });
      widget.onUnreadChanged?.call(0);
    } on ThongBaoApiException catch (error) {
      if (error.statusCode == 401) await widget.onSessionExpired?.call();
      if (mounted) {
        setState(() => _dangDanhDauTatCa = false);
        _hienSnack(error.message, laLoi: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _dangDanhDauTatCa = false);
      _hienSnack('Không thể đánh dấu thông báo.', laLoi: true);
    }
  }

  Future<void> _mo(ThongBao thongBao) async {
    await _doc(thongBao);
    if (!mounted) return;
    if (widget.onOpenTarget != null) {
      Navigator.of(context).pop();
      await widget.onOpenTarget!(thongBao);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(thongBao.tieuDe),
        content: Text(thongBao.noiDung),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  Future<void> _moCaiDat() async {
    Map<String, bool> preferences;
    try {
      preferences = await widget.service.layCaiDat();
    } on ThongBaoApiException catch (error) {
      if (error.statusCode == 401) await widget.onSessionExpired?.call();
      if (mounted) _hienSnack(error.message, laLoi: true);
      return;
    } catch (_) {
      if (mounted) _hienSnack('Không thể tải cài đặt thông báo.', laLoi: true);
      return;
    }
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CaiDatThongBaoSheet(
        service: widget.service,
        preferences: preferences,
      ),
    );
    if (saved == true && mounted) {
      _hienSnack('Đã lưu cài đặt gửi thông báo đẩy.');
    }
  }

  void _hienSnack(String message, {bool laLoi = false}) {
    final colors = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: laLoi ? colors.error : null,
        ),
      );
  }

  IconData _bieuTuong(ThongBao item) => switch (item.loai) {
    'TRIP_STARTED' => Icons.play_circle_outline_rounded,
    'TRIP_COMPLETED' => Icons.check_circle_outline_rounded,
    'STUDENT_BOARDED' ||
    'STUDENT_DROPPED_OFF' ||
    'ATTENDANCE_RECORDED' => Icons.fact_check_outlined,
    'ROUTE_ASSIGNED' => Icons.route_outlined,
    'PROFILE_EXPIRING' => Icons.badge_outlined,
    _ => Icons.warning_amber_rounded,
  };

  String _thoiGian(DateTime? value) {
    if (value == null) return '';
    final local = value.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    if (day == today) return 'Hôm nay, $hh:$mm';
    return '$hh:$mm · ${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          if (_unreadCount > 0)
            TextButton(
              key: const Key('notifications-mark-all'),
              onPressed: _dangDanhDauTatCa ? null : _docTatCa,
              child: _dangDanhDauTatCa
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Đọc tất cả'),
            ),
          IconButton(
            key: const Key('notifications-settings'),
            tooltip: 'Cài đặt gửi thông báo',
            onPressed: _moCaiDat,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: _dangTai && _notifications.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _loi != null && _notifications.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 44,
                      color: colors.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(_loi!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _tai, child: const Text('Thử lại')),
                  ],
                ),
              ),
            )
          : _notifications.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 56,
                      color: colors.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Hộp thư đang yên tĩnh',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Các cập nhật dành cho ${widget.nguoiDung.tenVaiTro.toLowerCase()} sẽ xuất hiện tại đây.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _tai,
              child: ListView.builder(
                key: const Key('notifications-list'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: _notifications.length,
                itemBuilder: (context, index) {
                  final item = _notifications[index];
                  final iconColor = item.mucDo == 'KHAN'
                      ? colors.error
                      : colors.primary;
                  return Card(
                    key: Key('notification-${item.id}'),
                    margin: const EdgeInsets.only(bottom: 10),
                    color: item.daDoc
                        ? colors.surfaceContainerLow
                        : colors.primaryContainer.withValues(alpha: 0.38),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: iconColor.withValues(alpha: 0.12),
                        foregroundColor: iconColor,
                        child: Icon(_bieuTuong(item)),
                      ),
                      title: Text(
                        item.tieuDe,
                        style: TextStyle(
                          fontWeight: item.daDoc
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(item.noiDung),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                _nhanLoai[item.loai] ?? 'Thông báo',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                _thoiGian(item.taoLuc),
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: item.daDoc
                          ? const Icon(Icons.chevron_right_rounded)
                          : Icon(Icons.circle, size: 10, color: colors.primary),
                      onTap: () => _mo(item),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class _CaiDatThongBaoSheet extends StatefulWidget {
  const _CaiDatThongBaoSheet({
    required this.service,
    required this.preferences,
  });

  final ThongBaoService service;
  final Map<String, bool> preferences;

  @override
  State<_CaiDatThongBaoSheet> createState() => _CaiDatThongBaoSheetState();
}

class _CaiDatThongBaoSheetState extends State<_CaiDatThongBaoSheet> {
  late final Map<String, bool> _preferences = Map.of(widget.preferences);
  bool _saving = false;

  static const _labels = <String, String>{
    'TRIP_STARTED': 'Chuyến xe bắt đầu',
    'TRIP_COMPLETED': 'Chuyến xe kết thúc',
    'STUDENT_BOARDED': 'Học sinh lên xe',
    'STUDENT_DROPPED_OFF': 'Học sinh xuống xe',
    'ATTENDANCE_RECORDED': 'Cập nhật điểm danh',
    'ROUTE_ASSIGNED': 'Thay đổi phân công tuyến',
    'TRIP_ALERT': 'Cảnh báo vận hành',
    'PROFILE_EXPIRING': 'Hồ sơ sắp đến hạn',
  };

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.service.luuCaiDat(_preferences);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể lưu cài đặt. Vui lòng thử lại.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Gửi thông báo đẩy',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Tắt thông báo đẩy không xóa tin khỏi hộp thư.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: _preferences.entries.map((entry) {
                  return SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_labels[entry.key] ?? entry.key),
                    value: entry.value,
                    onChanged: _saving
                        ? null
                        : (value) =>
                              setState(() => _preferences[entry.key] = value),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('notifications-settings-save'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Lưu cài đặt'),
            ),
          ],
        ),
      ),
    );
  }
}
