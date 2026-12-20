import 'package:flutter/material.dart';

class AppColors {
  static const obsidian = Color(0xFF0B0B0C);
  static const panel = Color(0xFF171719);
  static const card = Color(0xFF1C1C1E);
  static const sidebar = Color(0xFF111113);
  static const border = Color(0xFF333336);
  static const text = Color(0xFFF5F5F7);
  static const muted = Color(0xFFA1A1A6);
  static const cyan = Color(0xFF0A84FF);
  static const cyanSoft = Color(0xFF64B5FF);
  static const purple = Color(0xFF0A84FF);
  static const purpleSoft = Color(0xFF64B5FF);
  static const green = Color(0xFF30D158);
  static const yellow = Color(0xFFFFD60A);
  static const red = Color(0xFFFF453A);
  static const screenBackground = Color(0xFFF5F5F7);
}

/// Los valores antiguos se conservan para migrar preferencias guardadas.
enum AppThemeMode { dark, gray, light, midnight }

extension AppThemeModeLabel on AppThemeMode {
  String get label => this == AppThemeMode.light ? 'Claro' : 'Oscuro';

  String get storageKey => this == AppThemeMode.light ? 'light' : 'dark';

  static AppThemeMode fromStorageKey(String? key) {
    if (key == 'dark' || key == 'gray' || key == 'midnight') {
      return AppThemeMode.dark;
    }
    return AppThemeMode.light;
  }
}

class AppPalette {
  final AppThemeMode mode;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color accent;
  final bool isDark;

  const AppPalette({
    required this.mode,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.accent,
    required this.isDark,
  });

  factory AppPalette.of(AppThemeMode mode) {
    if (mode == AppThemeMode.light) {
      return const AppPalette(
        mode: AppThemeMode.light,
        background: Color(0xFFF5F5F7),
        surface: Colors.white,
        surfaceAlt: Color(0xFFF0F0F2),
        textPrimary: Color(0xFF1D1D1F),
        textSecondary: Color(0xFF6E6E73),
        border: Color(0xFFE5E5EA),
        accent: Color(0xFF007AFF),
        isDark: false,
      );
    }

    return AppPalette(
      mode: mode,
      background: const Color(0xFF101010),
      surface: const Color(0xFF171717),
      surfaceAlt: const Color(0xFF202020),
      textPrimary: const Color(0xFFF4F4F4),
      textSecondary: const Color(0xFFA0A0A0),
      border: const Color(0xFF343434),
      accent: const Color(0xFFF3F0E9),
      isDark: true,
    );
  }
}

ThemeData buildTheme(AppPalette palette) {
  final base = palette.isDark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);

  final textPrimary = palette.textPrimary;
  final textSecondary = palette.textSecondary;
  const radius = 14.0;

  return base.copyWith(
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    scaffoldBackgroundColor: palette.background,
    dividerTheme: DividerThemeData(
      color: palette.border,
      thickness: 0.7,
      space: 1,
    ),
    iconTheme: IconThemeData(color: textSecondary),
    primaryIconTheme: IconThemeData(color: textPrimary),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: palette.accent,
      selectionColor: palette.accent.withValues(alpha: 0.2),
      selectionHandleColor: palette.accent,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: palette.accent,
      linearTrackColor: palette.border,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: textSecondary,
      textColor: textPrimary,
      minVerticalPadding: 9,
      horizontalTitleGap: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: const Color(0xFF171717),
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
        elevation: 0,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: textPrimary,
        side: BorderSide(color: palette.border),
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.accent,
        minimumSize: const Size(44, 40),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: palette.accent,
      foregroundColor: const Color(0xFF171717),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    colorScheme: base.colorScheme.copyWith(
      primary: palette.accent,
      secondary: palette.accent,
      surface: palette.surface,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: palette.surface,
      surfaceContainerLow: palette.surfaceAlt,
      surfaceContainer: palette.surfaceAlt,
      surfaceContainerHigh: palette.surfaceAlt,
      surfaceContainerHighest: palette.surfaceAlt,
      onSurface: textPrimary,
      outline: palette.border,
      outlineVariant: palette.border,
      error: AppColors.red,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: textPrimary,
      displayColor: textPrimary,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      foregroundColor: textPrimary,
      iconTheme: IconThemeData(color: textPrimary),
      titleTextStyle: TextStyle(
        color: textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceAlt,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 13,
      ),
      hintStyle: TextStyle(color: textSecondary),
      labelStyle: TextStyle(color: textSecondary),
      floatingLabelStyle: TextStyle(color: palette.accent),
      prefixIconColor: textSecondary,
      suffixIconColor: textSecondary,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: palette.accent, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: AppColors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: AppColors.red, width: 1.2),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      modalBackgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: palette.textSecondary.withValues(alpha: 0.4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: palette.border),
      ),
      textStyle: TextStyle(color: textPrimary, fontSize: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.surfaceAlt,
      contentTextStyle: TextStyle(color: textPrimary, fontSize: 13.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    ),
  );
}

/// Tarjeta compartida de superficie plana, con borde discreto y sin efecto vidrio.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(16);

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// Paleta fija del flujo de autenticación.
class AuthColors {
  static const background = Color(0xFF000000);
  static const surface = Color(0xFF0A0A0A);
  static const card = Color(0xFF111111);
  static const border = Color(0xFF232323);
  static const borderStrong = Color(0xFF313131);
  static const text = Color(0xFFF5F5F5);
  static const muted = Color(0xFF8A8A8A);
  static const mutedSoft = Color(0xFF5C5C5C);
  static const accent = Color(0xFFFFFFFF);
  static const error = Color(0xFFFF6B6B);
  static const success = Color(0xFF4ADE80);
}
