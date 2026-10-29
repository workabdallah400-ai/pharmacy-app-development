import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// حالة وضع العرض (داكن / فاتح).
///
/// [initial] يُضبط من `main()` بعد قراءة الإعدادات من قاعدة البيانات،
/// وبعدها يتغيّر فورًا من شاشة الإعدادات بدون إعادة تشغيل البرنامج.
class ThemeModeController extends Notifier<ThemeMode> {
  static ThemeMode initial = ThemeMode.dark;

  @override
  ThemeMode build() => initial;

  void set(ThemeMode mode) {
    initial = mode;
    state = mode;
  }

  /// يقرأ القيمة المحفوظة كنص: `light` أو `dark`.
  static ThemeMode parse(String? value) =>
      value == 'light' ? ThemeMode.light : ThemeMode.dark;

  static String encode(ThemeMode mode) =>
      mode == ThemeMode.light ? 'light' : 'dark';
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

/// حالة مقياس الخط وحجم الواجهة.
///
/// 'auto': يتكيف مع تكبير ويندوز مع حمايته بحدود آمنة (0.85 – 1.15)
/// '0.90': صغير (90%) — مضغوط ومناسب للشاشات الصغيرة
/// '1.00': افتراضي (100%) — القياسي المتوازن الموصى به
/// '1.10': كبير (110%) — وضوح وقراءة أسهل
/// '1.20': كبير جداً (120%) — أقصى تكبير مريح
class UiFontScaleController extends Notifier<String> {
  static String initial = 'auto';

  @override
  String build() => initial;

  void set(String scale) {
    initial = scale;
    state = scale;
  }

  static double? parseFactor(String? setting) {
    if (setting == null || setting == 'auto') return null;
    return double.tryParse(setting);
  }
}

final uiFontScaleProvider = NotifierProvider<UiFontScaleController, String>(
  UiFontScaleController.new,
);
