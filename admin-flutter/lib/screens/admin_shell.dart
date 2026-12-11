import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../auth/token_storage.dart';
import '../fleet/quan_ly_service.dart';
import '../auth/auth_service.dart';
import '../models/nguoi_dung.dart';
import '../operations/quan_ly_operations_service.dart';
import '../operations/thong_bao_service.dart';
import 'fleet/tai_xe_page.dart';
import 'fleet/xe_page.dart';
import 'monitoring/giam_sat_page.dart';
import 'reports/bao_cao_page.dart';
import 'routes/tuyen_page.dart';
import 'fleet/bao_mau_page.dart';
import 'settings_screen.dart';
import 'thong_bao_page.dart';
import '../widgets/brand_background.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.nguoiDung,
    required this.authService,
    required this.onLogout,
    required this.onSwitchAccount,
    required this.onUserUpdated,
    required this.quanLyService,
    required this.operationsService,
    required this.isDark,
    required this.onToggleTheme,
    this.thongBaoService,
  });

  final NguoiDung nguoiDung;
  final AuthService authService;
  final Future<void> Function() onLogout;
  final Future<void> Function() onSwitchAccount;
  final ValueChanged<NguoiDung> onUserUpdated;
  final QuanLyService quanLyService;
  final QuanLyOperationsService operationsService;
  final bool isDark;
  final Future<void> Function() onToggleTheme;
  final ThongBaoService? thongBaoService;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  static const List<String> _tieuDe = [
    'Tổng quan',
    'Xe',
    'Tài xế',
    'Bảo mẫu',
    'Tuyến',
    'Giám sát',
    'Báo cáo',
    'Cài đặt',
  ];
  int _chiSo = 0;
  int _soThongBaoChuaDoc = 0;
  late final ThongBaoService _thongBaoService;
  bool _tuSoHuuThongBaoService = false;
  Timer? _dongBoThongBao;

  @override
  void initState() {
    super.initState();
    _thongBaoService =
        widget.thongBaoService ??
        ThongBaoService(
          client: http.Client(),
          storage: const SecureTokenStorage(),
          baseUrl: widget.authService.baseUrl,
        );
    _tuSoHuuThongBaoService = widget.thongBaoService == null;
    _taiSoThongBao();
    _dongBoThongBao = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _taiSoThongBao(),
    );
  }

  @override
  void dispose() {
    _dongBoThongBao?.cancel();
    if (_tuSoHuuThongBaoService) _thongBaoService.close();
    super.dispose();
  }

  Future<void> _taiSoThongBao() async {
    try {
      final hopThu = await _thongBaoService.layHopThu(limit: 1);
      if (!mounted) return;
      setState(() => _soThongBaoChuaDoc = hopThu.unreadCount);
    } catch (_) {}
  }

  Future<void> _moHopThu() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ThongBaoPage(
          service: _thongBaoService,
          nguoiDung: widget.nguoiDung,
          onUnreadChanged: (count) {
            if (mounted) setState(() => _soThongBaoChuaDoc = count);
          },
          onOpenTarget: (thongBao) async {
            final trang = switch (thongBao.loaiDoiTuong) {
              'PHAN_CONG' => 4,
              'HO_SO' => 3,
              'CHUYEN' || 'HOC_SINH' => 5,
              _ => 0,
            };
            _chonTrang(trang);
          },
        ),
      ),
    );
    if (mounted) _taiSoThongBao();
  }

  void _chonTrang(int chiSo) {
    if (chiSo == _chiSo) return;
    setState(() => _chiSo = chiSo);
  }

  Widget _trangHienTai() {
    switch (_chiSo) {
      case 1:
        return XePage(service: widget.quanLyService);
      case 2:
        return TaiXePage(service: widget.quanLyService);
      case 3:
        return BaoMauPage(service: widget.operationsService);
      case 4:
        return TuyenPage(
          operationsService: widget.operationsService,
          fleetService: widget.quanLyService,
        );
      case 5:
        return GiamSatPage(service: widget.operationsService);
      case 6:
        return BaoCaoPage(service: widget.operationsService);
      case 7:
        return SettingsScreen(
          nguoiDung: widget.nguoiDung,
          authService: widget.authService,
          isDark: widget.isDark,
          onToggleTheme: widget.onToggleTheme,
          onRename: widget.authService.doiTen,
          onUserUpdated: widget.onUserUpdated,
          onSwitchAccount: widget.onSwitchAccount,
          onLogout: widget.onLogout,
        );
      default:
        return _TongQuanPage(
          nguoiDung: widget.nguoiDung,
          onChonXe: () => _chonTrang(1),
          onChonTaiXe: () => _chonTrang(2),
          onChonBaoMau: () => _chonTrang(3),
          onChonTuyen: () => _chonTrang(4),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rong = constraints.maxWidth >= 720;
        final noiDung = _trangHienTai();

        return Scaffold(
          appBar: AppBar(
            leading: rong
                ? null
                : Builder(
                    builder: (context) => IconButton(
                      key: const Key('admin-drawer-button'),
                      tooltip: 'Mở menu',
                      onPressed: () => Scaffold.of(context).openDrawer(),
                      icon: const Icon(Icons.menu),
                    ),
                  ),
            title: Text(_tieuDe[_chiSo]),
            actions: [
              IconButton(
                key: const Key('admin-notifications-button'),
                tooltip: _soThongBaoChuaDoc > 0
                    ? 'Thông báo, $_soThongBaoChuaDoc chưa đọc'
                    : 'Thông báo',
                onPressed: _moHopThu,
                icon: Badge(
                  isLabelVisible: _soThongBaoChuaDoc > 0,
                  label: Text(
                    _soThongBaoChuaDoc > 99 ? '99+' : '$_soThongBaoChuaDoc',
                  ),
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
            ],
          ),
          drawer: rong
              ? null
              : Builder(
                  builder: (drawerContext) => NavigationDrawer(
                    selectedIndex: _chiSo,
                    onDestinationSelected: (chiSo) {
                      Scaffold.of(drawerContext).closeDrawer();
                      _chonTrang(chiSo);
                    },
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset(
                                BrandAssets.logo,
                                width: 46,
                                height: 46,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'BusCare For Admin',
                                    style: Theme.of(drawerContext)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  Text(
                                    widget.nguoiDung.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(drawerContext)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(indent: 20, endIndent: 20),
                      ..._drawerDestinations,
                    ],
                  ),
                ),
          body: rong
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _chiSo,
                      onDestinationSelected: _chonTrang,
                      labelType: NavigationRailLabelType.all,
                      destinations: _railDestinations,
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: noiDung),
                  ],
                )
              : noiDung,
        );
      },
    );
  }

  static const List<NavigationRailDestination> _railDestinations = [
    NavigationRailDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: Text('Tổng quan'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.directions_bus_outlined),
      selectedIcon: Icon(Icons.directions_bus),
      label: Text('Xe'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.person_outline),
      selectedIcon: Icon(Icons.person),
      label: Text('Tài xế'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.health_and_safety_outlined),
      selectedIcon: Icon(Icons.health_and_safety),
      label: Text('Bảo mẫu'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.route_outlined),
      selectedIcon: Icon(Icons.route),
      label: Text('Tuyến'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.my_location_outlined),
      selectedIcon: Icon(Icons.my_location),
      label: Text('Giám sát'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.bar_chart_outlined),
      selectedIcon: Icon(Icons.bar_chart),
      label: Text('Báo cáo'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: Text('Cài đặt'),
    ),
  ];

  static const List<Widget> _drawerDestinations = [
    NavigationDrawerDestination(
      key: Key('nav-drawer-overview'),
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: Text('Tổng quan'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-xe'),
      icon: Icon(Icons.directions_bus_outlined),
      selectedIcon: Icon(Icons.directions_bus),
      label: Text('Xe'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-tai-xe'),
      icon: Icon(Icons.person_outline),
      selectedIcon: Icon(Icons.person),
      label: Text('Tài xế'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-bao-mau'),
      icon: Icon(Icons.health_and_safety_outlined),
      selectedIcon: Icon(Icons.health_and_safety),
      label: Text('Bảo mẫu'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-tuyen'),
      icon: Icon(Icons.route_outlined),
      selectedIcon: Icon(Icons.route),
      label: Text('Tuyến'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-giam-sat'),
      icon: Icon(Icons.my_location_outlined),
      selectedIcon: Icon(Icons.my_location),
      label: Text('Giám sát'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-bao-cao'),
      icon: Icon(Icons.bar_chart_outlined),
      selectedIcon: Icon(Icons.bar_chart),
      label: Text('Báo cáo'),
    ),
    NavigationDrawerDestination(
      key: Key('nav-drawer-settings'),
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: Text('Cài đặt'),
    ),
  ];
}

class _TongQuanPage extends StatelessWidget {
  const _TongQuanPage({
    required this.nguoiDung,
    required this.onChonXe,
    required this.onChonTaiXe,
    required this.onChonBaoMau,
    required this.onChonTuyen,
  });

  final NguoiDung nguoiDung;
  final VoidCallback onChonXe;
  final VoidCallback onChonTaiXe;
  final VoidCallback onChonBaoMau;
  final VoidCallback onChonTuyen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return BrandBackground(
      key: const Key('overview-background-art'),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, pageConstraints) {
            final compact = pageConstraints.maxWidth < 520;
            return SingleChildScrollView(
              padding: EdgeInsets.all(compact ? 20 : 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: LayoutBuilder(
                    builder: (context, contentConstraints) {
                      final cardWidth = contentConstraints.maxWidth >= 640
                          ? (contentConstraints.maxWidth - 16) / 2
                          : contentConstraints.maxWidth;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 25,
                                backgroundColor: colors.primaryContainer,
                                foregroundColor: colors.onPrimaryContainer,
                                child: Text(
                                  nguoiDung.hoTen.isEmpty
                                      ? '?'
                                      : nguoiDung.hoTen.substring(0, 1),
                                  style: theme.textTheme.titleLarge,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Xin chào,',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      nguoiDung.hoTen,
                                      key: const Key('overview-greeting'),
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.4,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Quản lý hoạt động đưa đón học sinh.',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Chip(
                                avatar: const Icon(
                                  Icons.verified_user_outlined,
                                  size: 18,
                                ),
                                label: const Text('Quản lý'),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                avatar: const Icon(
                                  Icons.mail_outline,
                                  size: 18,
                                ),
                                label: Text(nguoiDung.email),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 32),
                          Text(
                            'Truy cập nhanh',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Các tác vụ quản lý đội xe',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 16,
                            runSpacing: 16,
                            children: [
                              _TheChucNang(
                                key: const Key('overview-xe-button'),
                                width: cardWidth,
                                icon: Icons.directions_bus_outlined,
                                tieuDe: 'Xe',
                                moTa: 'Quản lý phương tiện và ngày đăng kiểm.',
                                onTap: onChonXe,
                              ),
                              _TheChucNang(
                                key: const Key('overview-tai-xe-button'),
                                width: cardWidth,
                                icon: Icons.person_outline,
                                tieuDe: 'Tài xế',
                                moTa: 'Tài khoản và giấy phép lái xe.',
                                onTap: onChonTaiXe,
                              ),
                              _TheChucNang(
                                key: const Key('overview-bao-mau-button'),
                                width: cardWidth,
                                icon: Icons.health_and_safety_outlined,
                                tieuDe: 'Bảo mẫu',
                                moTa: 'Hồ sơ và chứng chỉ chăm sóc học sinh.',
                                onTap: onChonBaoMau,
                              ),
                              _TheChucNang(
                                key: const Key('overview-tuyen-button'),
                                width: cardWidth,
                                icon: Icons.route_outlined,
                                tieuDe: 'Tuyến',
                                moTa: 'Phân công xe, tài xế và bảo mẫu.',
                                onTap: onChonTuyen,
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TheChucNang extends StatelessWidget {
  const _TheChucNang({
    super.key,
    required this.width,
    required this.icon,
    required this.tieuDe,
    required this.moTa,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final String tieuDe;
  final String moTa;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  foregroundColor: theme.colorScheme.onPrimaryContainer,
                  child: Icon(icon),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tieuDe,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(moTa, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
