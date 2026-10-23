import 'package:flutter/material.dart';

/// لوحة ألوان "صيدليتي" — درجات أردوازية داكنة مع لمسات طبية (تركواز وزمردي)
abstract final class AppColors {
  // ---------------- الخلفيات والأسطح ----------------
  static const Color background = Color(0xFF0B1220); // الخلفية الرئيسية
  static const Color surface = Color(0xFF111A2B); // البطاقات واللوحات
  static const Color surfaceAlt = Color(0xFF17233A); // أسطح مرتفعة / حقول
  static const Color surfaceHover = Color(0xFF1D2B46); // حالة التمرير
  static const Color sidebar = Color(0xFF0E1726); // الشريط الجانبي
  static const Color border = Color(0xFF23324D); // الحدود والفواصل
  static const Color borderSoft = Color(0xFF1A2740);

  // ---------------- الألوان الطبية الأساسية ----------------
  static const Color primary = Color(0xFF14B8A6); // تركواز طبي
  static const Color primaryDark = Color(0xFF0D9488);
  static const Color primarySoft = Color(0x2614B8A6); // 15% شفافية
  static const Color secondary = Color(0xFF10B981); // زمردي
  static const Color secondarySoft = Color(0x2610B981);

  // ---------------- ألوان الحالة ----------------
  static const Color success = Color(0xFF22C55E); // متوفر / تم البيع
  static const Color warning = Color(
    0xFFF59E0B,
  ); // قارب على الانتهاء / رصيد منخفض
  static const Color danger = Color(0xFFEF4444); // منتهي الصلاحية / نفد
  static const Color info = Color(0xFF38BDF8); // معلومات

  // ---------------- النصوص ----------------
  static const Color textPrimary = Color(0xFFE2E8F0);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color onPrimary = Color(0xFF042F2E);

  // ---------------- ألوان التصنيفات الدوائية ----------------
  static const List<Color> categoryPalette = [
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
  ];
}
