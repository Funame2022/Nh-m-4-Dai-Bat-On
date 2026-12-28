import 'package:material_ui/material_ui.dart';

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
