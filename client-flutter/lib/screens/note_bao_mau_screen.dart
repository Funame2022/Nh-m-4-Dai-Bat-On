import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ui_effects.dart';

/// Màn hình Nhắn tin một chiều tới bảo mẫu (ghi chú cho chuyến hôm nay) — yêu cầu Đề 7
class NoteBaoMauScreen extends StatefulWidget {
  final int hocSinhId;
  final String hoTen;
  final String? tenTuyen;

  const NoteBaoMauScreen({
    super.key,
    required this.hocSinhId,
    required this.hoTen,
    this.tenTuyen,
  });

  @override
  State<NoteBaoMauScreen> createState() => _NoteBaoMauScreenState();
}

class _NoteBaoMauScreenState extends State<NoteBaoMauScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  List<Map<String, String>> _notes = [];
  bool _loading = true;
  bool _sending = false;
  bool _refreshing = false;
  String? _loadError;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNotes();
    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _loadNotes();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _noteController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadNotes();
  }

  Future<void> _loadNotes() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final data = await ApiService.getNotesForChild(widget.hocSinhId);
      if (!mounted) return;
      setState(() {
        _notes = data;
        _loadError = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _sendNote() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);

    final text = _noteController.text.trim();
    try {
      final synced = await ApiService.addNoteForChild(
        widget.hocSinhId,
        text,
        widget.tenTuyen != null ? 'Bảo mẫu (${widget.tenTuyen})' : 'Bảo mẫu xe',
      );
      if (!mounted) return;
      _noteController.clear();
      await _loadNotes();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            synced ? 'Đã gửi ghi chú tới bảo mẫu trên hệ thống!' : 'Đã lưu trên thiết bị; ứng dụng sẽ tự gửi lại khi kết nối được khôi phục.',
          ),
          backgroundColor: AppTheme.emerald,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmDelete(int index) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa ghi chú'),
        content: const Text('Bạn có chắc muốn xóa ghi chú này không?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final removed = _notes[index];
    try {
      await ApiService.deleteNoteForChild(
        widget.hocSinhId,
        Map<String, String>.from(removed),
      );
      if (!mounted) return;
      setState(() => _notes.removeAt(index));
    } catch (error) {
      if (mounted) showAppError(context, error);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Đã xóa ghi chú'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            try {
              await ApiService.addNoteForChild(
                widget.hocSinhId,
                removed['noiDung'] ?? '',
                removed['nguoiNhan'] ?? 'Bảo mẫu',
              );
              if (mounted) _loadNotes();
            } catch (error) {
              if (mounted) showAppError(context, error);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text('Nhắn bảo mẫu · ${widget.hoTen}')),
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.chat_rounded,
                                color: AppTheme.emerald,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Ghi chú một chiều cho chuyến hôm nay',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _noteController,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              hintText: 'Ví dụ: Nhờ cô nhắc bé uống thuốc sau khi lên xe...',
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Vui lòng nhập nội dung ghi chú'
                                : null,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children:
                                [
                                  'Hôm nay bà ngoại đón ở cổng',
                                  'Nhờ cô cho bé ngồi ghế đầu',
                                  'Bé có mang theo cặp thêm',
                                ].map((sample) {
                                  return ActionChip(
                                    label: Text(
                                      sample,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onPressed: () =>
                                        _noteController.text = sample,
                                  );
                                }).toList(),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _sending ? null : _sendNote,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.emerald,
                              minimumSize: const Size(double.infinity, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: _sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded),
                            label: const Text('Gửi ghi chú cho bảo mẫu'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Ghi chú đã gửi',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
            if (_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (_loadError != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(_loadError!, textAlign: TextAlign.center),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _loadNotes,
                        child: const Text('Thử tải lại'),
                      ),
                    ],
                  ),
                ),
              )
            else if (_notes.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 40,
                  ),
                  child: Center(
                    child: Text(
                      'Chưa có ghi chú nào cho bảo mẫu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                sliver: SliverList.builder(
                  itemCount: _notes.length,
                  itemBuilder: (context, index) {
                    final note = _notes[index];
                    final isSynced = note['synced'] == 'true';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.emerald.withValues(
                            alpha: 0.14,
                          ),
                          child: const Icon(
                            Icons.chat_bubble_outline,
                            color: AppTheme.emerald,
                            size: 20,
                          ),
                        ),
                        title: Text(note['noiDung'] ?? ''),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(
                              '${note['nguoiNhan'] ?? ''} · ${_formatTime(note['thoiGian'] ?? '')}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            if (!isSynced &&
                                (note['syncError'] ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                note['syncError']!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.error,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (isSynced
                                            ? AppTheme.emerald
                                            : AppTheme.warmOrange)
                                        .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isSynced
                                    ? 'Đã đồng bộ server'
                                    : 'Đã lưu cho chuyến',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isSynced
                                      ? AppTheme.emerald
                                      : AppTheme.warmOrange,
                                ),
                              ),
                            ),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.redAccent,
                          ),
                          onPressed: () => _confirmDelete(index),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} '
          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }
}
