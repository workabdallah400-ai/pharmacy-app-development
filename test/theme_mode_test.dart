// اختبارات وضع العرض (داكن/فاتح) ولوحة الألوان
//
// التشغيل: flutter test test/theme_mode_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_colors.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/core/theme/theme_mode.dart';

void main() {
  tearDown(() {
    AppColors.brightness = Brightness.dark;
    ThemeModeController.initial = ThemeMode.dark;
  });

  group('لوحة الألوان', () {
    test('الافتراضي داكن', () {
      expect(AppColors.brightness, Brightness.dark);
      expect(AppColors.isLight, isFalse);
      expect(AppColors.background, AppPalette.dark.background);
      expect(AppColors.textPrimary, AppPalette.dark.textPrimary);
    });

    test('الوضع الفاتح يستبدل كل الألوان الأساسية', () {
      AppColors.brightness = Brightness.light;

      expect(AppColors.isLight, isTrue);
      expect(AppColors.background, AppPalette.light.background);
      expect(AppColors.surface, AppPalette.light.surface);
      expect(AppColors.textPrimary, AppPalette.light.textPrimary);
      expect(AppColors.primary, AppPalette.light.primary);
      expect(AppColors.categoryPalette, AppPalette.light.categories);
    });

    test('الخلفية الفاتحة أفتح فعلاً من الداكنة', () {
      final dark = AppPalette.dark.background.computeLuminance();
      final light = AppPalette.light.background.computeLuminance();
      expect(light, greaterThan(dark));
    });

    test('تبديل الوضع يغيّر القيم فوراً بدون إعادة بناء', () {
      final before = AppColors.background;
      AppColors.brightness = Brightness.light;
      final after = AppColors.background;
      expect(after, isNot(before));
    });
  });

  group('ثيمات Material', () {
    test('الثيم الداكن داكن والفاتح فاتح', () {
      expect(AppTheme.dark.brightness, Brightness.dark);
      expect(AppTheme.light.brightness, Brightness.light);
    });

    test('الثيم الفاتح يستخدم ألوان اللوحة الفاتحة', () {
      expect(
        AppTheme.light.scaffoldBackgroundColor,
        AppPalette.light.background,
      );
      expect(AppTheme.light.colorScheme.surface, AppPalette.light.surface);
      expect(
        AppTheme.light.colorScheme.onSurface,
        AppPalette.light.textPrimary,
      );
    });

    test('الثيم الداكن لا يتأثر بتبديل الوضع العام', () {
      AppColors.brightness = Brightness.light;
      final dark = AppTheme.dark;
      expect(dark.scaffoldBackgroundColor, AppPalette.dark.background);
      expect(dark.colorScheme.onSurface, AppPalette.dark.textPrimary);
    });

    test('شريط التمرير مفعّل ومرئي دائماً بسُمك تفاعلي', () {
      final theme = AppTheme.dark;
      expect(theme.scrollbarTheme.thumbVisibility?.resolve({}), isTrue);
      expect(theme.scrollbarTheme.trackVisibility?.resolve({}), isTrue);
      expect(theme.scrollbarTheme.interactive, isTrue);
      expect(theme.scrollbarTheme.thickness?.resolve({}), 10.0);
    });
  });

  group('حالة وضع العرض', () {
    test('parse/encode', () {
      expect(ThemeModeController.parse('light'), ThemeMode.light);
      expect(ThemeModeController.parse('dark'), ThemeMode.dark);
      expect(ThemeModeController.parse(null), ThemeMode.dark);
      expect(ThemeModeController.parse(''), ThemeMode.dark);
      expect(ThemeModeController.encode(ThemeMode.light), 'light');
      expect(ThemeModeController.encode(ThemeMode.dark), 'dark');
    });
  });

  group('مقياس الخط وحجم الواجهة التكيفي', () {
    test('تحليل المعاملات parseFactor', () {
      expect(UiFontScaleController.parseFactor('auto'), isNull);
      expect(UiFontScaleController.parseFactor(null), isNull);
      expect(UiFontScaleController.parseFactor('0.90'), 0.90);
      expect(UiFontScaleController.parseFactor('1.00'), 1.00);
      expect(UiFontScaleController.parseFactor('1.10'), 1.10);
      expect(UiFontScaleController.parseFactor('1.20'), 1.20);
    });

    test('تغيير الحالة المباشر عبر UiFontScaleController', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(uiFontScaleProvider), 'auto');
      container.read(uiFontScaleProvider.notifier).set('1.10');
      expect(container.read(uiFontScaleProvider), '1.10');
    });
  });
}
