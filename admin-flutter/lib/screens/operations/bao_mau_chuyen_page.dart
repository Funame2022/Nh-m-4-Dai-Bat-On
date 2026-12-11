import 'package:flutter/material.dart';

import '../../models/van_hanh.dart';
import '../../operations/van_hanh_service.dart';
import '../../widgets/trang_thai_danh_sach.dart';
import 'widgets/hoc_sinh_item_widget.dart';

class BaoMauChuyenPage extends StatefulWidget {
  const BaoMauChuyenPage({
    super.key,
    required this.chuyenId,
    this.initialChuyen,
    required this.vanHanhService,
  });

  final int chuyenId;
  final ChuyenDi? initialChuyen;
  final VanHanhService vanHanhService;

  @override
  State<BaoMauChuyenPage> createState() => _BaoMauChuyenPageState();
}

class _BaoMauChuyenPageState extends State<BaoMauChuyenPage> {
  ChiTietChuyenDi? _chiTiet;
  bool _dangTai = true;
  String? _loi;
  final Set<int> _dangXuLy = {};

  @override
  void initState() {
    super.initState();
    _taiChiTiet();
  }

  Future<void> _taiChiTiet() async {
    setState(() {
      _dangTai = true;
      _loi = null;
    });
    try {
      final chiTiet = await widget.vanHanhService.layChiTietChuyen(
        widget.chuyenId,
      );
      if (!mounted) return;
      setState(() {
        _chiTiet = chiTiet;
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
        _loi = 'Không thể tải danh sách học sinh của chuyến.';
        _dangTai = false;
      });
    }
  }

  Future<void> _ghiNhan(HocSinhDiemDanh hocSinh, String suKien) async {
    if (_dangXuLy.contains(hocSinh.id) ||
        hocSinh.coDonBaoNghi ||
        hocSinh.diemDungId == null ||
        _chiTiet?.chuyenDi.laHoanThanh == true) {
      return;
    }
    setState(() => _dangXuLy.add(hocSinh.id));
    try {
      await widget.vanHanhService.diemDanh(
        chuyenId: widget.chuyenId,
        hocSinhId: hocSinh.id,
        diemDungId: hocSinh.diemDungId,
        suKien: suKien,
      );
      if (!mounted) return;
      setState(() {
        _chiTiet = _chiTiet?.capNhatDiemDanh(
          hocSinhId: hocSinh.id,
          suKien: suKien,
        );
        _dangXuLy.remove(hocSinh.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            suKien == 'LEN_XE'
                ? 'Đã ghi nhận ${hocSinh.hoTen} lên xe.'
                : 'Đã ghi nhận ${hocSinh.hoTen} xuống đúng trạm.',
          ),
        ),
      );
    } on VanHanhApiException catch (e) {
      if (!mounted) return;
      setState(() => _dangXuLy.remove(hocSinh.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể ghi nhận điểm danh: ${e.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _dangXuLy.remove(hocSinh.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể kết nối máy chủ điểm danh.')),
      );
    }
  }

  Widget _buildTram(
    BuildContext context,
    ChiTietChuyenDi chiTiet,
    DiemDung diemDung,
    Map<int, String> tenTram,
  ) {
    final colors = Theme.of(context).colorScheme;
    final hocSinh = chiTiet.dsHocSinhTheoDiem(diemDung.id);
    final soHoanTat = hocSinh
        .where((hs) => hs.coDonBaoNghi || hs.daXuongXe)
        .length;
    return Card(
      key: Key('bao-mau-stop-${diemDung.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Text('${diemDung.thuTu}'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        diemDung.ten,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (diemDung.gioDuKien?.isNotEmpty == true) ...[
                        const SizedBox(height: 3),
                        Text(
                          'Dự kiến ${diemDung.gioDuKien}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  '$soHoanTat/${hocSinh.length}',
                  key: Key('bao-mau-stop-progress-${diemDung.id}'),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (hocSinh.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 18, 8, 18),
                child: Text('Chưa có học sinh đăng ký tại trạm này.'),
              )
            else ...[
              const Divider(height: 20),
              for (final hs in hocSinh)
                HocSinhItemWidget(
                  hocSinh: hs,
                  tenDiemDung: tenTram[hs.diemDungId],
                  dangXuLy: _dangXuLy.contains(hs.id),
                  onDiemDanhLenXe: () => _ghiNhan(hs, 'LEN_XE'),
                  onDiemDanhXuongXe: () => _ghiNhan(hs, 'XUONG_XE'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chuyen = _chiTiet?.chuyenDi ?? widget.initialChuyen;
    final title = chuyen?.tenTuyen ?? 'Điểm danh học sinh';
    return Scaffold(
      key: const Key('bao-mau-chuyen-page'),
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            key: const Key('bao-mau-refresh'),
            tooltip: 'Làm mới',
            onPressed: _taiChiTiet,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _dangTai
          ? const TrangThaiDangTai(thongDiep: 'Đang tải danh sách học sinh...')
          : _loi != null
          ? TrangThaiLoi(
              retryKey: const Key('bao-mau-retry'),
              thongDiep: _loi!,
              onThuLai: _taiChiTiet,
            )
          : _chiTiet == null
          ? const Center(child: Text('Không tìm thấy thông tin chuyến.'))
          : _buildDanhSach(context, _chiTiet!),
    );
  }

  Widget _buildDanhSach(BuildContext context, ChiTietChuyenDi chiTiet) {
    final colors = Theme.of(context).colorScheme;
    final chuyen = chiTiet.chuyenDi;
    final tenTram = {for (final tram in chiTiet.diemDung) tram.id: tram.ten};
    final hocSinhChuaPhanCong = chiTiet.hocSinh
        .where(
          (hs) => hs.diemDungId == null || !tenTram.containsKey(hs.diemDungId),
        )
        .toList();

    return RefreshIndicator(
      onRefresh: _taiChiTiet,
      child: ListView(
        key: const Key('bao-mau-attendance-list'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            color: chuyen.laDangChay
                ? colors.primaryContainer
                : colors.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        chuyen.laDangChay
                            ? Icons.sensors_rounded
                            : Icons.directions_bus_outlined,
                        color: chuyen.laDangChay
                            ? colors.onPrimaryContainer
                            : colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          chuyen.laDangChay
                              ? 'TUYẾN ĐANG CHẠY'
                              : chuyen.laHoanThanh
                              ? 'CHUYẾN ĐÃ KẾT THÚC'
                              : 'CHỜ TÀI XẾ BẮT ĐẦU',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: chuyen.laDangChay
                                    ? colors.onPrimaryContainer
                                    : colors.onSurfaceVariant,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${chuyen.bienSo}  ·  ${chuyen.chieu.ten}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: chuyen.laDangChay
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _ThongKeHocSinh(
                        nhan: 'Tổng học sinh',
                        giaTri: chiTiet.tongSoHocSinh,
                      ),
                      _ThongKeHocSinh(
                        nhan: 'Đang trên xe',
                        giaTri: chiTiet.soHocSinhTrenXe,
                      ),
                      _ThongKeHocSinh(
                        nhan: 'Báo nghỉ',
                        giaTri: chiTiet.soHocSinhBaoNghi,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
            child: Text(
              'DANH SÁCH THEO TRẠM',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
                letterSpacing: 0.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (chiTiet.diemDung.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Tuyến này chưa có điểm dừng được thiết lập.'),
              ),
            )
          else
            for (final tram in chiTiet.diemDung)
              _buildTram(context, chiTiet, tram, tenTram),
          if (hocSinhChuaPhanCong.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
              child: Text(
                'CHƯA CÓ TRẠM ĐƯỢC PHÂN CÔNG',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            for (final hs in hocSinhChuaPhanCong)
              HocSinhItemWidget(hocSinh: hs, onDiemDanhLenXe: null),
          ],
        ],
      ),
    );
  }
}

class _ThongKeHocSinh extends StatelessWidget {
  const _ThongKeHocSinh({required this.nhan, required this.giaTri});

  final String nhan;
  final int giaTri;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$nhan: $giaTri',
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }
}
