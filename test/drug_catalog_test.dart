import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/seed_data.dart';
import 'package:pharmacy_pos/features/inventory/domain/drug_catalog.dart';

void main() {
  late DrugCatalogIndex catalog;

  setUpAll(() {
    final file = File('assets/data/drug_catalog.json');
    expect(file.existsSync(), isTrue, reason: 'ملف دليل الأدوية مفقود');
    catalog = DrugCatalogIndex.parse(file.readAsStringSync());
  });

  group('ملف الدليل', () {
    testWidgets('الأصل مُسجَّل في pubspec ويُحمَّل عبر rootBundle', (
      tester,
    ) async {
      final bd = await rootBundle.load('assets/data/drug_catalog.json');
      final raw = utf8.decode(
        bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes),
      );
      expect(
        DrugCatalogIndex.parse(raw).entries.length,
        greaterThanOrEqualTo(25000),
      );
    });

    test('يحتوي على 25000 صنف أو أكثر', () {
      expect(catalog.entries.length, greaterThanOrEqualTo(25000));
    });

    test('كل صنف له اسم عربي وإنجليزي وتصنيف وشكل', () {
      for (final e in catalog.entries) {
        expect(e.arabicName, isNotEmpty, reason: 'اسم عربي ناقص: $e');
        expect(e.englishName, isNotEmpty, reason: 'اسم إنجليزي ناقص: $e');
        expect(e.category, isNotEmpty, reason: 'تصنيف ناقص: ${e.arabicName}');
        expect(e.form, isNotEmpty, reason: 'شكل دوائي ناقص: ${e.arabicName}');
      }
    });

    test('لا توجد أسماء إنجليزية مكررة وكل اسم معروض فريد', () {
      final en = <String>{};
      final display = <String>{};
      for (final e in catalog.entries) {
        expect(
          en.add(e.englishName.toLowerCase()),
          isTrue,
          reason: 'مكرر إنجليزي: ${e.englishName}',
        );
        expect(
          display.add(e.displayName.toLowerCase()),
          isTrue,
          reason: 'مكرر اسم العرض: ${e.displayName}',
        );
      }
    });

    test('كل تصنيفات الدليل موجودة في تصنيفات البرنامج', () {
      const known = SeedData.categories;
      for (final c in catalog.categories) {
        expect(known, contains(c), reason: 'تصنيف غير معروف: $c');
      }
    });
  });

  group('البحث', () {
    test('بحث عربي باسم تجاري', () {
      final results = catalog.search('بنادول');
      expect(results, isNotEmpty);
      expect(
        results.any((e) => e.displayName.toLowerCase().contains('panadol')),
        isTrue,
      );
    });

    test('بحث إنجليزي بأي حالة أحرف', () {
      final lower = catalog.search('panadol');
      final upper = catalog.search('PANADOL');
      expect(lower, isNotEmpty);
      expect(upper.map((e) => e.displayName), lower.map((e) => e.displayName));
    });

    test('البحث بالمادة الفعالة', () {
      final results = catalog.search('باراسيتامول');
      expect(results, isNotEmpty);
      expect(
        results.every(
          (e) =>
              e.activeIngredient.toLowerCase().contains('paracetamol') ||
              e.arabicName.contains('باراسيتامول') ||
              e.englishName.toLowerCase().contains('panadol'),
        ),
        isTrue,
      );
    });

    test('تطبيع الهمزات والتاء المربوطة', () {
      expect(catalog.search('قطره'), isNotEmpty);
      expect(catalog.search('ادويه'), isNotEmpty);
    });

    test('البحث بكلمتين يطابق الاثنتين', () {
      final results = catalog.search('بانادول داي');
      expect(results, isNotEmpty);
      for (final e in results) {
        final blob = normalizeDrugText(
          '${e.arabicName} ${e.englishName} '
          '${e.activeIngredient} ${e.category} ${e.form}',
        );
        expect(blob, contains('بانادول'));
        expect(blob, contains('داي'));
      }
    });

    test('فلتر التصنيف يقيّد النتائج', () {
      final results = catalog.search('', category: 'مضادات حيوية');
      expect(results, isNotEmpty);
      expect(results.every((e) => e.category == 'مضادات حيوية'), isTrue);
    });

    test('كلمة غير موجودة تُرجع قائمة فارغة', () {
      expect(catalog.search('zzzzz'), isEmpty);
    });

    test('النتيجة الأولى هي الاسم المطابق تمامًا أو الأقرب', () {
      final results = catalog.search('بريد فورت');
      expect(results, isNotEmpty);
      expect(results.first.arabicName, contains('بريد فورت'));
    });
  });

  group('normalizeDrugText', () {
    test('يوحّد الألف والتاء المربوطة والياء', () {
      expect(normalizeDrugText('أدوية'), normalizeDrugText('ادويه'));
      expect(normalizeDrugText('إبر'), normalizeDrugText('ابر'));
      expect(normalizeDrugText('آلام'), normalizeDrugText('الام'));
      expect(normalizeDrugText('مستشفى'), normalizeDrugText('مستشفي'));
    });

    test('يزيل التشكيل والتطويل', () {
      expect(normalizeDrugText('بَنَادُول'), 'بنادول');
      expect(normalizeDrugText('بنـــادول'), 'بنادول');
    });

    test('يحوّل الأرقام الهندية', () {
      expect(normalizeDrugText('١٢٣'), '123');
    });

    test('يصغّر اللاتيني ويحذف الترقيم', () {
      expect(normalizeDrugText('Panadol 500 mg'), 'panadol 500 mg');
      expect(normalizeDrugText('Cold & Flu'), 'cold flu');
    });
  });

  group('خطة إضافة الدليل إلى المخزون', () {
    const entries = [
      DrugCatalogEntry(
        arabicName: 'بنادول',
        englishName: 'Panadol',
        category: 'مسكنات وخافض حرارة',
        form: 'أقراص',
        activeIngredient: 'Paracetamol 500 mg',
      ),
      DrugCatalogEntry(
        arabicName: 'أوجمنتين',
        englishName: 'Augmentin',
        category: 'مضادات حيوية',
        form: 'أقراص',
        activeIngredient: 'Amoxicillin 500 mg + Clavulanic acid 125 mg',
      ),
      DrugCatalogEntry(
        arabicName: 'فولتارين إمولجيل',
        englishName: 'Voltaren Emulgel',
        category: 'مسكنات وخافض حرارة',
        form: 'جيل',
        activeIngredient: 'Diclofenac diethylamine 1%',
      ),
      DrugCatalogEntry(
        arabicName: 'بنادول شراب',
        englishName: 'Panadol Syrup',
        category: 'أدوية الأطفال',
        form: 'شراب',
        activeIngredient: 'Paracetamol 120 mg/5 ml',
      ),
    ];
    const categoryIds = {
      'مسكنات وخافض حرارة': 1,
      'مضادات حيوية': 2,
      'أدوية الأطفال': 3,
    };
    const unitIds = {'علبة': 10, 'أنبوب': 11, 'زجاجة': 12};

    test('يضيف الكل برصيد صفر وبأسعار صفر ويطابق التصنيف والوحدة', () {
      final plan = planCatalogImport(
        entries: entries,
        existingProductNames: const [],
        categoryIdsByName: categoryIds,
        unitIdsByName: unitIds,
      );
      expect(plan.count, 4);
      expect(plan.skippedExisting, 0);
      for (final row in plan.rows) {
        expect(row['sell_price_piasters'], 0);
        expect(row['is_active'], 1);
      }
      // العلب تباع بالشريط تلقائياً (افتراضي شريطين)
      expect(plan.rows[0]['sub_units_per_unit'], 2);
      expect(plan.rows[0]['allow_sub_unit_sale'], 1);
      expect(plan.rows[1]['sub_units_per_unit'], 2);
      expect(plan.rows[1]['allow_sub_unit_sale'], 1);
      // الوحدات الأخرى لا تباع بالشريط
      expect(plan.rows[2]['sub_units_per_unit'], 1);
      expect(plan.rows[2]['allow_sub_unit_sale'], 0);
      expect(plan.rows[3]['sub_units_per_unit'], 1);
      expect(plan.rows[3]['allow_sub_unit_sale'], 0);
      expect(plan.rows.map((r) => r['category_id']), [1, 2, 1, 3]);
      expect(plan.rows.map((r) => r['unit_id']), [10, 10, 11, 12]);
      expect(plan.rows.first['generic_name'], 'Paracetamol 500 mg');
      expect(plan.rows.first['name'], 'بنادول - Panadol');
    });

    test('يتخطى الاسم الموجود بنفس التطبيع (همزات/تاء مربوطة)', () {
      final plan = planCatalogImport(
        entries: entries,
        existingProductNames: const [
          'اوجمنتين - Augmentin',
          'فولتارين امولجيل - Voltaren Emulgel',
        ],
        categoryIdsByName: categoryIds,
        unitIdsByName: unitIds,
      );
      expect(plan.count, 2);
      expect(plan.skippedExisting, 2);
      expect(plan.rows.map((r) => r['name']), [
        'بنادول - Panadol',
        'بنادول شراب - Panadol Syrup',
      ]);
    });

    test('لا يكرر نفس الاسم داخل الدليل', () {
      final plan = planCatalogImport(
        entries: [...entries, entries.first],
        existingProductNames: const [],
        categoryIdsByName: categoryIds,
        unitIdsByName: unitIds,
      );
      expect(plan.count, 4);
    });

    test('يستخدم «علبة» عند غياب وحدة مناسبة', () {
      final plan = planCatalogImport(
        entries: const [
          DrugCatalogEntry(
            arabicName: 'صنف غريب',
            englishName: 'Odd',
            category: 'غير معروف',
            form: 'شكل غير معروف',
            activeIngredient: '',
          ),
        ],
        existingProductNames: const [],
        categoryIdsByName: categoryIds,
        unitIdsByName: const {'علبة': 10, 'فيال': 20},
      );
      expect(plan.count, 1);
      expect(plan.rows.first['unit_id'], 10);
      expect(plan.rows.first['category_id'], isNull);
    });

    test('بلا وحدات = خطة فارغة (لا يمكن الإدراج)', () {
      final plan = planCatalogImport(
        entries: entries,
        existingProductNames: const [],
        categoryIdsByName: categoryIds,
        unitIdsByName: const {},
      );
      expect(plan.isEmpty, isTrue);
    });

    test('كل أصناف الدليل الحقيقية تُخطَّى إذا كانت مضافة', () {
      final plan = planCatalogImport(
        entries: catalog.entries,
        existingProductNames: catalog.entries.map((e) => e.displayName),
        categoryIdsByName: {for (final c in catalog.categories) c: 1},
        unitIdsByName: const {'علبة': 1},
      );
      expect(plan.isEmpty, isTrue);
      expect(plan.skippedExisting, greaterThanOrEqualTo(25000));
    });
  });
}
