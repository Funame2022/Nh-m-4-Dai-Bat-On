import 'package:flutter/material.dart';

import '../../models/nguoi_dung.dart';
import '../../models/van_hanh.dart';
import '../../operations/van_hanh_service.dart';

class BaoMauDashboardPage extends StatefulWidget {
  const BaoMauDashboardPage({
    super.key,
    required this.nguoiDung,
    required this.vanHanhService,
    required this.onChonChuyen,
  });

  final NguoiDung nguoiDung;
  final VanHanhService vanHanhService;
  final Future<void> Function(ChuyenDi) onChonChuyen;

  @override
  State<BaoMauDashboardPage> createState() => _BaoMauDashboardPageState();
}

class _BaoMauDashboardPageState extends State<BaoMauDashboardPage> {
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
        _loi = 'Không thể tải danh sách chuyến hôm nay.';
        _dangTai = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dangChay = _chuyen.where((chuyen) => chuyen.laDangChay).toList();
    final sapChay = _chuyen.where((chuyen) => chuyen.laChuaChay).toList();
    final hoanThanh = _chuyen.where((chuyen) => chuyen.laHoanThanh).toList();

    return RefreshIndicator(
      onRefresh: _taiChuyen,
      child: ListView(
        key: const Key('bao-mau-dashboard-list'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Card(
            color: colors.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.fact_check_rounded,
                        size: 28,
                        color: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'ĐIỂM DANH TRÊN XE',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: colors.onSecondaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Xin chào ${widget.nguoiDung.hoTen}. Theo dõi chuyến, đọc lý do nghỉ và xác nhận học sinh tại trạm.',
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                  const SizedBox(height: 14),
                  const _HuongDanBuoc(so: '1', text: 'Mở chuyến đang chạy'),
                  const SizedBox(height: 6),
                  const _HuongDanBuoc(
                    so: '2',
                    text: 'Chọn trạm để xem danh sách và điểm danh',
                  ),
                ],
              ),
            ),
          ),
          if (_dangTai)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loi != null)
            _TrangThaiBaoMau(thongDiep: _loi!, onThuLai: _taiChuyen)
          else if (_chuyen.isEmpty)
            const _TrangThaiBaoMau(
              thongDiep: 'Chưa có chuyến nào được phân công hôm nay.',
              icon: Icons.event_available_outlined,
            )
          else ...[
            if (dangChay.isNotEmpty) ...[
              const _TieuDeNhom(
                icon: Icons.sensors_rounded,
                ten: 'ĐANG CHẠY — CẦN THEO DÕI',
              ),
              for (final chuyen in dangChay)
                _TheDiemDanh(
                  chuyen: chuyen,
                  onMo: () => widget.onChonChuyen(chuyen),
                ),
            ],
            if (sapChay.isNotEmpty) ...[
              const _TieuDeNhom(
                icon: Icons.schedule_rounded,
                ten: 'CHƯA XUẤT PHÁT',
              ),
              for (final chuyen in sapChay)
                _TheDiemDanh(
                  chuyen: chuyen,
                  onMo: () => widget.onChonChuyen(chuyen),
                ),
            ],
            if (hoanThanh.isNotEmpty) ...[
              const _TieuDeNhom(
                icon: Icons.task_alt_rounded,
                ten: 'ĐÃ HOÀN THÀNH',
              ),
              for (final chuyen in hoanThanh)
                _TheDiemDanh(
                  chuyen: chuyen,
                  onMo: () => widget.onChonChuyen(chuyen),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _HuongDanBuoc extends StatelessWidget {
  const _HuongDanBuoc({required this.so, required this.text});

  final String so;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: colors.onSecondaryContainer,
          foregroundColor: colors.secondaryContainer,
          child: Text(
            so,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.onSecondaryContainer),
          ),
        ),
      ],
    );
  }
}

class _TieuDeNhom extends StatelessWidget {
  const _TieuDeNhom({required this.icon, required this.ten});

  final IconData icon;
  final String ten;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          ten,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 0.4),
        ),
      ],
    ),
  );
}

class _TheDiemDanh extends StatelessWidget {
  const _TheDiemDanh({required this.chuyen, required this.onMo});

  final ChuyenDi chuyen;
  final VoidCallback onMo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dangChay = chuyen.laDangChay;
    final hoanThanh = chuyen.laHoanThanh;
    return Card(
      key: Key('bao-mau-trip-${chuyen.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        leading: CircleAvatar(
          backgroundColor: dangChay
              ? Colors.green.withValues(alpha: 0.14)
              : colors.surfaceContainerHighest,
          foregroundColor: dangChay ? Colors.green.shade800 : colors.primary,
          child: Icon(
            dangChay
                ? Icons.fact_check_rounded
                : hoanThanh
                ? Icons.task_alt_rounded
                : Icons.directions_bus_outlined,
          ),
        ),
        title: Text(
          chuyen.tenTuyen,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '${chuyen.bienSo}  ·  ${chuyen.chieu.ten}\n'
            '${dangChay
                ? 'Xe đang chạy'
                : hoanThanh
                ? 'Đã hoàn thành'
                : 'Đang chờ xe xuất phát'}',
          ),
        ),
        isThreeLine: true,
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: colors.onSurfaceVariant,
        ),
        onTap: onMo,
      ),
    );
  }
}

class _TrangThaiBaoMau extends StatelessWidget {
  const _TrangThaiBaoMau({
    required this.thongDiep,
    this.icon = Icons.info_outline_rounded,
    this.onThuLai,
  });

  final String thongDiep;
  final IconData icon;
  final VoidCallback? onThuLai;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      children: [
        Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(thongDiep, textAlign: TextAlign.center),
        if (onThuLai != null) ...[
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
