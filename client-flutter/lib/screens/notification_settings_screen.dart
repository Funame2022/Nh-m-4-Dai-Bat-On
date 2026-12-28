import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../widgets/ui_effects.dart';

/// Màn hình Cài đặt thông báo — gọi GET/PUT /api/phu-huynh/thong-bao/cai-dat
/// Trả về true qua Navigator.pop(context, true) khi lưu thành công (tiêu chí C.2.2)
class NotificationSettingsScreen extends StatefulWidget {
  final Future<void> Function() onSessionExpired;

  const NotificationSettingsScreen({super.key, required this.onSessionExpired});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _permissionEnabled = false;
  String? _error;
  Map<String, bool> _prefs = {
    'TRIP_STARTED': true,
    'BUS_NEAR_STOP': true,
    'STUDENT_BOARDED': true,
    'STUDENT_DROPPED_OFF': true,
    'TRIP_COMPLETED': true,
    'ABSENCE_APPROVED': true,
    'ABSENCE_REJECTED': true,
  };

  static const Map<String, String> _labels = {
    'TRIP_STARTED': 'Xe bắt đầu khởi hành',
    'BUS_NEAR_STOP': 'Xe sắp đến điểm đón/trả',
    'STUDENT_BOARDED': 'Con đã lên xe',
    'STUDENT_DROPPED_OFF': 'Con đã xuống xe',
    'TRIP_COMPLETED': 'Chuyến đi hoàn tất',
    'ABSENCE_APPROVED': 'Báo nghỉ được chấp nhận',
    'ABSENCE_REJECTED': 'Báo nghỉ bị từ chối',
  };

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkPermission();
  }

  Future<void> _checkPermission() async {
    final enabled = await NotificationService.instance
        .areNotificationsEnabled();
    if (!mounted) return;
    setState(() => _permissionEnabled = enabled);
  }

  Future<void> _enableNotifications() async {
    if (await NotificationService.instance.areNotificationsEnabled()) {
      await NotificationService.instance.syncDevice();
      if (!mounted) return;
      setState(() => _permissionEnabled = true);
      return;
    }
    final granted = await NotificationService.instance.requestPermission();
    if (granted) {
      await NotificationService.instance.syncDevice();
    }
    if (!mounted) return;
    setState(() => _permissionEnabled = granted);
    if (!granted) {
      await NotificationService.instance.openSettings();
    }
  }

  Future<void> _loadSettings() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getNotificationSettings();
      if (!mounted) return;
      setState(() {
        if (data.isNotEmpty) _prefs = data;
        _loading = false;
      });
    } on SessionExpiredException {
      await widget.onSessionExpired();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = appErrorDescription(e);
        _loading = false;
      });
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _saving = true);
    try {
      await ApiService.updateNotificationSettings(_prefs);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on SessionExpiredException {
      await widget.onSessionExpired();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final pushConfigured = NotificationService.instance.isConfigured;
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt thông báo')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _loadSettings,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: Icon(
                      _permissionEnabled
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_off_outlined,
                    ),
                    title: const Text('Quyền thông báo trên thiết bị'),
                    subtitle: Text(
                      _permissionEnabled
                          ? 'Đang bật băng rôn và âm thanh BusCare'
                          : isIos && !pushConfigured
                          ? 'Chưa cấu hình Firebase iOS; thông báo đẩy chưa khả dụng.'
                          : isIos
                          ? 'Đang tắt. Vào Cài đặt > Thông báo > BusCare để bật.'
                          : 'Đang tắt, ứng dụng chưa thể hiện thông báo',
                    ),
                    trailing: _permissionEnabled || (isIos && !pushConfigured)
                        ? null
                        : TextButton(
                            onPressed: _enableNotifications,
                            child: const Text('Bật'),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Tắt một loại chỉ tắt thông báo đẩy; lịch sử vẫn được lưu trong hộp thư.',
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: _prefs.entries.map((entry) {
                      return SwitchListTile(
                        title: Text(_labels[entry.key] ?? entry.key),
                        value: entry.value,
                        onChanged: (v) {
                          setState(() => _prefs[entry.key] = v);
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _saveSettings,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: const Text('Lưu cài đặt'),
                ),
              ],
            ),
    );
  }
}
