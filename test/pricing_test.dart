import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/utils/barcode_utils.dart';
import 'package:pharmacy_pos/features/inventory/domain/pricing_models.dart';

void main() {
  group('الباركود الداخلي', () {
    test('مشتق من معرّف الصنف وثابت الطول', () {
      expect(internalBarcodeFor(1), '29000001');
      expect(internalBarcodeFor(123), '29000123');
      expect(internalBarcodeFor(999999), '29999999');
      expect(internalBarcodeFor(42)!.length, 8);
    });

    test('يرفض المعرّفات غير الصالحة', () {
      expect(internalBarcodeFor(0), isNull);
      expect(internalBarcodeFor(-5), isNull);
      expect(internalBarcodeFor(maxInternalBarcodeProductId + 1), isNull);
    });

    test('يميّز الكود الداخلي عن باركود الشركة', () {
      expect(isInternalBarcode('29000123'), isTrue);
      expect(isInternalBarcode(' 29000001 '), isTrue);
      expect(isInternalBarcode('6221000000010'), isFalse);
      expect(isInternalBarcode('2900012'), isFalse);
      expect(isInternalBarcode('2900012A'), isFalse);
      expect(isInternalBarcode(''), isFalse);
    });
  });

  group('الهامش والتسعير', () {
    test('يحسب الهامش على التكلفة', () {
      expect(marginBasisPoints(cost: 5000, price: 7500), 5000); // +50%
      expect(marginBasisPoints(cost: 10000, price: 10000), 0);
      expect(marginBasisPoints(cost: 10000, price: 8000), -2000);
      expect(marginBasisPoints(cost: 0, price: 8000), isNull);
      expect(marginBasisPoints(cost: 5000, price: 0), isNull);
    });

    test('يحوّل الهامش إلى سعر', () {
      expect(priceForMarkup(cost: 10000, markupBp: 2000), 12000);
      expect(priceForMarkup(cost: 3333, markupBp: 5000), 5000); // 4999.5 → 5000
      expect(priceForMarkup(cost: 0, markupBp: 2000), 0);
      expect(priceForMarkup(cost: 1000, markupBp: -10000), 0);
    });

    test('تقريب الأسعار لأقرب 25 قرشًا', () {
      expect(ceilToQuarterPound(1230), 1250);
      expect(ceilToQuarterPound(1250), 1250);
      expect(ceilToQuarterPound(1201), 1225);
      expect(roundToQuarterPound(1237), 1225);
      expect(roundToQuarterPound(1245), 1250);
      expect(roundToQuarterPound(1230), 1225);
    });
  });

  group('PricingRow', () {
    test('يقرأ الصف ويحسب الحالة', () {
      final row = PricingRow.fromRow({
        'id': 7,
        'name': 'بنادول',
        'barcode': '  ',
        'category_name': 'مسكنات',
        'sell_price_piasters': 0,
        'last_cost': 4500,
        'sellable_quantity': 0,
        'reorder_level': 3,
        'is_active': 1,
      });
      expect(row.id, 7);
      expect(row.hasPrice, isFalse);
      expect(row.hasBarcode, isFalse);
      expect(row.hasCost, isTrue);
      expect(row.stockQuantity, 0);
      expect(row.reorderLevel, 3);
      expect(row.isActive, isTrue);
      expect(row.marginBp, isNull); // بلا سعر
    });

    test('الهامش يظهر عند وجود السعر', () {
      final row = PricingRow.fromRow({
        'id': 8,
        'name': 'أوجمنتين',
        'barcode': '6221000000010',
        'sell_price_piasters': 9000,
        'last_cost': 6000,
        'sellable_quantity': 12,
        'reorder_level': 5,
        'is_active': 1,
      });
      expect(row.marginBp, 5000);
      expect(row.hasBarcode, isTrue);
    });
  });

  group('PricingSummary', () {
    test('يجمع النواقص', () {
      final rows = [
        PricingRow.fromRow({
          'id': 1,
          'name': 'أ',
          'sell_price_piasters': 0,
          'last_cost': 0,
        }),
        PricingRow.fromRow({
          'id': 2,
          'name': 'ب',
          'barcode': '123',
          'sell_price_piasters': 500,
          'last_cost': 300,
        }),
      ];
      final s = PricingSummary.fromRows(rows);
      expect(s.total, 2);
      expect(s.withoutPrice, 1);
      expect(s.withoutBarcode, 1);
      expect(s.withoutCost, 1);
      expect(s.withoutStock, 2);
      expect(s.isEmpty, isFalse);
      expect(PricingSummary.fromRows(const []).isEmpty, isTrue);
    });
  });
}
