import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/features/inventory/application/drug_catalog_provider.dart';
import 'package:pharmacy_pos/features/inventory/application/inventory_providers.dart';
import 'package:pharmacy_pos/features/inventory/domain/drug_catalog.dart';
import 'package:pharmacy_pos/features/inventory/domain/inventory_models.dart';
import 'package:pharmacy_pos/features/inventory/presentation/widgets/product_form_dialog.dart';

final _catalog = DrugCatalogIndex.parse(
  jsonEncode([
    {
      'ar': 'بنادول',
      'en': 'Panadol',
      'category': 'مسكنات وخافض حرارة',
      'form': 'أقراص',
      'active': 'Paracetamol 500 mg',
    },
  ]),
);

const _lookups = InventoryLookups(
  categories: [
    CategoryInfo(
      id: 7,
      name: 'مسكنات وخافض حرارة',
      colorIndex: 0,
      sortOrder: 0,
    ),
    CategoryInfo(id: 8, name: 'مضادات حيوية', colorIndex: 1, sortOrder: 1),
  ],
  units: [LookupItem(1, 'علبة'), LookupItem(2, 'شريط')],
  suppliers: [],
);

void main() {
  testWidgets('اختيار صنف من الدليل يعبّئ النموذج والتصنيف والوحدة', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inventoryLookupsProvider.overrideWith((ref) async => _lookups),
          nearExpiryDaysProvider.overrideWithValue(90),
          drugCatalogProvider.overrideWith((ref) async => _catalog),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('ar', 'EG'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => showProductFormDialog(context),
                    child: const Text('فتح النموذج'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح النموذج'));
    await tester.pumpAndSettle();

    expect(find.text('إضافة صنف جديد'), findsOneWidget);

    await tester.tap(find.text('اختيار من دليل الأدوية'));
    await tester.pumpAndSettle();

    expect(find.text('دليل الأدوية'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'بنادول'));
    await tester.pumpAndSettle();

    // الاسم التجاري والمادة الفعالة تعبّآ
    expect(find.text('بنادول'), findsOneWidget);
    expect(find.textContaining('Panadol'), findsOneWidget);
    expect(find.textContaining('Paracetamol 500 mg'), findsOneWidget);

    // التصنيف والوحدة اختيرا تلقائيًا
    final category = tester.state<FormFieldState<int?>>(
      find.byKey(const ValueKey('category-7')),
    );
    expect(category.value, 7);
    final unit = tester.state<FormFieldState<int>>(
      find.byKey(const ValueKey('unit-1')),
    );
    expect(unit.value, 1);
    expect(find.text('مسكنات وخافض حرارة'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
