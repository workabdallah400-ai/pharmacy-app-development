import 'package:flutter/material.dart';

/// لوحة ألوان كاملة لوضع عرض واحد (داكن أو فاتح).
///
/// الفكرة: كل الألوان تُقرأ من [AppColors] كـ getters، بينما القيم نفسها
/// محفوظة هنا كثوابت. هذا يسمح بتبديل الوضع لحظياً بدون إعادة بناء الكود.
class AppPalette {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceHover,
    required this.sidebar,
    required this.border,
    required this.borderSoft,
    required this.primary,
    required this.primaryDark,
    required this.primarySoft,
    required this.secondary,
    required this.secondarySoft,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.onPrimary,
    required this.categories,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceHover;
  final Color sidebar;
  final Color border;
  final Color borderSoft;

  final Color primary;
  final Color primaryDark;
  final Color primarySoft;
  final Color secondary;
  final Color secondarySoft;

  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color onPrimary;

  final List<Color> categories;

  /// الوضع الداكن (الافتراضي) — درجات أردوازية مع لمسات طبية.
  static const AppPalette dark = AppPalette(
    background: Color(0xFF0B1220),
    surface: Color(0xFF111A2B),
    surfaceAlt: Color(0xFF17233A),
    surfaceHover: Color(0xFF1D2B46),
    sidebar: Color(0xFF0E1726),
    border: Color(0xFF23324D),
    borderSoft: Color(0xFF1A2740),
    primary: Color(0xFF14B8A6),
    primaryDark: Color(0xFF0D9488),
    primarySoft: Color(0x2614B8A6),
    secondary: Color(0xFF10B981),
    secondarySoft: Color(0x2610B981),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    info: Color(0xFF38BDF8),
    textPrimary: Color(0xFFE2E8F0),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    onPrimary: Color(0xFF042F2E),
    categories: [
      Color(0xFF14B8A6),
      Color(0xFF38BDF8),
      Color(0xFFA78BFA),
      Color(0xFFF472B6),
      Color(0xFFF59E0B),
      Color(0xFF22C55E),
      Color(0xFFFB7185),
      Color(0xFF60A5FA),
      Color(0xFFFACC15),
      Color(0xFF2DD4BF),
    ],
  );

  /// الوضع الفاتح — خلفيات بيضاء وأسطح رمادية فاتحة مع نفس الهوية الطبية.
  static const AppPalette light = AppPalette(
    background: Color(0xFFF3F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEDF2F8),
    surfaceHover: Color(0xFFE1E9F2),
    sidebar: Color(0xFFFFFFFF),
    border: Color(0xFFD6E0EB),
    borderSoft: Color(0xFFE7EEF6),
    primary: Color(0xFF0D9488),
    primaryDark: Color(0xFF0F766E),
    primarySoft: Color(0x260D9488),
    secondary: Color(0xFF059669),
    secondarySoft: Color(0x26059669),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
    info: Color(0xFF0369A1),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    onPrimary: Color(0xFFFFFFFF),
    categories: [
      Color(0xFF0F766E),
      Color(0xFF0369A1),
      Color(0xFF6D28D9),
      Color(0xFFBE185D),
      Color(0xFFB45309),
      Color(0xFF15803D),
      Color(0xFFBE123C),
      Color(0xFF1D4ED8),
      Color(0xFFA16207),
      Color(0xFF0D9488),
    ],
  );
}

/// لوحة ألوان "صيدليتي" — تتغير بين الوضع الداكن والفاتح.
///
/// تُضبط [brightness] من جذر التطبيق قبل بناء الثيم، وكل الاستخدامات في
/// الشاشات تقرأ الألوان من هنا مباشرة.
abstract final class AppColors {
  /// الوضع الحالي للعرض — الافتراضي داكن.
  static Brightness brightness = Brightness.dark;

  static bool get isLight => brightness == Brightness.light;

  /// اللوحة النشطة حسب الوضع الحالي.
  static AppPalette get palette => isLight ? AppPalette.light : AppPalette.dark;

  // ---------------- الخلفيات والأسطح ----------------
  static Color get background => palette.background;
  static Color get surface => palette.surface;
  static Color get surfaceAlt => palette.surfaceAlt;
  static Color get surfaceHover => palette.surfaceHover;
  static Color get sidebar => palette.sidebar;
  static Color get border => palette.border;
  static Color get borderSoft => palette.borderSoft;

  // ---------------- الألوان الطبية الأساسية ----------------
  static Color get primary => palette.primary;
  static Color get primaryDark => palette.primaryDark;
  static Color get primarySoft => palette.primarySoft;
  static Color get secondary => palette.secondary;
  static Color get secondarySoft => palette.secondarySoft;

  // ---------------- ألوان الحالة ----------------
  static Color get success => palette.success;
  static Color get warning => palette.warning;
  static Color get danger => palette.danger;
  static Color get info => palette.info;

  // ---------------- النصوص ----------------
  static Color get textPrimary => palette.textPrimary;
  static Color get textSecondary => palette.textSecondary;
  static Color get textMuted => palette.textMuted;
  static Color get onPrimary => palette.onPrimary;

  // ---------------- ألوان التصنيفات الدوائية ----------------
  static List<Color> get categoryPalette => palette.categories;
}
