import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class ScheduledTimeFieldController {
  VoidCallback? _resetCallback;
  void Function(TimeOfDay?)? _setCallback;

  void reset() => _resetCallback?.call();
  void setTime(TimeOfDay? time) => _setCallback?.call(time);
  void dispose() {
    _resetCallback = null;
    _setCallback = null;
  }
}

class ScheduledTimeField extends StatefulWidget {
  const ScheduledTimeField({
    super.key,
    this.controller,
    this.initialTime,
    this.onChanged,
    this.onCompleted,
    this.enabled = true,
    this.readOnly = false,
    this.label = 'Giờ dự kiến (HH:mm)',
    this.helperText,
  });

  final ScheduledTimeFieldController? controller;
  final TimeOfDay? initialTime;
  final ValueChanged<TimeOfDay?>? onChanged;
  final ValueChanged<TimeOfDay>? onCompleted;
  final bool enabled;
  final bool readOnly;
  final String label;
  final String? helperText;

  @override
  State<ScheduledTimeField> createState() => _ScheduledTimeFieldState();
}

class _ScheduledTimeFieldState extends State<ScheduledTimeField> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  String _raw = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller?._resetCallback = _reset;
    widget.controller?._setCallback = _applyWheelSelection;
    _focus.addListener(_onFocusChanged);
    final initial = widget.initialTime;
    if (initial != null) {
      _raw =
          '${initial.hour.toString().padLeft(2, '0')}'
          '${initial.minute.toString().padLeft(2, '0')}';
      _input.text = _raw;
    }
  }

  @override
  void didUpdateWidget(covariant ScheduledTimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._resetCallback == _reset) {
        oldWidget.controller?._resetCallback = null;
      }
      if (oldWidget.controller?._setCallback == _applyWheelSelection) {
        oldWidget.controller?._setCallback = null;
      }
      widget.controller?._resetCallback = _reset;
      widget.controller?._setCallback = _applyWheelSelection;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._resetCallback == _reset) {
      widget.controller?._resetCallback = null;
    }
    if (widget.controller?._setCallback == _applyWheelSelection) {
      widget.controller?._setCallback = null;
    }
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  bool get _editable => widget.enabled && !widget.readOnly;

  void _reset() {
    _raw = '';
    _input.text = '';
    _error = null;
    if (mounted) setState(() {});
    widget.onChanged?.call(null);
  }

  void _applyWheelSelection(TimeOfDay? time) {
    if (time == null) {
      _reset();
      return;
    }
    _raw =
        '${time.hour.toString().padLeft(2, '0')}'
        '${time.minute.toString().padLeft(2, '0')}';
    _input.text = _raw;
    _error = null;
    if (mounted) setState(() {});
    widget.onChanged?.call(time);
    widget.onCompleted?.call(time);
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus && _raw.isNotEmpty && _raw.length < 4) {
      setState(() => _error = 'Nhập đủ giờ theo dạng HH:mm');
    } else if (_focus.hasFocus) {
      setState(() => _error = null);
    }
  }

  bool _hopLe(int viTri, int chuSo, {String? digits}) {
    if (viTri == 0) return chuSo <= 2;
    if (viTri == 1) {
      final prefix = digits ?? _raw;
      final h1 = int.tryParse(prefix.isEmpty ? '' : prefix[0]);
      return h1 == 2 ? chuSo <= 3 : true;
    }
    if (viTri == 2) return chuSo <= 5;
    return true;
  }

  void _onChanged(String value) {
    if (!_editable) return;
    final next = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (next.length > _raw.length) {
      var working = _raw;
      for (final char in next.substring(_raw.length).split('')) {
        if (working.length >= 4) break;
        final digit = int.parse(char);
        if (!_hopLe(working.length, digit, digits: working)) {
          _raw = working;
          _setInput(_raw);
          setState(() => _error = 'Giờ phải nằm trong khoảng 00:00–23:59');
          widget.onChanged?.call(_parsedTime);
          return;
        }
        working += char;
      }
      _raw = working;
    } else {
      _raw = next.length > 4 ? next.substring(0, 4) : next;
    }
    _setInput(_raw);
    final time = _parsedTime;
    setState(() => _error = null);
    widget.onChanged?.call(time);
    if (_raw.length == 4 && time != null) widget.onCompleted?.call(time);
  }

  void _setInput(String digits) {
    _input.value = TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }

  TimeOfDay? get _parsedTime {
    if (_raw.length != 4) return null;
    final hour = int.parse(_raw.substring(0, 2));
    final minute = int.parse(_raw.substring(2, 4));
    if (hour > 23 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  String get _display => _raw.padRight(4, '-');

  Future<void> _openWheel() async {
    if (!_editable) return;
    final current = _parsedTime ?? TimeOfDay.now();
    var hour = current.hour;
    var minute = current.minute;
    final chosen = await showModalBottomSheet<TimeOfDay>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Chọn giờ dự kiến',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 190,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: CupertinoPicker.builder(
                          scrollController: FixedExtentScrollController(
                            initialItem: current.hour,
                          ),
                          itemExtent: 40,
                          onSelectedItemChanged: (index) => hour = index,
                          itemBuilder: (context, index) => Center(
                            child: Text(index.toString().padLeft(2, '0')),
                          ),
                          childCount: 24,
                        ),
                      ),
                      const Text(':', style: TextStyle(fontSize: 24)),
                      Expanded(
                        child: CupertinoPicker.builder(
                          scrollController: FixedExtentScrollController(
                            initialItem: current.minute,
                          ),
                          itemExtent: 40,
                          onSelectedItemChanged: (index) => minute = index,
                          itemBuilder: (context, index) => Center(
                            child: Text(index.toString().padLeft(2, '0')),
                          ),
                          childCount: 60,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: const Text('Hủy'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(
                          sheetContext,
                          TimeOfDay(hour: hour, minute: minute),
                        ),
                        child: const Text('Xác nhận'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null) _applyWheelSelection(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeIndex = _focus.hasFocus ? _raw.length.clamp(0, 3) : -1;
    final slots = _display.split('');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _editable ? () => _focus.requestFocus() : null,
          borderRadius: BorderRadius.circular(14),
          child: InputDecorator(
            isEmpty: _raw.isEmpty,
            decoration: InputDecoration(
              labelText: widget.label,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              helperText: widget.helperText,
              errorText: _error,
              enabled: widget.enabled,
              suffixIcon: IconButton(
                tooltip: 'Chọn giờ',
                onPressed: _openWheel,
                icon: const Icon(Icons.schedule_rounded),
              ),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Opacity(
                  opacity: 0.01,
                  child: IgnorePointer(
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      enabled: _editable,
                      readOnly: widget.readOnly,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: 4,
                      showCursor: false,
                      enableInteractiveSelection: false,
                      style: TextStyle(
                        color: Colors.transparent,
                        fontSize: 20,
                        height: 1.2,
                        background: Paint()..color = Colors.transparent,
                      ),
                      decoration: const InputDecoration.collapsed(
                        hintText: '',
                        border: InputBorder.none,
                      ),
                      onChanged: _onChanged,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _slot(slots[0], 0, activeIndex, theme, scheme),
                      _slot(slots[1], 1, activeIndex, theme, scheme),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Text(':', style: TextStyle(fontSize: 22)),
                      ),
                      _slot(slots[2], 2, activeIndex, theme, scheme),
                      _slot(slots[3], 3, activeIndex, theme, scheme),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _slot(
    String value,
    int index,
    int activeIndex,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final active = index == activeIndex;
    final muted = value == '-';
    return Container(
      width: 24,
      height: 30,
      alignment: Alignment.center,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: active ? scheme.primary.withValues(alpha: 0.12) : null,
        border: Border(
          bottom: BorderSide(
            color: active ? scheme.primary : scheme.outlineVariant,
            width: active ? 2 : 1,
          ),
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
      child: Text(
        value,
        style: theme.textTheme.titleLarge?.copyWith(
          color: muted
              ? scheme.onSurfaceVariant.withValues(alpha: 0.55)
              : scheme.onSurface,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          height: 1.1,
        ),
      ),
    );
  }
}
