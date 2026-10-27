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
