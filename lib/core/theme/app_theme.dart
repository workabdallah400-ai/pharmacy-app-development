import 'package:flutter/material.dart';

import 'app_colors.dart';

/// ثيمات التطبيق (Material 3) — وضعان: داكن (افتراضي) وفاتح.
abstract final class AppTheme {
  static const String fontFamily = 'Cairo';
  static const double radius = 12;

  static final BorderRadius _br = BorderRadius.circular(radius);

  /// الوضع الداكن.
  static ThemeData get dark => _build(AppPalette.dark, Brightness.dark);

  /// الوضع الفاتح.
  static ThemeData get light => _build(AppPalette.light, Brightness.light);

  /// يبني الثيم من لوحة الألوان المطلوبة دون الاعتماد على الوضع العام.
  static ThemeData _build(AppPalette c, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: brightness == Brightness.dark
          ? c.primaryDark
          : const Color(0xFFCCFBF1),
      onPrimaryContainer: brightness == Brightness.dark
          ? Colors.white
          : const Color(0xFF134E4A),
      secondary: c.secondary,
      onSecondary: brightness == Brightness.dark ? c.onPrimary : Colors.white,
      secondaryContainer: c.secondarySoft,
      onSecondaryContainer: c.secondary,
      tertiary: c.info,
      onTertiary: brightness == Brightness.dark ? c.background : Colors.white,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      surfaceContainerLowest: c.background,
      surfaceContainerLow: c.sidebar,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.surfaceAlt,
      surfaceContainerHighest: c.surfaceHover,
      outline: c.border,
      outlineVariant: c.borderSoft,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: c.textPrimary,
      onInverseSurface: c.background,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: c.background,
      canvasColor: c.background,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    final text = base.textTheme.apply(
      bodyColor: c.textPrimary,
      displayColor: c.textPrimary,
      fontFamily: fontFamily,
    );

    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        bodySmall: text.bodySmall?.copyWith(color: c.textSecondary),
      ),

      // ---------------- البطاقات ----------------
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: _br,
          side: BorderSide(color: c.border),
        ),
      ),

      // ---------------- شريط التطبيق ----------------
      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: c.textPrimary,
        ),
      ),

      // ---------------- القائمة الجانبية ----------------
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.sidebar,
        indicatorColor: c.primarySoft,
        indicatorShape: RoundedRectangleBorder(borderRadius: _br),
        selectedIconTheme: IconThemeData(color: c.primary, size: 24),
        unselectedIconTheme: IconThemeData(color: c.textSecondary, size: 22),
        selectedLabelTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: c.primary,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: c.textSecondary,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
      ),

      // ---------------- حقول الإدخال ----------------
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceAlt,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: c.textMuted),
        labelStyle: TextStyle(color: c.textSecondary),
        floatingLabelStyle: TextStyle(color: c.primary),
        prefixIconColor: c.textSecondary,
        suffixIconColor: c.textSecondary,
        border: OutlineInputBorder(
          borderRadius: _br,
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: _br,
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: _br,
          borderSide: BorderSide(color: c.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: _br,
          borderSide: BorderSide(color: c.danger),
        ),
      ),

      // ---------------- الأزرار ----------------
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: _br),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.surfaceAlt,
          foregroundColor: c.textPrimary,
          elevation: 0,
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: _br),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textPrimary,
          side: BorderSide(color: c.border),
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: _br),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.primary),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: c.textSecondary),
      ),

      // ---------------- الجداول (المخزون / الفواتير) ----------------
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(c.surfaceAlt),
        dataRowColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.primarySoft
              : states.contains(WidgetState.hovered)
              ? c.surfaceHover
              : Colors.transparent,
        ),
        headingTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          color: c.textSecondary,
          fontSize: 13,
        ),
        dataTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: c.textPrimary,
          fontSize: 14,
        ),
        dividerThickness: 0.6,
        horizontalMargin: 16,
        columnSpacing: 24,
      ),

      // ---------------- الحوارات والقوائم ----------------
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: c.textPrimary,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceAlt,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: _br,
          side: BorderSide(color: c.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.surfaceAlt,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: c.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: _br),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.surfaceHover,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.border),
        ),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          color: c.textPrimary,
          fontSize: 12,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceAlt,
        selectedColor: c.primarySoft,
        side: BorderSide(color: c.border),
        labelStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: const WidgetStatePropertyAll(true),
        trackVisibility: const WidgetStatePropertyAll(true),
        interactive: true,
        thickness: const WidgetStatePropertyAll(10.0),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged)) return c.primary;
          if (states.contains(WidgetState.hovered)) return c.primary;
          return brightness == Brightness.dark
              ? const Color(0xFF6B7280) // رمادي واضح وسهل التمييز في الداكن
              : const Color(0xFF9CA3AF); // رمادي واضح وسهل التمييز في الفاتح
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return brightness == Brightness.dark
              ? const Color(0xFF1E2430)
              : const Color(0xFFE2E8F0);
        }),
        trackBorderColor: WidgetStateProperty.all(c.borderSoft),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    );
  }
}
