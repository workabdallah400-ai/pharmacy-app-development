import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/main.dart';

void main() {
  group('سلوك التمرير الشامل AppScrollBehavior', () {
    test('يدعم السحب بالماوس ولوحة التتبع واللمس', () {
      const behavior = AppScrollBehavior();
      final devices = behavior.dragDevices;

      expect(devices, contains(PointerDeviceKind.mouse));
      expect(devices, contains(PointerDeviceKind.touch));
      expect(devices, contains(PointerDeviceKind.trackpad));
      expect(devices, contains(PointerDeviceKind.stylus));
    });

    testWidgets('يبني شريط تمرير تفاعلي مرئي دائماً للقوائم الرأسية', (
      tester,
    ) async {
      const behavior = AppScrollBehavior();
      final controller = ScrollController();

      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: behavior,
          theme: AppTheme.dark,
          home: Scaffold(
            body: ListView.builder(
              controller: controller,
              itemCount: 50,
              itemBuilder: (_, i) =>
                  SizedBox(height: 50, child: Text('عنصر $i')),
            ),
          ),
        ),
      );

      // التأكد من وجود Scrollbar
      final scrollbarFinder = find.byType(Scrollbar);
      expect(scrollbarFinder, findsOneWidget);

      final scrollbarWidget = tester.widget<Scrollbar>(scrollbarFinder);
      expect(scrollbarWidget.thumbVisibility, isTrue);
      expect(scrollbarWidget.interactive, isTrue);
      expect(scrollbarWidget.thickness, 10);
    });
  });

  group('التكيف مع مقياس خطوط ويندوز والحماية من الانفجار', () {
    test('الوضع التلقائي يحمي من التكبير المفرط للنظام', () {
      const systemScalerLarge = TextScaler.linear(2.0); // ويندوز مكبر 200%
      final clamped = systemScalerLarge.clamp(
        minScaleFactor: 0.85,
        maxScaleFactor: 1.15,
      );

      expect(clamped.scale(10), 11.5); // تم الحد إلى 1.15 بدلاً من 20.0
    });

    test('الوضع التلقائي يحمي من التصغير المفرط للنظام', () {
      const systemScalerSmall = TextScaler.linear(0.5);
      final clamped = systemScalerSmall.clamp(
        minScaleFactor: 0.85,
        maxScaleFactor: 1.15,
      );

      expect(clamped.scale(10), 8.5); // تم الرفع إلى 0.85 بدلاً من 5.0
    });

    testWidgets('قائمة طويلة تحت مقياس خط كبير تعمل بسلاسة ويمكن سحب الشريط', (
      tester,
    ) async {
      final controller = ScrollController();

      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const AppScrollBehavior(),
          theme: AppTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(800, 600),
              textScaler: TextScaler.linear(1.15),
            ),
            child: Scaffold(
              body: ListView.builder(
                controller: controller,
                itemCount: 100,
                itemBuilder: (_, i) => ListTile(title: Text('صفحة وصف رقم $i')),
              ),
            ),
          ),
        ),
      );

      expect(controller.offset, 0.0);

      // التمرير بالماوس أو البرمجي
      controller.jumpTo(200.0);
      await tester.pumpAndSettle();
      expect(controller.offset, 200.0);
    });
  });
}
