import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/utils/arabic_search.dart';

void main() {
  group('normalizeArabicText', () {
    test('يوحّد الهمزات والتاء المربوطة والياء ويحذف التشكيل', () {
      expect(normalizeArabicText('أَسْبِرِين'), 'اسبرين');
      expect(normalizeArabicText('إبرة'), 'ابره');
      expect(normalizeArabicText('آلام'), 'الام');
      expect(normalizeArabicText('مستشفى'), 'مستشفي');
      expect(normalizeArabicText('رُوشَتَّة'), 'روشته');
      expect(normalizeArabicText('بانادول ــ اكسترا'), 'بانادول اكسترا');
    });

    test('يحوّل الأرقام الهندية والفارسية إلى إنجليزية', () {
      expect(normalizeArabicText('٨١ مجم'), '81 مجم');
      expect(normalizeArabicText('۱۲۳'), '123');
    });

    test('يستبدل الترقيم بمسافات ويصغّر اللاتيني', () {
      expect(
        normalizeArabicText('  Panadol-Extra (500mg)  '),
        'panadol extra 500mg',
      );
      expect(normalizeArabicText('!!!'), '');
      expect(normalizeArabicText(''), '');
    });
  });

  group('buildProductSearchBody', () {
    test('يجمع الحقول غير الفارغة بعد التطبيع', () {
      expect(
        buildProductSearchBody(
          name: 'أوجمنتين ١ جم',
          genericName: 'Amoxicillin',
          manufacturer: 'GSK',
          barcode: '6221000000099',
        ),
        'اوجمنتين 1 جم amoxicillin gsk 6221000000099',
      );
    });

    test('يتخطى الحقول الفارغة أو null', () {
      expect(
        buildProductSearchBody(name: 'شاش', genericName: '', barcode: null),
        'شاش',
      );
    });
  });

  group('buildFtsQuery', () {
    test('يبني بادئة لكل كلمة مع AND', () {
      expect(buildFtsQuery('بانادول اكسترا'), '"بانادول"* AND "اكسترا"*');
      expect(buildFtsQuery('  أسبرين ٨١ '), '"اسبرين"* AND "81"*');
      expect(buildFtsQuery('Panadol'), '"panadol"*');
      expect(buildFtsQuery('6221000000010'), '"6221000000010"*');
    });

    test('يرفض المدخلات بلا حروف أو أرقام', () {
      expect(buildFtsQuery(''), isNull);
      expect(buildFtsQuery('   '), isNull);
      expect(buildFtsQuery('!!! ---'), isNull);
    });

    test('التطبيع يمنع رموز FTS الخاصة من إحداث خطأ', () {
      // علامات التنصيص والأقواس والعوامل تُستبدل بمسافات قبل البناء
      expect(buildFtsQuery('a" OR b*'), '"a"* AND "or"* AND "b"*');
    });
  });
}
