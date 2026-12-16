import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Khu vực "Hành trình & Điểm danh" chia 2 phần: Điểm dừng và Thời gian biểu.
class TripScheduleSection extends StatefulWidget {
  final Map<String, dynamic> trip;
  final Map<String, dynamic>? schedule;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;
  final Widget? attendance;

  const TripScheduleSection({
    super.key,
    required this.trip,
    required this.schedule,
    required this.loading,
    required this.error,
    required this.onRefresh,
    this.attendance,
  });

  @override
  State<TripScheduleSection> createState() => _TripScheduleSectionState();
}

class _TripScheduleSectionState extends State<TripScheduleSection> {
  String _tab = 'diem_dung';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TabSwitch(
          current: _tab,
          onChanged: (value) {
            if (value == _tab) return;
            setState(() {
              _tab = value;
            });
          },
        ),
        if (widget.loading) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: const LinearProgressIndicator(minHeight: 2),
          ),
        ],
        const SizedBox(height: 12),
        if (_tab == 'diem_dung')
          _buildStopsTab(context, scheme)
        else
          _buildTimetableTab(context, scheme),
      ],
    );
  }

  String _tripStatus() {
    final scheduleStatus = widget.schedule?['trang_thai']?.toString();
    if (scheduleStatus != null && scheduleStatus.isNotEmpty) {
      return scheduleStatus;
    }
    final coChuyen =
        widget.trip['co_chuyen_hom_nay'] == true ||
        (widget.trip['co_chuyen_hom_nay'] == null &&
            widget.trip['chuyen_di_id'] != null);
    return coChuyen
        ? widget.trip['trang_thai']?.toString() ?? 'CHUA_CHAY'
        : 'CHUA_TAO';
  }

  bool _coChuyenHomNay() {
    return widget.trip['co_chuyen_hom_nay'] == true ||
        (widget.trip['co_chuyen_hom_nay'] == null &&
            widget.trip['chuyen_di_id'] != null);
  }

  Map<String, dynamic>? _mapOf(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  List<Map<String, dynamic>> _stops() {
    final rawStops = widget.schedule?['diem_dung'];
    final result = <Map<String, dynamic>>[];
    if (rawStops is List) {
      for (final raw in rawStops) {
        final map = _mapOf(raw);
        if (map != null) result.add(map);
      }
    }
    if (result.isNotEmpty) return result;
    final tenDiem = widget.trip['ten_diem_dung']?.toString().trim() ?? '';
    if (tenDiem.isNotEmpty) {
      result.add({
        'id': widget.trip['diem_dung_cua_con_id'],
        'thu_tu': 1,
        'ten': tenDiem,
        'gio_du_kien': widget.trip['gio_du_kien'],
        'la_diem_cua_con': true,
      });
    }
    return result;
  }

  Widget _buildStopsTab(BuildContext context, ColorScheme scheme) {
    final status = _tripStatus();
    final coChuyen = _coChuyenHomNay();
    final start = _mapOf(widget.schedule?['vi_tri_bat_dau']);
    final stops = _stops();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StartLocationRow(start: start, status: status),
        if (stops.isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: Text(
              'Các điểm dừng của tuyến',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ...List.generate(stops.length, (index) {
            return _StopPointRow(
              stop: stops[index],
              index: index,
              isLast: index == stops.length - 1,
              highlight: stops[index]['la_diem_cua_con'] == true,
            );
          }),
        ],
        if (widget.error != null && widget.schedule == null) ...[
          const SizedBox(height: 8),
          _InlineError(message: widget.error!, onRetry: widget.onRefresh),
        ],
        if (widget.attendance != null) ...[
          const SizedBox(height: 8),
          Divider(height: 1, color: scheme.outlineVariant),
          const SizedBox(height: 12),
          Text(
            'Điểm danh của con',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          widget.attendance!,
        ] else if (!coChuyen) ...[
          const SizedBox(height: 8),
          Text(
            'Chuyến hôm nay chưa được khởi tạo. Tuyến và giờ đón phía trên là lịch đã đăng ký.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  Widget _buildTimetableTab(BuildContext context, ColorScheme scheme) {
    final schedule = widget.schedule;
    final stopsRaw = schedule?['diem_dung'];
    final stops = <Map<String, dynamic>>[];
    if (stopsRaw is List) {
      for (final raw in stopsRaw) {
        final map = _mapOf(raw);
        if (map != null) stops.add(map);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Thời gian biểu',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (widget.loading)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            IconButton(
              tooltip: 'Cập nhật thời gian biểu',
              visualDensity: VisualDensity.compact,
              onPressed: widget.loading ? null : widget.onRefresh,
              icon: const Icon(Icons.refresh_rounded, size: 19),
            ),
          ],
        ),
        if (schedule == null)
          widget.loading
              ? Text(
                  'Đang tải thời gian biểu...',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              : widget.error != null
              ? _InlineError(message: widget.error!, onRetry: widget.onRefresh)
              : Text(
                  'Chưa có dữ liệu thời gian biểu cho chuyến này.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
        else ...[
          _TimetableBanner(schedule: schedule),
          const SizedBox(height: 10),
          if (stops.isEmpty)
            Text(
              'Tuyến chưa có điểm dừng để ước tính thời gian.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            )
          else
            ...List.generate(
              stops.length,
              (index) => _TimetableStopRow(stop: stops[index], index: index),
            ),
          if (widget.error != null) ...[
            const SizedBox(height: 4),
            Text(
              'Không cập nhật được thời gian biểu mới: ${widget.error}',
              style: const TextStyle(fontSize: 11, color: Colors.orange),
            ),
          ],
        ],
      ],
    );
  }
}

class _TabSwitch extends StatelessWidget {
  final String current;
  final ValueChanged<String> onChanged;

  const _TabSwitch({required this.current, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabButton(
              label: 'Điểm dừng',
              icon: Icons.location_on_outlined,
              selected: current == 'diem_dung',
              onTap: () => onChanged('diem_dung'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _TabButton(
              label: 'Thời gian biểu',
              icon: Icons.schedule_rounded,
              selected: current == 'thoi_gian_bieu',
              onTap: () => onChanged('thoi_gian_bieu'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StartLocationRow extends StatelessWidget {
  final Map<String, dynamic>? start;
  final String status;

  const _StartLocationRow({required this.start, required this.status});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final thoiDiem = _formatIsoTime(start?['thoi_diem']);
    final viDo = double.tryParse(start?['vi_do']?.toString() ?? '');
    final kinhDo = double.tryParse(start?['kinh_do']?.toString() ?? '');

    String subtitle;
    if (start != null) {
      subtitle = thoiDiem.isNotEmpty
          ? 'Đã xuất phát lúc $thoiDiem'
          : 'Đã ghi nhận vị trí xuất phát';
    } else if (status == 'CHUA_CHAY' || status == 'CHUA_TAO') {
      subtitle = 'Xe chưa khởi hành';
    } else if (status == 'HOAN_THANH') {
      subtitle = 'Chuyến đã hoàn thành, không có GPS xuất phát';
    } else {
      subtitle = 'Chưa có tín hiệu GPS xuất phát';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.flag_rounded,
            size: 16,
            color: scheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Vị trí bắt đầu',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              if (viDo != null && kinhDo != null)
                Text(
                  '${viDo.toStringAsFixed(5)}, ${kinhDo.toStringAsFixed(5)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StopPointRow extends StatelessWidget {
  final Map<String, dynamic> stop;
  final int index;
  final bool isLast;
  final bool highlight;

  const _StopPointRow({
    required this.stop,
    required this.index,
    required this.isLast,
    required this.highlight,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ten = (stop['ten']?.toString() ?? '').trim();
    final diaChi = (stop['dia_chi']?.toString() ?? '').trim();
    final gio = _formatHhmm(stop['gio_du_kien']);
    final thuTu = stop['thu_tu']?.toString() ?? '${index + 1}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: highlight
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Text(
                thuTu,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: highlight ? scheme.onPrimary : scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (!isLast)
              Container(width: 2, height: 34, color: scheme.outlineVariant),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ten.isEmpty ? 'Điểm dừng $thuTu' : ten,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: highlight ? scheme.primary : null,
                  ),
                ),
                if (highlight) ...[
                  const SizedBox(height: 4),
                  _PillBadge(label: 'Điểm của con', color: scheme.primary),
                ],
                if (diaChi.isNotEmpty)
                  Text(
                    diaChi,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                if (gio.isNotEmpty)
                  Text(
                    'Giờ dự kiến: $gio',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TimetableBanner extends StatelessWidget {
  final Map<String, dynamic> schedule;

  const _TimetableBanner({required this.schedule});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final nguon = schedule['nguon_uoc_tinh']?.toString() ?? 'CHUA_CO_DU_LIEU';
    final trangThai = schedule['trang_thai']?.toString() ?? 'CHUA_TAO';
    final thoiDiemTinh = _formatIsoHm(schedule['thoi_diem_tinh']);

    String moTa;
    if (nguon == 'GOONG') {
      moTa = 'Ước tính theo vị trí xe hiện tại và thời gian di chuyển trên đường (Goong).';
    } else if (nguon == 'KHOANG_CACH') {
      moTa = 'Goong tạm thời không khả dụng — ETA ước lượng từ tọa độ xe và hệ số quãng đường, có thể sai khác thực tế.';
    } else if (trangThai == 'HOAN_THANH') {
      moTa = 'Chuyến đã hoàn thành — hiển thị giờ dự kiến theo lịch.';
    } else if (trangThai == 'CHUA_TAO' || trangThai == 'CHUA_CHAY') {
      moTa = 'Xe chưa khởi hành — hiển thị giờ dự kiến theo lịch.';
    } else {
      moTa = 'Chưa có tín hiệu GPS hiện tại — hiển thị giờ dự kiến theo lịch.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 15, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(moTa, style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (thoiDiemTinh.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Cập nhật lúc $thoiDiemTinh',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimetableStopRow extends StatelessWidget {
  final Map<String, dynamic> stop;
  final int index;

  const _TimetableStopRow({required this.stop, required this.index});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ten = (stop['ten']?.toString() ?? '').trim();
    final diaChi = (stop['dia_chi']?.toString() ?? '').trim();
    final thuTu = stop['thu_tu']?.toString() ?? '${index + 1}';
    final gioDuKien = _formatHhmm(stop['gio_du_kien']);
    final gioDen = stop['gio_den_du_kien']?.toString() ?? '';
    final coEta = gioDen.isNotEmpty;
    final phutConLai = int.tryParse(stop['phut_con_lai']?.toString() ?? '');
    final trePhut = int.tryParse(stop['tre_phut']?.toString() ?? '');
    final khoangCach = int.tryParse(stop['khoang_cach_m']?.toString() ?? '');
    final laDiemCuaCon = stop['la_diem_cua_con'] == true;
    final sapDen = stop['trang_thai'] == 'SAP_DEN';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: laDiemCuaCon
            ? scheme.primaryContainer.withValues(alpha: 0.4)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: laDiemCuaCon
            ? Border.all(color: scheme.primary.withValues(alpha: 0.45))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: laDiemCuaCon
                  ? scheme.primary
                  : scheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Text(
              thuTu,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: laDiemCuaCon
                    ? scheme.onPrimary
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ten.isEmpty ? 'Điểm dừng $thuTu' : ten,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: laDiemCuaCon ? scheme.primary : null,
                  ),
                ),
                if (laDiemCuaCon) ...[
                  const SizedBox(height: 4),
                  _PillBadge(label: 'Điểm của con', color: scheme.primary),
                ],
                if (diaChi.isNotEmpty)
                  Text(
                    diaChi,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 3),
                Text(
                  coEta
                      ? 'Dự kiến $gioDuKien • Đến khoảng $gioDen'
                      : 'Dự kiến $gioDuKien',
                  style: const TextStyle(fontSize: 12),
                ),
                if (coEta && khoangCach != null)
                  Text(
                    'Còn ${_formatDistance(khoangCach)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (coEta) ...[
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _PillBadge(
                  label: sapDen || phutConLai == 0
                      ? 'Sắp đến'
                      : 'Còn ${phutConLai ?? '?'} phút',
                  color: sapDen || phutConLai == 0
                      ? AppTheme.emerald
                      : scheme.primary,
                ),
                if (trePhut != null) ...[
                  const SizedBox(height: 4),
                  _PillBadge(
                    label: _delayLabel(trePhut),
                    color: _delayColor(trePhut),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _PillBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _InlineError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: const TextStyle(fontSize: 12, color: Colors.redAccent),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Thử lại')),
      ],
    );
  }
}

String _delayLabel(int trePhut) {
  if (trePhut > 0) return 'Trễ $trePhut phút';
  if (trePhut < 0) return 'Sớm ${-trePhut} phút';
  return 'Đúng giờ';
}

Color _delayColor(int trePhut) {
  if (trePhut > 5) return Colors.red.shade600;
  if (trePhut > 0) return Colors.orange.shade700;
  if (trePhut < 0) return Colors.teal;
  return AppTheme.emerald;
}

String _formatHhmm(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  if (text.isEmpty) return '--:--';
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(text);
  if (match != null) {
    return '${match.group(1)!.padLeft(2, '0')}:${match.group(2)}';
  }
  final dt = DateTime.tryParse(text);
  if (dt == null) return text;
  final local = dt.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String _formatIsoTime(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  if (text.isEmpty) return '';
  final dt = DateTime.tryParse(text);
  if (dt == null) return '';
  final local = dt.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String _formatIsoHm(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  if (text.isEmpty) return '';
  final dt = DateTime.tryParse(text);
  if (dt == null) return '';
  final local = dt.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}';
}

String _formatDistance(int meters) {
  if (meters >= 1000) {
    final km = meters / 1000;
    return '${km >= 10 ? km.toStringAsFixed(0) : km.toStringAsFixed(1)} km';
  }
  return '$meters m';
}
