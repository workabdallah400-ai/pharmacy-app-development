import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/seed_data.dart';
import 'package:pharmacy_pos/features/inventory/domain/drug_catalog.dart';

void main() {
  late DrugCatalogIndex catalog;

  setUpAll(() {
    final file = File('assets/data/drug_catalog.json');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'ملف دليل الأدوية مفقود — شغّل tool/_gen_catalog.py',
    );
    catalog = DrugCatalogIndex.parse(file.readAsStringSync());
  });

  group('ملف الدليل', () {
    testWidgets('الأصل مُسجَّل في pubspec ويُحمَّل عبر rootBundle', (
      tester,
    ) async {
      final raw = await rootBundle.loadString('assets/data/drug_catalog.json');
      expect(
        DrugCatalogIndex.parse(raw).entries.length,
        greaterThanOrEqualTo(300),
      );
    });

    test('يحتوي على 300 صنف أو أكثر', () {
      expect(catalog.entries.length, greaterThanOrEqualTo(300));
    });

    test('كل صنف له اسم عربي وإنجليزي وتصنيف وشكل', () {
      for (final e in catalog.entries) {
        expect(e.arabicName, isNotEmpty, reason: 'اسم عربي ناقص: $e');
        expect(e.englishName, isNotEmpty, reason: 'اسم إنجليزي ناقص: $e');
        expect(e.category, isNotEmpty, reason: 'تصنيف ناقص: ${e.arabicName}');
        expect(e.form, isNotEmpty, reason: 'شكل دوائي ناقص: ${e.arabicName}');
      }
    });

    test('لا توجد أسماء مكررة (عربي أو إنجليزي)', () {
      final ar = <String>{};
      final en = <String>{};
      for (final e in catalog.entries) {
        expect(ar.add(e.arabicName), isTrue, reason: 'مكرر: ${e.arabicName}');
        expect(
          en.add(e.englishName.toLowerCase()),
          isTrue,
          reason: 'مكرر: ${e.englishName}',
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
      expect(results.first.arabicName, startsWith('بنادول'));
    });

    test('بحث إنجليزي بأي حالة أحرف', () {
      final lower = catalog.search('panadol');
      final upper = catalog.search('PANADOL');
      expect(lower, isNotEmpty);
      expect(upper.map((e) => e.arabicName), lower.map((e) => e.arabicName));
    });

    test('البحث بالمادة الفعالة', () {
      final results = catalog.search('باراسيتامول');
      expect(results, isNotEmpty);
      expect(
        results.every(
          (e) =>
              e.activeIngredient.contains('Paracetamol') ||
              e.arabicName.contains('باراسيتامول'),
        ),
        isTrue,
      );
    });

    test('تطبيع الهمزات والتاء المربوطة', () {
      expect(catalog.search('قطره'), isNotEmpty);
      expect(catalog.search('ادويه جلديه'), isNotEmpty);
    });

    test('البحث بكلمتين يطابق الاثنتين', () {
      final results = catalog.search('بنادول شراب');
      expect(results, isNotEmpty);
      for (final e in results) {
        final blob = normalizeDrugText(
          '${e.arabicName} ${e.englishName} '
          '${e.activeIngredient} ${e.category} ${e.form}',
        );
        expect(blob, contains('بنادول'));
        expect(blob, contains('شراب'));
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

    test('النتيجة الأولى هي الاسم المطابق تمامًا', () {
      final results = catalog.search('بريد فورت');
      expect(results.first.arabicName, 'بريد فورت');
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
}
