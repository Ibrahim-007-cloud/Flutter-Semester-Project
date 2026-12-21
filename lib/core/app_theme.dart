import 'package:material_ui/material_ui.dart';

/// Palette for the arcade / pixel-art fighting look.
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFF0B0A12);
  static const Color bgDeep = Color(0xFF06050B);
  static const Color panel = Color(0xFF171325);
  static const Color panelAlt = Color(0xFF221B37);
  static const Color border = Color(0xFF3D335C);
  static const Color borderBright = Color(0xFF6B5AA8);

  static const Color gold = Color(0xFFFFC857);
  static const Color ember = Color(0xFFF2A65A);
  static const Color crimson = Color(0xFFFF5A5A);
  static const Color emerald = Color(0xFF4CC9A0);
  static const Color sky = Color(0xFF6FB3FF);
  static const Color violet = Color(0xFFB388FF);

  static const Color text = Color(0xFFF4EFE6);
  static const Color muted = Color(0xFFA79EC2);

  static const Color hpGreen = Color(0xFF57D68D);
  static const Color hpAmber = Color(0xFFFFC857);
  static const Color hpRed = Color(0xFFFF5A5A);

  static const List<String> pixelFontFallback = [
    'Consolas',
    'Courier New',
    'monospace',
  ];
}

/// Builds the single dark theme used across the whole app.
ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.gold,
    onPrimary: AppColors.bg,
    secondary: AppColors.emerald,
    onSecondary: AppColors.bg,
    tertiary: AppColors.ember,
    surface: AppColors.panel,
    onSurface: AppColors.text,
    error: AppColors.crimson,
    onError: Colors.white,
    outline: AppColors.border,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.bg,
    splashColor: AppColors.gold.withValues(alpha: 0.12),
    highlightColor: Colors.transparent,
    dividerColor: AppColors.border,
    visualDensity: VisualDensity.standard,
  );

  final textTheme = base.textTheme.apply(
    bodyColor: AppColors.text,
    displayColor: AppColors.text,
    fontFamilyFallback: AppColors.pixelFontFallback,
  );

  return base.copyWith(
    textTheme: textTheme.copyWith(
      displayLarge: textTheme.displayLarge?.copyWith(
        fontWeight: FontWeight.w900,
        letterSpacing: 2.5,
        height: 1.0,
      ),
      headlineLarge: textTheme.headlineLarge?.copyWith(
        fontWeight: FontWeight.w900,
        letterSpacing: 2.0,
        height: 1.05,
      ),
      headlineMedium: textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 1.4,
        height: 1.1,
      ),
      titleLarge: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
      titleMedium: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
      bodyMedium: textTheme.bodyMedium?.copyWith(height: 1.45),
      bodySmall: textTheme.bodySmall?.copyWith(
        color: AppColors.muted,
        height: 1.4,
      ),
      labelLarge: textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.bg,
        disabledBackgroundColor: AppColors.panelAlt,
        disabledForegroundColor: AppColors.muted,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: Color(0xFFFFE3A1), width: 2),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 15,
          letterSpacing: 1.3,
          fontFamilyFallback: AppColors.pixelFontFallback,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        disabledForegroundColor: AppColors.muted,
        backgroundColor: AppColors.panelAlt,
        side: const BorderSide(color: AppColors.border, width: 2),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 14,
          letterSpacing: 1.1,
          fontFamilyFallback: AppColors.pixelFontFallback,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.gold,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.bgDeep,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: const TextStyle(color: AppColors.muted),
      hintStyle: TextStyle(color: AppColors.muted.withValues(alpha: 0.65)),
      prefixIconColor: AppColors.muted,
      suffixIconColor: AppColors.muted,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: AppColors.border, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: AppColors.border, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: AppColors.gold, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: AppColors.crimson, width: 2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: AppColors.crimson, width: 2),
      ),
      errorStyle: const TextStyle(
        color: AppColors.crimson,
        fontWeight: FontWeight.w600,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border, width: 2),
      ),
      titleTextStyle: const TextStyle(
        color: AppColors.text,
        fontSize: 20,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.2,
      ),
      contentTextStyle: const TextStyle(
        color: AppColors.muted,
        fontSize: 14,
        height: 1.45,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.panelAlt,
      contentTextStyle: const TextStyle(color: AppColors.text),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: AppColors.border, width: 2),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.gold,
      linearTrackColor: AppColors.bgDeep,
    ),
  );
}
