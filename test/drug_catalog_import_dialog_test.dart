import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/theme/app_theme.dart';
import 'package:pharmacy_pos/features/inventory/application/drug_catalog_provider.dart';
import 'package:pharmacy_pos/features/inventory/application/inventory_providers.dart';
import 'package:pharmacy_pos/features/inventory/domain/drug_catalog.dart';
import 'package:pharmacy_pos/features/inventory/domain/inventory_models.dart';
import 'package:pharmacy_pos/features/inventory/presentation/widgets/drug_catalog_import_dialog.dart';

final _catalog = DrugCatalogIndex.parse(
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
      'active': 'Amoxicillin + Clavulanic acid',
    },
  ]),
);

const _lookups = InventoryLookups(
  categories: [
    CategoryInfo(
      id: 1,
      name: 'مسكنات وخافض حرارة',
      colorIndex: 0,
      sortOrder: 0,
    ),
    CategoryInfo(id: 2, name: 'مضادات حيوية', colorIndex: 1, sortOrder: 1),
  ],
  units: [LookupItem(10, 'علبة')],
  suppliers: [],
);

Widget _app({required List<String> existing}) => ProviderScope(
  overrides: [
    drugCatalogProvider.overrideWith((ref) async => _catalog),
    inventoryLookupsProvider.overrideWith((ref) async => _lookups),
    allProductNamesProvider.overrideWith((ref) async => existing),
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
              onPressed: () => showDrugCatalogImportDialog(context),
              child: const Text('فتح'),
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('يعرض الخطة ويتخطى الموجود ويسمح بتصفية التصنيف', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(existing: ['بنادول']));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    expect(find.text('إضافة أصناف إلى المخزون'), findsOneWidget);
    expect(
      find.textContaining('سيُضاف 1 صنفًا — 1 موجود بالفعل'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(ListTile, 'أوجمنتين - Augmentin'),
      findsOneWidget,
    );
    expect(find.widgetWithText(ListTile, 'بنادول - Panadol'), findsNothing);
    expect(find.textContaining('إضافة 1 صنفًا'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'مضادات حيوية'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سيُضاف 1 صنفًا'), findsWidgets);
    expect(find.textContaining('موجود بالفعل'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'مسكنات وخافض حرارة'));
    await tester.pumpAndSettle();
    expect(find.text('كل أصناف هذا التصنيف مضافة بالفعل'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('حالة كل الأصناف مضافة: زر الإضافة معطّل', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(existing: ['بنادول', 'اوجمنتين']));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    expect(find.textContaining('سيُضاف 0 صنفًا'), findsOneWidget);
    expect(find.text('كل أصناف هذا التصنيف مضافة بالفعل'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
