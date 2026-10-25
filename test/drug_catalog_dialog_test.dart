import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/features/inventory/application/drug_catalog_provider.dart';
import 'package:pharmacy_pos/features/inventory/domain/drug_catalog.dart';
import 'package:pharmacy_pos/features/inventory/presentation/widgets/drug_catalog_dialog.dart';

final _index = DrugCatalogIndex.parse(
  jsonEncode([
    {
      'ar': 'بنادول',
      'en': 'Panadol',
      'category': 'مسكنات وخافض حرارة',
      'form': 'أقراص',
      'active': 'Paracetamol 500 mg',
    },
    {
      'ar': 'أوجمنتين',
      'en': 'Augmentin',
      'category': 'مضادات حيوية',
      'form': 'أقراص',
      'active': 'Amoxicillin 500 mg + Clavulanic acid 125 mg',
    },
  ]),
);

void main() {
  testWidgets('دليل الأدوية: البحث والاختيار يعيدان الصنف', (tester) async {
    DrugCatalogEntry? picked;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [drugCatalogProvider.overrideWith((ref) async => _index)],
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('ar', 'EG'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () async {
                      picked = await showDrugCatalogDialog(context);
                    },
                    child: const Text('فتح'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    expect(find.text('دليل الأدوية'), findsOneWidget);
    expect(find.text('بنادول'), findsOneWidget);
    expect(find.text('أوجمنتين'), findsOneWidget);

    // البحث بالعربي يخفي غير المطابق
    await tester.enterText(find.byType(TextField), 'بنادول');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'بنادول'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'أوجمنتين'), findsNothing);

    await tester.tap(find.widgetWithText(ListTile, 'بنادول'));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!.arabicName, 'بنادول');
    expect(picked!.genericLine, contains('Panadol'));
    expect(picked!.genericLine, contains('Paracetamol'));
    expect(picked!.summary, contains('أقراص'));
  });

  testWidgets('دليل الأدوية: فلتر التصنيف ورسالة عدم وجود نتائج', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [drugCatalogProvider.overrideWith((ref) async => _index)],
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('ar', 'EG'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => showDrugCatalogDialog(context),
                    child: const Text('فتح'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'مضادات حيوية'));
    await tester.pumpAndSettle();
    expect(find.text('أوجمنتين'), findsOneWidget);
    expect(find.text('بنادول'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('لا توجد نتائج مطابقة'), findsOneWidget);
  });
}
