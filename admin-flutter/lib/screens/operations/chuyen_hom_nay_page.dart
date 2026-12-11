import 'package:flutter/material.dart';

import '../../models/nguoi_dung.dart';
import '../../models/van_hanh.dart';
import '../../operations/van_hanh_service.dart';
import '../../widgets/trang_thai_danh_sach.dart';

class ChuyenHomNayPage extends StatefulWidget {
  const ChuyenHomNayPage({
    super.key,
    required this.vanHanhService,
    required this.nguoiDung,
    required this.onChonChuyen,
  });

  final VanHanhService vanHanhService;
  final NguoiDung nguoiDung;
  final Future<void> Function(ChuyenDi) onChonChuyen;

  @override
  State<ChuyenHomNayPage> createState() => _ChuyenHomNayPageState();
}

class _ChuyenHomNayPageState extends State<ChuyenHomNayPage> {
  bool _dangTai = true;
  String? _loi;
  List<ChuyenDi> _dsChuyen = [];
  DateTime _ngayChon = DateTime.now();

  @override
  void initState() {
    super.initState();
    _taiDuLieu();
  }

  Future<void> _taiDuLieu() async {
    setState(() {
      _dangTai = true;
      _loi = null;
    });

    try {
      final ketQua = await widget.vanHanhService.layDanhSachChuyenHomNay(
        ngay: _ngayChon,
      );
      if (!mounted) return;
      setState(() {
        _dsChuyen = ketQua;
        _dangTai = false;
      });
    } on VanHanhApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loi = e.message;
        _dangTai = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loi = 'Không thể tải danh sách chuyến đi ($e)';
        _dangTai = false;
      });
    }
  }

  String _formatNgay(DateTime ngay) {
    const thu = [
      'Thứ Hai',
      'Thứ Ba',
      'Thứ Tư',
      'Thứ Năm',
      'Thứ Sáu',
      'Thứ Bảy',
      'Chủ Nhật',
    ];
    final tenThu = thu[ngay.weekday - 1];
    return '$tenThu, ngày ${ngay.day.toString().padLeft(2, '0')}/'
        '${ngay.month.toString().padLeft(2, '0')}/${ngay.year}';
  }

  Future<void> _chonNgay() async {
    final ngay = await showDatePicker(
      context: context,
      initialDate: _ngayChon,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (!mounted || ngay == null) return;
    if (ngay.year == _ngayChon.year &&
        ngay.month == _ngayChon.month &&
        ngay.day == _ngayChon.day) {
      return;
    }
    setState(() => _ngayChon = ngay);
    await _taiDuLieu();
  }

  Future<void> _moChiTiet(ChuyenDi chuyen) async {
    await widget.onChonChuyen(chuyen);
    await _taiDuLieu();
  }

  Widget _buildHeaderCard(ThemeData theme) {
    final colors = theme.colorScheme;
    final laTaiXe = widget.nguoiDung.laTaiXe;
    final roleColor = laTaiXe ? colors.primary : colors.secondary;

    return Card(
      key: const Key('card-ca-truc-header'),
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: roleColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    laTaiXe
                        ? Icons.directions_bus_rounded
                        : Icons.support_agent_rounded,
                    color: roleColor,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.nguoiDung.hoTen,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.nguoiDung.sdt ?? 'Chưa có số điện thoại',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: roleColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: roleColor.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        laTaiXe
                            ? Icons.directions_bus_rounded
                            : Icons.fact_check_outlined,
                        size: 13,
                        color: roleColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        laTaiXe ? 'VẬN HÀNH' : 'ĐIỂM DANH',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: roleColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 15,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _formatNgay(_ngayChon),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('chuyen-chon-ngay'),
                  tooltip: 'Chọn ngày chuyến',
                  onPressed: _dangTai ? null : _chonNgay,
                  icon: const Icon(Icons.calendar_month_outlined),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              laTaiXe
                  ? 'Theo dõi xe, tuyến và trạng thái ca chạy được phân công.'
                  : 'Theo dõi học sinh theo điểm dừng và ghi nhận lên, xuống xe.',
              key: const Key('ca-truc-role-description'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChuyenCard(ChuyenDi chuyen, ThemeData theme) {
    final colors = theme.colorScheme;
    final laTaiXe = widget.nguoiDung.laTaiXe;
    final laDangChay = chuyen.laDangChay;
    final laHoanThanh = chuyen.laHoanThanh;

    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (laDangChay) {
      statusColor = Colors.green.shade700;
      statusText = 'Đang chạy';
      statusIcon = Icons.sensors_rounded;
    } else if (laHoanThanh) {
      statusColor = Colors.teal.shade700;
      statusText = 'Đã hoàn thành';
      statusIcon = Icons.task_alt_rounded;
    } else {
      statusColor = Colors.orange.shade700;
      statusText = 'Chưa chạy';
      statusIcon = Icons.schedule_rounded;
    }

    return Card(
      key: Key('chuyen-card-${chuyen.id}'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: laDangChay ? 2 : 0,
      color: laDangChay
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: laDangChay
              ? colors.primary.withValues(alpha: 0.6)
              : colors.outlineVariant.withValues(alpha: 0.5),
          width: laDangChay ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _moChiTiet(chuyen),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hàng 1: Tuyến & Biển số xe
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      chuyen.tenTuyen,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.directions_bus_rounded,
                          size: 14,
                          color: colors.onPrimaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          chuyen.bienSo,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Hàng 2: Chiều đi & Trạng thái
              Row(
                children: [
                  Icon(
                    chuyen.chieu == ChieuChuyen.donSang
                        ? Icons.wb_sunny_outlined
                        : Icons.nights_stay_outlined,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      chuyen.chieu.ten,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 14, color: statusColor),
                        const SizedBox(width: 4),
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Hàng 3: Nút hành động chính
              SizedBox(
                width: double.infinity,
                child: laDangChay
                    ? FilledButton.icon(
                        key: Key('btn-chuyen-action-${chuyen.id}'),
                        onPressed: () => _moChiTiet(chuyen),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.green.shade700,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: Icon(
                          laTaiXe
                              ? Icons.my_location_outlined
                              : Icons.checklist_rounded,
                        ),
                        label: Text(
                          laTaiXe
                              ? 'Theo dõi ca xe & GPS'
                              : 'Tiếp tục điểm danh học sinh',
                        ),
                      )
                    : (laHoanThanh
                          ? OutlinedButton.icon(
                              key: Key('btn-chuyen-action-${chuyen.id}'),
                              onPressed: () => _moChiTiet(chuyen),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: Icon(
                                laTaiXe
                                    ? Icons.route_outlined
                                    : Icons.history_rounded,
                              ),
                              label: Text(
                                laTaiXe
                                    ? 'Xem lịch sử chuyến xe'
                                    : 'Xem lịch sử điểm danh',
                              ),
                            )
                          : FilledButton.tonalIcon(
                              key: Key('btn-chuyen-action-${chuyen.id}'),
                              onPressed: () => _moChiTiet(chuyen),
                              style: FilledButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: Icon(
                                laTaiXe
                                    ? Icons.directions_bus_outlined
                                    : Icons.people_alt_outlined,
                              ),
                              label: Text(
                                laTaiXe
                                    ? 'Mở thông tin xe & tuyến'
                                    : 'Mở danh sách theo điểm dừng',
                              ),
                            )),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_dangTai) {
      return const TrangThaiDangTai(
        thongDiep: 'Đang tải lịch trình hôm nay...',
      );
    }

    if (_loi != null) {
      return TrangThaiLoi(
        retryKey: const Key('chuyen-retry'),
        thongDiep: _loi!,
        onThuLai: _taiDuLieu,
      );
    }

    if (_dsChuyen.isEmpty) {
      return RefreshIndicator(
        onRefresh: _taiDuLieu,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _buildHeaderCard(theme),
            const SizedBox(height: 40),
            TrangThaiRong(
              refreshKey: const Key('chuyen-refresh-empty'),
              icon: Icons.directions_bus_outlined,
              thongDiep: 'Không có ca xe nào được phân công vào ngày này.',
              onLamMoi: _taiDuLieu,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _taiDuLieu,
      child: ListView.builder(
        key: const PageStorageKey<String>('ds-chuyen-hom-nay-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _dsChuyen.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildHeaderCard(theme);
          }
          final chuyen = _dsChuyen[index - 1];
          return _buildChuyenCard(chuyen, theme);
        },
      ),
    );
  }
}
