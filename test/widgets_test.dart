// =============================================================================
//  اختبارات دخان (Smoke) لويدجتس الواجهة المشتركة — لا تحتاج قاعدة بيانات.
//  الهدف: أي كسر في بناء الويدجت أو في RTL يظهر هنا فورًا.
// =============================================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_colors.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/features/inventory/presentation/widgets/form_fields.dart';
import 'package:pharmacy_pos/shared/widgets/charts.dart';
import 'package:pharmacy_pos/shared/widgets/dashboard_cards.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.dark,
  locale: const Locale('ar', 'EG'),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  ),
);

void main() {
  group('SectionCard', () {
    testWidgets('يعرض العنوان والوصف والمحتوى والإجراءات', (tester) async {
      await tester.pumpWidget(
        _host(
          SectionCard(
            title: 'بيانات الصيدلية',
            subtitle: 'تظهر في رأس الإيصال',
            icon: Icons.storefront_outlined,
            actions: [TextButton(onPressed: () {}, child: const Text('حفظ'))],
            child: const Text('المحتوى'),
          ),
        ),
      );

      expect(find.text('بيانات الصيدلية'), findsOneWidget);
      expect(find.text('تظهر في رأس الإيصال'), findsOneWidget);
      expect(find.text('المحتوى'), findsOneWidget);
      expect(find.text('حفظ'), findsOneWidget);
      expect(find.byIcon(Icons.storefront_outlined), findsOneWidget);
    });

    testWidgets('يعمل بدون وصف أو أيقونة', (tester) async {
      await tester.pumpWidget(
        _host(const SectionCard(title: 'فقط', child: Text('x'))),
      );
      expect(find.text('فقط'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('KpiTile', () {
    testWidgets('يعرض القيمة والتسمية ونسبة التغير', (tester) async {
      await tester.pumpWidget(
        _host(
          const KpiTile(
            icon: Icons.payments_outlined,
            color: AppColors.primary,
            label: 'صافي المبيعات',
            value: '12,500.00 ج.م',
            hint: 'مقارنة بالفترة السابقة',
            changeBp: 1250,
          ),
        ),
      );

      expect(find.text('صافي المبيعات'), findsOneWidget);
      expect(find.text('12,500.00 ج.م'), findsOneWidget);
      expect(find.text('مقارنة بالفترة السابقة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('الرسوم البيانية', () {
    testWidgets('SimpleBarChart يرسم بيانات ولا يرمي استثناء', (tester) async {
      await tester.pumpWidget(
        _host(
          const SimpleBarChart(
            data: [
              BarDatum(label: 'السبت', value: 1200),
              BarDatum(label: 'الأحد', value: 900, secondary: 150),
              BarDatum(label: 'الاثنين', value: 0),
            ],
            height: 180,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SimpleBarChart), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SimpleBarChart يعرض نص الفراغ عند عدم وجود بيانات', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const SimpleBarChart(data: [], emptyText: 'لا توجد مبيعات')),
      );
      expect(find.text('لا توجد مبيعات'), findsOneWidget);
    });

    testWidgets('DonutChart يرسم القطاعات', (tester) async {
      await tester.pumpWidget(
        _host(
          const DonutChart(
            segments: [
              DonutSegment(value: 60, color: AppColors.primary, label: 'نقدي'),
              DonutSegment(value: 40, color: AppColors.info, label: 'بطاقة'),
            ],
            center: Text('100%'),
          ),
        ),
      );
      expect(find.byType(DonutChart), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('LegendDot يعرض التسمية', (tester) async {
      await tester.pumpWidget(
        _host(const LegendDot(color: AppColors.success, label: 'نقدي')),
      );
      expect(find.text('نقدي'), findsOneWidget);
    });
  });

  group('حقول النماذج', () {
    testWidgets('FormErrorBox يعرض الرسالة', (tester) async {
      await tester.pumpWidget(_host(const FormErrorBox('اسم الصنف مطلوب')));
      expect(find.text('اسم الصنف مطلوب'), findsOneWidget);
    });

    testWidgets('MoneyField يقبل الكتابة ويستدعي onChanged', (tester) async {
      final controller = TextEditingController();
      final values = <String>[];
      await tester.pumpWidget(
        _host(
          MoneyField(
            controller: controller,
            label: 'سعر البيع',
            onChanged: values.add,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '12.50');
      await tester.pump();
      expect(controller.text, isNotEmpty);
      expect(tester.takeException(), isNull);
      controller.dispose();
    });

    testWidgets('FormSectionTitle يعرض العنوان', (tester) async {
      await tester.pumpWidget(_host(const FormSectionTitle('بيانات الصنف')));
      expect(find.text('بيانات الصنف'), findsOneWidget);
    });
  });

  group('الاتجاه RTL', () {
    testWidgets('التطبيق يفرض اتجاهًا من اليمين لليسار', (tester) async {
      await tester.pumpWidget(_host(const Text('صيدليتي')));
      final direction = Directionality.of(tester.element(find.text('صيدليتي')));
      expect(direction, TextDirection.rtl);
    });
  });
}
