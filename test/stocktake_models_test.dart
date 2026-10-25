import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/inventory/domain/stocktake_models.dart';

StocktakeLine line({int system = 10, int perUnit = 2, String? expiry}) =>
    StocktakeLine(
      batchId: 1,
      productId: 2,
      productName: 'بانادول',
      batchNumber: 'B-1',
      systemQuantity: system,
      perUnit: perUnit,
      unitName: 'علبة',
      subUnitName: perUnit > 1 ? 'شريط' : null,
      expiryDate: expiry,
    );

void main() {
  group('StocktakeLine', () {
    test('يقرأ الصف ويحسب الوحدات', () {
      final l = StocktakeLine.fromRow({
        'batch_id': 7,
        'product_id': 3,
        'product_name': 'أسبرين',
        'generic_name': '  ',
        'batch_number': 'X-9',
        'expiry_date': '2027-05-31',
        'quantity': 9,
        'per_unit': 3,
        'unit_name': 'علبة',
        'sub_unit_name': 'شريط',
      });
      expect(l.batchId, 7);
      expect(l.productId, 3);
      expect(l.productName, 'أسبرين');
      expect(l.genericName, isNull);
      expect(l.perUnit, 3);
      expect(l.hasSubUnit, isTrue);
      expect(l.systemQuantity, 9);
    });

    test('per_unit صفر أو ناقص يُعتبر 1', () {
      final l = StocktakeLine.fromRow({
        'batch_id': 1,
        'product_id': 1,
        'product_name': 'x',
        'batch_number': 'b',
        'quantity': 4,
        'per_unit': 0,
      });
      expect(l.perUnit, 1);
      expect(l.hasSubUnit, isFalse);
    });

    test('الفرق موجب زيادة وسالب عجز', () {
      final l = line(system: 10);
      expect(l.diffOf(10), 0);
      expect(l.diffOf(12), 2);
      expect(l.diffOf(7), -3);
    });

    test('كشف التشغيلة المنتهية', () {
      expect(line(expiry: '2020-01-01').isExpired, isTrue);
      expect(
        line(
          expiry: DateTime.now()
              .add(const Duration(days: 400))
              .toIso8601String(),
        ).isExpired,
        isFalse,
      );
      expect(line().isExpired, isFalse);
    });
  });

  group('StocktakeResult', () {
    test('يقرأ النتيجة ويحدد الفراغ', () {
      final r = StocktakeResult.fromMap({
        'changed': 3,
        'increases': 1,
        'decreases': 2,
        'net_units': -5,
      });
      expect(r.changed, 3);
      expect(r.increases, 1);
      expect(r.decreases, 2);
      expect(r.netUnits, -5);
      expect(r.isEmpty, isFalse);
      expect(const StocktakeResult().isEmpty, isTrue);
    });
  });
}
