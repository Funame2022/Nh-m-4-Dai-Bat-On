import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';

enum AccountMenuAction { edit, toggleStatus, resetPassword, copyEmail }

class AccountActionsMenu extends StatelessWidget {
  final bool active;
  final ValueChanged<AccountMenuAction> onSelected;

  const AccountActionsMenu({
    super.key,
    required this.active,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => PopupMenuButton<AccountMenuAction>(
    tooltip: 'Thao tác tài khoản',
    onSelected: onSelected,
    itemBuilder: (context) => [
      const PopupMenuItem(
        value: AccountMenuAction.edit,
        child: _AccountMenuItem(
          icon: Icons.edit_outlined,
          label: 'Sửa thông tin',
        ),
      ),
      PopupMenuItem(
        value: AccountMenuAction.toggleStatus,
        child: _AccountMenuItem(
          icon: active ? Icons.block : Icons.lock_open,
          label: active ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
        ),
      ),
      const PopupMenuItem(
        value: AccountMenuAction.resetPassword,
        child: _AccountMenuItem(
          icon: Icons.password,
          label: 'Đặt lại mật khẩu',
        ),
      ),
      const PopupMenuItem(
        value: AccountMenuAction.copyEmail,
        child: _AccountMenuItem(
          icon: Icons.content_copy,
          label: 'Sao chép email',
        ),
      ),
    ],
  );
}

class _AccountMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;

  const _AccountMenuItem({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: 12),
      Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );
}

Future<void> toggleAccountLock({
  required BuildContext context,
  required Map<String, dynamic> account,
  required bool active,
  required String lockPath,
  required String unlockPath,
  required VoidCallback onChanged,
}) async {
  final name = textOf(account, 'ho_ten', 'tài khoản này');
  final confirmed = await confirmAction(
    context,
    title: active ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
    message: active
        ? 'Khóa tài khoản $name?'
        : 'Mở khóa tài khoản $name? Người dùng sẽ có thể đăng nhập lại.',
    confirmLabel: active ? 'Khóa' : 'Mở khóa',
  );
  if (!confirmed || !context.mounted) return;

  String path;
  String method;
  if (active) {
    path = lockPath;
    method = 'DELETE';
  } else {
    path = unlockPath;
    method = 'PATCH';
  }

  try {
    await ApiService.request(method, path);
    if (!context.mounted) return;
    showSuccess(
      context,
      active ? 'Đã khóa tài khoản.' : 'Đã mở khóa tài khoản.',
    );
    onChanged();
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

Future<void> resetAccountPassword(
  BuildContext context,
  Map<String, dynamic> account,
) async {
  final userId = intOf(account, 'nguoi_dung_id');
  if (userId == null) {
    showError(context, 'Không xác định được tài khoản cần đặt lại mật khẩu.');
    return;
  }

  final isActive = boolOf(account, 'dang_hoat_dong', true);
  final name = textOf(account, 'ho_ten', 'tài khoản này');
  final confirmed = await confirmAction(
    context,
    title: 'Đặt lại mật khẩu',
    message:
        'Tạo mật khẩu tạm cho $name (${textOf(account, 'email')})? Các phiên đăng nhập hiện tại sẽ bị thu hồi.${isActive ? '' : '\nTài khoản đang bị khóa và sẽ vẫn bị khóa.'}',
    confirmLabel: 'Tạo mật khẩu tạm',
  );
  if (!confirmed || !context.mounted) return;

  try {
    final result = await ApiService.request(
      'PATCH',
      '/api/quan-ly/tai-khoan/$userId/dat-lai-mat-khau',
    );
    if (!context.mounted) return;
    if (result is! Map<String, dynamic> ||
        result['matKhauTam'] is! String ||
        (result['matKhauTam'] as String).isEmpty) {
      showError(context, 'Máy chủ không trả về mật khẩu tạm hợp lệ.');
      return;
    }

    final password = result['matKhauTam'] as String;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mật khẩu tạm đã được tạo'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Mật khẩu này chỉ hiển thị một lần. Hãy chuyển cho người dùng qua kênh an toàn. Đóng cửa sổ này sẽ không thể xem lại.',
              ),
              const SizedBox(height: 16),
              SelectableText(
                password,
                key: const Key('temporary-password'),
                style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: password));
              if (context.mounted) {
                showSuccess(context, 'Đã sao chép mật khẩu tạm.');
              }
            },
            icon: const Icon(Icons.content_copy),
            label: const Text('Sao chép'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

Future<void> copyAccountEmail(
  BuildContext context,
  Map<String, dynamic> account,
) async {
  final email = textOf(account, 'email');
  if (email.isEmpty) {
    showError(context, 'Tài khoản chưa có email để sao chép.');
    return;
  }
  try {
    await Clipboard.setData(ClipboardData(text: email));
    if (context.mounted) showSuccess(context, 'Đã sao chép email.');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

OverlayEntry? _activeErrorEntry;
Timer? _activeErrorTimer;

void _dismissActiveError() {
  _activeErrorTimer?.cancel();
  _activeErrorTimer = null;
  final previous = _activeErrorEntry;
  if (previous != null) {
    previous.remove();
    previous.dispose();
    _activeErrorEntry = null;
  }
}

void showError(BuildContext context, Object error) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _dismissActiveError();

  final details = _errorDetails(error);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _ErrorNotice(
      title: details.title,
      message: details.message,
      metadata: const [],
      onDismiss: () {
        if (!identical(_activeErrorEntry, entry)) return;
        _dismissActiveError();
      },
    ),
  );
  _activeErrorEntry = entry;
  overlay.insert(entry);
  _activeErrorTimer = Timer(const Duration(seconds: 4), () {
    if (!identical(_activeErrorEntry, entry)) return;
    _dismissActiveError();
  });
}

({String title, String message, List<String> metadata}) _errorDetails(
  Object error,
) {
  if (error is ApiException) {
    final status = error.statusCode;
    final title = switch (error.code?.toUpperCase()) {
      'HET_THOI_GIAN' => 'Máy chủ phản hồi quá lâu',
      'KHONG_KET_NOI' => 'Không thể kết nối máy chủ',
      'PHAN_HOI_KHONG_HOP_LE' => 'Phản hồi máy chủ không hợp lệ',
      'LOI_CLIENT' => 'Không thể gửi yêu cầu',
      _ => switch (status) {
        400 => 'Dữ liệu chưa hợp lệ',
        401 => 'Phiên đăng nhập không hợp lệ',
        403 => 'Không có quyền thực hiện',
        404 => 'Không tìm thấy dữ liệu',
        409 => 'Dữ liệu đang xung đột',
        int value when value >= 500 => 'Máy chủ gặp sự cố',
        _ => 'Không thể hoàn thành thao tác',
      },
    };
    return (
      title: title,
      message: error.message.trim().isEmpty
          ? 'Đã xảy ra lỗi. Vui lòng thử lại.'
          : error.message.trim(),
      metadata: [
        if (status != null) 'HTTP $status',
        if (error.code?.trim().isNotEmpty == true)
          'Mã lỗi: ${error.code!.trim()}',
      ],
    );
  }
  final message = error.toString().trim();
  return (
    title: error is String ? 'Cần kiểm tra thông tin' : 'Đã xảy ra lỗi',
    message: message.isEmpty ? 'Vui lòng thử lại.' : message,
    metadata: error is String ? const [] : ['Loại lỗi: ${error.runtimeType}'],
  );
}

String formatErrorDetails(Object error) {
  final details = _errorDetails(error);
  return [details.message, ...details.metadata].join('\n');
}

List<String> errorMetadata(Object error) => _errorDetails(error).metadata;

class _ErrorNotice extends StatelessWidget {
  final String title;
  final String message;
  final List<String> metadata;
  final VoidCallback onDismiss;

  const _ErrorNotice({
    required this.title,
    required this.message,
    required this.metadata,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.42;
    return Positioned(
      top: 0,
      left: 12,
      right: 12,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
            child: Material(
              key: const ValueKey('app-error-notice'),
              elevation: 18,
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(16),
              child: Semantics(
                liveRegion: true,
                container: true,
                label: '$title. $message ${metadata.join('. ')}',
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: scheme.onErrorContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              message,
                              style: TextStyle(color: scheme.onErrorContainer),
                            ),
                            if (metadata.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                metadata.join(' · '),
                                style: TextStyle(
                                  color: scheme.onErrorContainer.withValues(
                                    alpha: 0.8,
                                  ),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng thông báo lỗi',
                        onPressed: onDismiss,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close, color: scheme.onErrorContainer),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void showSuccess(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: Colors.green),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Đồng ý',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

String textOf(Map<String, dynamic> map, String key, [String fallback = '']) =>
    map[key]?.toString() ?? fallback;

int? intOf(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '');
}

bool boolOf(Map<String, dynamic> map, String key, [bool fallback = false]) =>
    map[key] is bool ? map[key] as bool : fallback;

Future<void> finishRefresh(
  BuildContext context,
  Future<dynamic> request,
) async {
  try {
    await request;
  } catch (error) {
    if (context.mounted) showError(context, error);
  }
}

Widget emptyScrollableState(String message) => CustomScrollView(
  physics: const AlwaysScrollableScrollPhysics(),
  slivers: [
    SliverFillRemaining(
      hasScrollBody: false,
      child: EmptyState(message: message),
    ),
  ],
);

class EmptyState extends StatelessWidget {
  final String message;
  final IconData icon;
  const EmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 54, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

class ErrorState extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) {
    final details = _errorDetails(error);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 54, color: Colors.redAccent),
            const SizedBox(height: 10),
            Text(
              details.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            SelectableText(details.message, textAlign: TextAlign.center),
            if (details.metadata.isNotEmpty) ...[
              const SizedBox(height: 6),
              SelectableText(
                details.metadata.join(' · '),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<Map<String, dynamic>?> showFormDialog(
  BuildContext context, {
  required String title,
  required List<Widget> fields,
  required VoidCallback onSubmit,
  String submitLabel = 'Lưu',
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: fields),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: onSubmit, child: Text(submitLabel)),
      ],
    ),
  );
}
