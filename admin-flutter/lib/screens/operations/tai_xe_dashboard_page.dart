import 'package:flutter/material.dart';

import '../../models/nguoi_dung.dart';
import '../../models/van_hanh.dart';
import '../../operations/van_hanh_service.dart';

class TaiXeDashboardPage extends StatefulWidget {
  const TaiXeDashboardPage({
    super.key,
    required this.nguoiDung,
    required this.vanHanhService,
    required this.onChonChuyen,
  });

  final NguoiDung nguoiDung;
  final VanHanhService vanHanhService;
  final Future<void> Function(ChuyenDi) onChonChuyen;

  @override
  State<TaiXeDashboardPage> createState() => _TaiXeDashboardPageState();
}

class _TaiXeDashboardPageState extends State<TaiXeDashboardPage> {
  List<ChuyenDi> _chuyen = [];
  bool _dangTai = true;
  String? _loi;

  @override
  void initState() {
    super.initState();
    _taiChuyen();
  }

  Future<void> _taiChuyen() async {
    setState(() {
      _dangTai = true;
      _loi = null;
    });
    try {
      final chuyen = await widget.vanHanhService.layDanhSachChuyenHomNay();
      if (!mounted) return;
      setState(() {
        _chuyen = chuyen;
        _dangTai = false;
      });
    } on VanHanhApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loi = e.message;
        _dangTai = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loi = 'Không thể tải chuyến được phân công.';
        _dangTai = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _taiChuyen,
      child: ListView(
        key: const Key('tai-xe-dashboard-list'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Card(
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.directions_bus_filled_rounded,
                        color: colors.onPrimaryContainer,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'CA LÁI XE',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Xin chào ${widget.nguoiDung.hoTen}. Chọn chuyến để bắt đầu lộ trình và chia sẻ GPS.',
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${_chuyen.length} chuyến được phân công hôm nay',
                    key: const Key('tai-xe-trip-count'),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_dangTai)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loi != null)
            _TrangThaiChuyen(
              thongDiep: _loi!,
              nutThuLai: true,
              onThuLai: _taiChuyen,
            )
          else if (_chuyen.isEmpty)
            const _TrangThaiChuyen(
              thongDiep: 'Hôm nay chưa có chuyến nào được phân công cho bạn.',
              icon: Icons.event_available_outlined,
            )
          else ...[
            Text(
              'LỘ TRÌNH HÔM NAY',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
                letterSpacing: 1,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            for (final chuyen in _chuyen)
              _TheChuyenTaiXe(
                chuyen: chuyen,
                onMo: () => widget.onChonChuyen(chuyen),
              ),
          ],
        ],
      ),
    );
  }
}

class _TheChuyenTaiXe extends StatelessWidget {
  const _TheChuyenTaiXe({required this.chuyen, required this.onMo});

  final ChuyenDi chuyen;
  final VoidCallback onMo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (nhan, icon, color) = switch (chuyen.trangThai) {
      TrangThaiChuyen.chuaChay => (
        'SẴN SÀNG XUẤT PHÁT',
        Icons.play_circle_outline_rounded,
        colors.primary,
      ),
      TrangThaiChuyen.dangChay => (
        'CHUYẾN ĐANG CHẠY',
        Icons.navigation_rounded,
        Colors.green.shade700,
      ),
      TrangThaiChuyen.hoanThanh => (
        'ĐÃ HOÀN THÀNH',
        Icons.task_alt_rounded,
        colors.tertiary,
      ),
    };

    return Card(
      key: Key('tai-xe-trip-${chuyen.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    nhan,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: color, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              chuyen.tenTuyen,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _ThongTinChuyen(
                  icon: Icons.directions_bus_outlined,
                  text: chuyen.bienSo,
                ),
                _ThongTinChuyen(
                  icon: Icons.route_outlined,
                  text: chuyen.chieu.ten,
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: Key('tai-xe-mo-chuyen-${chuyen.id}'),
                onPressed: onMo,
                icon: Icon(
                  chuyen.laDangChay
                      ? Icons.my_location_rounded
                      : Icons.alt_route_rounded,
                ),
                label: Text(
                  chuyen.laDangChay
                      ? 'MỞ LỘ TRÌNH VÀ GPS'
                      : chuyen.laChuaChay
                      ? 'KIỂM TRA VÀ BẮT ĐẦU'
                      : 'XEM LỘ TRÌNH',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThongTinChuyen extends StatelessWidget {
  const _ThongTinChuyen({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 16,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 5),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _TrangThaiChuyen extends StatelessWidget {
  const _TrangThaiChuyen({
    required this.thongDiep,
    this.icon = Icons.info_outline_rounded,
    this.nutThuLai = false,
    this.onThuLai,
  });

  final String thongDiep;
  final IconData icon;
  final bool nutThuLai;
  final VoidCallback? onThuLai;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      children: [
        Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(thongDiep, textAlign: TextAlign.center),
        if (nutThuLai) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onThuLai,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tải lại'),
          ),
        ],
      ],
    ),
  );
}
