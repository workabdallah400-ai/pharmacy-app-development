// =============================================================================
//  صيدليتي — نظام إدارة الصيدليات ونقاط البيع (سطح المكتب)
//  نقطة الدخول الرئيسية للتطبيق
//  - فرض الاتجاه من اليمين لليسار (RTL) على مستوى التطبيق بالكامل
//  - تعريب كامل (ar_EG) لجميع عناصر Material
//  - الوضع الداكن الاحترافي
//  - تهيئة قاعدة بيانات SQLite المحلية (sqflite_common_ffi)
// =============================================================================

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:window_manager/window_manager.dart';

import 'app/app_shell.dart';
import 'core/database/database_helper.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode.dart';
import 'core/utils/app_logger.dart';
import 'core/utils/formatters.dart';
import 'core/utils/window_placement.dart';

/// اللغة الوحيدة المدعومة: العربية — مصر
const Locale kArabicEgypt = Locale('ar', 'EG');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ---------------------------------------------------------------------------
  // 0) سجل الأخطاء على القرص + التقاط أي خطأ غير معالَج
  // ---------------------------------------------------------------------------
  await AppLogger.init();
  FlutterError.onError = (details) {
    AppLogger.error(
      'خطأ واجهة: ${details.library ?? ''}',
      details.exception,
      details.stack,
    );
    FlutterError.presentError(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    AppLogger.error('خطأ غير معالَج', error, stack);
    return true; // تم التعامل معه — لا نُسقط التطبيق
  };

  // ---------------------------------------------------------------------------
  // 1) إعداد اللغة العربية لحزمة intl (أسماء الأيام والشهور بالعربية)
  // ---------------------------------------------------------------------------
  Intl.defaultLocale = 'ar_EG';
  await initializeDateFormatting('ar_EG');
  // intl تكتب تواريخ ar_EG بالأرقام الهندية (٠١٢) افتراضياً بينما المبالغ بالأرقام 123
  // ← نوحّد كل شيء على 123 ونترك التحويل لإعداد المستخدم (Fmt.digits)
  DateFormat.useNativeDigitsByDefaultFor('ar_EG', false);
  DateFormat.useNativeDigitsByDefaultFor('ar', false);

  // ---------------------------------------------------------------------------
  // 2) إعداد نافذة سطح المكتب
  // ---------------------------------------------------------------------------
  await windowManager.ensureInitialized();
  final placement = await WindowPlacement.load();
  final windowOptions = WindowOptions(
    title: 'صيدليتي — إدارة الصيدلية ونقاط البيع',
    size: placement?.bounds.size ?? WindowPlacement.defaultSize,
    minimumSize: WindowPlacement.minimumSize,
    center: placement == null,
    backgroundColor: AppColors.background,
    titleBarStyle: TitleBarStyle.normal,
  );
  windowManager.waitUntilReadyToShow(windowOptions, () async {
    if (placement != null) {
      await windowManager.setBounds(placement.bounds);
      if (placement.maximized) await windowManager.maximize();
    }
    // زر الإغلاق يمر عبر AppShell.onWindowClose (تأكيد السلة + إغلاق القاعدة بأمان)
    await windowManager.setPreventClose(true);
    WindowPlacement.attach();
    await windowManager.show();
    await windowManager.focus();
  });

  // ---------------------------------------------------------------------------
  // 3) فتح قاعدة البيانات مبكراً (إنشاء الجداول + البيانات الافتراضية)
  // ---------------------------------------------------------------------------
  // أي خطأ هنا (ملف من إصدار أحدث، صلاحيات، قرص ممتلئ) لا يجب أن يُسقط البرنامج
  // قبل ظهور الواجهة — AppShell يعرض رسالة الخطأ عبر databaseProvider.
  try {
    await DatabaseHelper.instance.database;

    // -------------------------------------------------------------------------
    // 4) إعدادات العرض (شكل الأرقام) + مقياس الخط + نسخة احتياطية تلقائية
    // -------------------------------------------------------------------------
    final settings = await DatabaseHelper.instance.getSettings();
    Fmt.useArabicDigits = settings['use_arabic_digits'] == '1';
    // وضع العرض (داكن/فاتح) + مقياس الخط التكيفي
    ThemeModeController.initial = ThemeModeController.parse(
      settings['theme_mode'],
    );
    UiFontScaleController.initial = settings['ui_font_scale'] ?? 'auto';
    AppColors.brightness = ThemeModeController.initial == ThemeMode.light
        ? Brightness.light
        : Brightness.dark;
    DatabaseHelper.instance.setOperationBackupEnabled(
      settings[DatabaseHelper.operationBackupSetting] == '1',
    );
    unawaited(DatabaseHelper.instance.autoBackupIfDue());
  } catch (e, st) {
    AppLogger.error('تعذر تهيئة قاعدة البيانات', e, st);
    debugPrint('❌ تعذر تهيئة قاعدة البيانات: $e\n$st');
  }

  runApp(
    // ProviderScope: الحاوية الجذرية لكل مزودات Riverpod 3
    const ProviderScope(child: PharmacyApp()),
  );
}

/// سلوك التمرير لجميع شاشات وقوائم البرنامج:
/// - شريط تمرير تفاعلي مرئي دائماً على جانب كل صفحة وقائمة
/// - إمكانية السحب بالماوس + عجلة الماوس + اختصارات لوحة المفاتيح
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.trackpad,
  };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    switch (axisDirectionToAxis(details.direction)) {
      case Axis.horizontal:
        return child;
      case Axis.vertical:
        return Scrollbar(
          controller: details.controller,
          thumbVisibility: true,
          trackVisibility: true,
          interactive: true,
          thickness: 10,
          radius: const Radius.circular(8),
          child: child,
        );
    }
  }
}

class PharmacyApp extends ConsumerWidget {
  const PharmacyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final fontScale = ref.watch(uiFontScaleProvider);
    // نضبط اللوحة النشطة قبل بناء أي واجهة تقرأ AppColors
    AppColors.brightness = mode == ThemeMode.light
        ? Brightness.light
        : Brightness.dark;

    return MaterialApp(
      title: 'صيدليتي',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),

      // ---------------- الثيم: داكن / فاتح ----------------
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,

      // ---------------- التعريب الكامل ----------------
      locale: kArabicEgypt,
      supportedLocales: const [kArabicEgypt],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      localeResolutionCallback: (_, _) => kArabicEgypt,

      // ---------------- فرض RTL ومقياس الخط التكيفي على كل الشاشات والحوارات ----------------
      builder: (context, child) {
        final media = MediaQuery.of(context);

        final TextScaler effectiveScaler;
        final factor = UiFontScaleController.parseFactor(fontScale);
        if (factor != null) {
          effectiveScaler = TextScaler.linear(factor);
        } else {
          // الوضع التلقائي: يتكيف مع تكبير ويندوز مع حماية شاشات الكاشير والمخزون
          // بحدود آمنة تمنع تداخل النصوص وانهيار التخطيط
          effectiveScaler = media.textScaler.clamp(
            minScaleFactor: 0.85,
            maxScaleFactor: 1.15,
          );
        }

        return Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: media.copyWith(textScaler: effectiveScaler),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },

      home: const AppShell(),
    );
  }
}
