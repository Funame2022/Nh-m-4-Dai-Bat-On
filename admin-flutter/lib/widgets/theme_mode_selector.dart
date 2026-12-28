import 'package:material_ui/material_ui.dart';

class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ThemeMode mode;
  final Future<void> Function(ThemeMode mode) onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final option in _themeOptions)
        Card(
          color: mode == option.mode
              ? Theme.of(context).colorScheme.primaryContainer
              : null,
          child: ListTile(
            key: ValueKey('theme-mode-${option.mode.name}'),
            leading: Icon(option.icon),
            title: Text(option.label),
            subtitle: Text(option.description),
            trailing: mode == option.mode
                ? Icon(
                    Icons.check_circle,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : const Icon(Icons.radio_button_unchecked),
            onTap: () => onChanged(option.mode),
          ),
        ),
    ],
  );
}

class ThemeModeSettingsScreen extends StatefulWidget {
  const ThemeModeSettingsScreen({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ThemeMode mode;
  final Future<void> Function(ThemeMode mode) onChanged;

  @override
  State<ThemeModeSettingsScreen> createState() =>
      _ThemeModeSettingsScreenState();
}

class _ThemeModeSettingsScreenState extends State<ThemeModeSettingsScreen> {
  late ThemeMode _mode = widget.mode;

  Future<void> _select(ThemeMode mode) async {
    if (_mode == mode) return;
    try {
      await widget.onChanged(mode);
      if (mounted) setState(() => _mode = mode);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'BusCare theme settings',
          context: ErrorDescription('while saving the theme preference'),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể lưu cài đặt giao diện.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Giao diện')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Chọn chế độ hiển thị',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Tự động sẽ thay đổi theo cài đặt sáng/tối của thiết bị.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          ThemeModeSelector(mode: _mode, onChanged: _select),
        ],
      ),
    ),
  );
}

class _ThemeModeOption {
  const _ThemeModeOption({
    required this.mode,
    required this.label,
    required this.description,
    required this.icon,
  });

  final ThemeMode mode;
  final String label;
  final String description;
  final IconData icon;
}

const _themeOptions = [
  _ThemeModeOption(
    mode: ThemeMode.system,
    label: 'Tự động',
    description: 'Theo chế độ sáng/tối của thiết bị',
    icon: Icons.brightness_auto_outlined,
  ),
  _ThemeModeOption(
    mode: ThemeMode.light,
    label: 'Sáng',
    description: 'Luôn dùng giao diện sáng',
    icon: Icons.light_mode_outlined,
  ),
  _ThemeModeOption(
    mode: ThemeMode.dark,
    label: 'Tối',
    description: 'Luôn dùng giao diện tối',
    icon: Icons.dark_mode_outlined,
  ),
];

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => 'Tự động',
  ThemeMode.light => 'Sáng',
  ThemeMode.dark => 'Tối',
};
