import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppTheme {
  static const Color skyBlue = Color(0xFF1F8AE0);
  static const Color tealGreen = Color(0xFF17B58C);
  static const Color limeGreen = Color(0xFF66D16F);

  static const Color emeraldDark = Color(0xFF0A7B45);
  static const Color emerald = Color(0xFF12A96B);
  static const Color emeraldLight = Color(0xFF22C574);
  static const Color warmOrange = Color(0xFFFF7A30);
  static const Color warmOrangeLight = Color(0xFFFF9B42);
  static const Color mintBg = Color(0xFFF3F8F6);
  static const Color darkBg = Color(0xFF0E1712);
  static const Color caregiverAccent = Color(0xFFB75D38);

  /// Gradient pha trộn Xanh dương -> Xanh ngọc -> Xanh lá tươi (giống ảnh mẫu)
  static const LinearGradient vinBusGradient = LinearGradient(
    colors: [skyBlue, tealGreen, limeGreen],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient emeraldGradient = LinearGradient(
    colors: [skyBlue, emerald, emeraldLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient orangeGradient = LinearGradient(
    colors: [warmOrange, warmOrangeLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static ThemeData build(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final primary = isLight ? emeraldDark : emeraldLight;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: emerald,
          brightness: brightness,
          primary: primary,
          secondary: skyBlue,
        ).copyWith(
          surface: isLight ? mintBg : darkBg,
          surfaceContainerLowest: isLight
              ? Colors.white
              : const Color(0xFF132019),
          surfaceContainerLow: isLight ? Colors.white : const Color(0xFF18281F),
          surfaceContainer: isLight
              ? const Color(0xFFEAF2EE)
              : const Color(0xFF1D3025),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLowest,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        shape: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: .5),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: isLight ? 1 : 0,
        shadowColor: Colors.black.withValues(alpha: isLight ? .05 : 0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isLight
                ? emeraldDark.withValues(alpha: 0.1)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        indicatorColor: scheme.primary.withValues(alpha: .12),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        modalBackgroundColor: scheme.surfaceContainerLowest,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isLight
                ? emeraldDark.withValues(alpha: 0.2)
                : scheme.outlineVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: .6),
        space: 1,
        thickness: 1,
      ),
    );
  }
}

class ThemePreference {
  static const key = 'theme_mode';

  static ThemeMode fromStored(String? value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static String toStored(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };

  static Future<ThemeMode> load() async {
    final prefs = await SharedPreferences.getInstance();
    return fromStored(prefs.getString(key));
  }

  static Future<void> save(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(key, toStored(mode));
    if (!saved) throw StateError('Không lưu được cài đặt giao diện.');
  }
}

class ThemeModeSelector extends StatelessWidget {
  final ThemeMode value;
  final Future<void> Function(ThemeMode mode) onChanged;

  const ThemeModeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final option in _themeOptions)
        Card(
          color: value == option.mode
              ? Theme.of(context).colorScheme.primaryContainer
              : null,
          child: ListTile(
            key: ValueKey('theme-mode-${option.mode.name}'),
            leading: Icon(option.icon),
            title: Text(option.label),
            subtitle: Text(option.description),
            trailing: value == option.mode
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
          ThemeModeSelector(value: _mode, onChanged: _select),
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
    icon: Icons.brightness_auto_rounded,
  ),
  _ThemeModeOption(
    mode: ThemeMode.light,
    label: 'Sáng',
    description: 'Luôn dùng giao diện sáng',
    icon: Icons.light_mode_rounded,
  ),
  _ThemeModeOption(
    mode: ThemeMode.dark,
    label: 'Tối',
    description: 'Luôn dùng giao diện tối',
    icon: Icons.dark_mode_rounded,
  ),
];

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => 'Tự động',
  ThemeMode.light => 'Sáng',
  ThemeMode.dark => 'Tối',
};

/// Chuyển cảnh mượt mà (Slide + Fade) giữa các màn hình
class SmoothPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  SmoothPageRoute({required this.page})
    : super(
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.06, 0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      );
}
