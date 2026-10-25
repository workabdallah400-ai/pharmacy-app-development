import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/inventory/domain/startup_alerts.dart';

void main() {
  group('ExpiringBatch', () {
    test('يقرأ الصف ويحسب القيمة والأيام والسالب للينتهي', () {
      final b = ExpiringBatch.fromRow({
        'batch_id': 7,
        'product_id': 3,
        'product_name': 'بانادول',
        'batch_number': 'B-1',
        'expiry_date': '2026-01-01',
        'quantity': 6,
        'cost_piasters': 5000,
        'per_unit': 2,
        'unit_name': 'علبة',
        'days_left': -4,
      });
      expect(b.batchId, 7);
      expect(b.productId, 3);
      expect(b.productName, 'بانادول');
      expect(b.quantity, 6);
      expect(b.perUnit, 2);
      expect(b.isExpired, isTrue);
      expect(b.valuePiasters, 15000); // 6 ÷ 2 × 5000
    });

    test('قيم افتراضية آمنة عند نقص الأعمدة أو per_unit صفري', () {
      final b = ExpiringBatch.fromRow({
        'quantity': 3,
        'per_unit': 0,
        'days_left': 0,
      });
      expect(b.batchId, 0);
      expect(b.productName, '');
      expect(b.perUnit, 1);
      expect(b.unitName, 'وحدة');
      expect(b.isExpired, isFalse);
      expect(b.valuePiasters, 0);
    });
  });

  group('LowStockItem', () {
    test('يقرأ الصف وينظف الحقول الفارغة ويحسب النسبة', () {
      final p = LowStockItem.fromRow({
        'product_id': 5,
        'product_name': 'أسبرين',
        'sellable_quantity': 3,
        'reorder_level': 12,
        'per_unit': 3,
        'unit_name': 'علبة',
        'sub_unit_name': '  شريط ',
        'nearest_expiry': '2027-05-31',
      });
      expect(p.productId, 5);
      expect(p.name, 'أسبرين');
      expect(p.perUnit, 3);
      expect(p.subUnitName, 'شريط');
      expect(p.hasSubUnit, isTrue);
      expect(p.nearestExpiry, '2027-05-31');
      expect(p.ratio, 0.25);
    });

    test('بلا وحدة صغرى أو حد إعادة طلب ← نسبة صفر ولا وحدة صغرى', () {
      final p = LowStockItem.fromRow({
        'product_id': 6,
        'product_name': 'شاش',
        'sellable_quantity': 2,
        'reorder_level': 0,
        'per_unit': 1,
        'unit_name': 'علبة',
        'sub_unit_name': '',
      });
      expect(p.hasSubUnit, isFalse);
      expect(p.subUnitName, isNull);
      expect(p.ratio, 0);
    });
  });

  group('StartupAlerts', () {
    test('fromMap يبني القوائم ويحسب الإجماليات والقيم', () {
      final alerts = StartupAlerts.fromMap({
        'expired': [
          {
            'batch_id': 1,
            'quantity': 4,
            'cost_piasters': 5000,
            'per_unit': 2,
            'days_left': -3,
          },
        ],
        'near_expiry': [
          {
            'batch_id': 2,
            'quantity': 2,
            'cost_piasters': 3000,
            'per_unit': 1,
            'days_left': 10,
          },
        ],
        'low_stock': [
          {
            'product_id': 9,
            'product_name': 'فيتامين',
            'sellable_quantity': 1,
            'reorder_level': 5,
          },
        ],
      });
      expect(alerts.expired, hasLength(1));
      expect(alerts.nearExpiry, hasLength(1));
      expect(alerts.lowStock, hasLength(1));
      expect(alerts.total, 3);
      expect(alerts.isEmpty, isFalse);
      expect(alerts.expiredValuePiasters, 10000);
      expect(alerts.nearExpiryValuePiasters, 6000);
    });

    test('خرائط ناقصة أو فارغة ← لا تنبيهات', () {
      expect(StartupAlerts.fromMap(const {}).isEmpty, isTrue);
      expect(StartupAlerts.fromMap(const {}).total, 0);
      expect(StartupAlerts.fromMap(const {}).expiredValuePiasters, 0);
    });
  });
}
