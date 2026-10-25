import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/customers/domain/customer_models.dart';

Customer customer({int balance = 0, int limit = 0, bool active = true}) =>
    Customer(
      id: 1,
      name: 'أحمد',
      creditLimitPiasters: limit,
      balancePiasters: balance,
      isActive: active,
    );

void main() {
  group('Customer', () {
    test('يقرأ الصف وينظّف الحقول الفارغة', () {
      final c = Customer.fromRow({
        'id': 5,
        'name': 'منى',
        'phone': '  ',
        'address': '',
        'notes': 'جار',
        'credit_limit_piasters': 20000,
        'balance_piasters': 5000,
        'is_active': 0,
        'last_activity': '2026-01-01 10:00:00',
      });
      expect(c.id, 5);
      expect(c.name, 'منى');
      expect(c.phone, isNull);
      expect(c.address, isNull);
      expect(c.notes, 'جار');
      expect(c.hasLimit, isTrue);
      expect(c.hasDebt, isTrue);
      expect(c.hasCredit, isFalse);
      expect(c.isActive, isFalse);
    });

    test('المتاح من الحد = الحد − المديونية', () {
      expect(
        customer(balance: 3000, limit: 10000).availableCreditPiasters,
        7000,
      );
      expect(customer().availableCreditPiasters, isNull);
      expect(
        customer(balance: 12000, limit: 10000).availableCreditPiasters,
        -2000,
      );
    });

    test('فحص الحد الائتماني', () {
      final c = customer(balance: 4000, limit: 10000);
      expect(c.checkCreditLimit(6000), isNull); // بالضبط
      expect(c.checkCreditLimit(6001), contains('لا يكفي'));
      expect(customer().checkCreditLimit(999999), isNull); // بلا حد
      expect(
        customer(balance: 20000, limit: 10000).checkCreditLimit(1),
        isNotNull,
      );
      expect(c.checkCreditLimit(0), isNull);
    });
  });

  group('CustomerLedger', () {
    test('الرصيد = فواتير − مسدد − مرتجعات', () {
      final l = CustomerLedger.fromMap({
        'sales': 50000,
        'payments': 20000,
        'returns': 5000,
        'balance': 25000,
      });
      expect(l.balance, 25000);
      expect(CustomerLedger.fromMap(const {}).balance, 0);
    });
  });

  group('CustomerLedgerEntry', () {
    test('يترجم الأنواع ويحدد الاتجاه', () {
      final sale = CustomerLedgerEntry.fromRow({
        'id': 1,
        'kind': 'sale',
        'amount_piasters': 6600,
        'reference': 'INV-1',
        'created_at': '2026-01-01 10:00:00',
      });
      expect(sale.isSale, isTrue);
      expect(sale.kindLabel, 'فاتورة آجلة');
      expect(sale.amountPiasters, 6600);

      expect(
        CustomerLedgerEntry.fromRow({'kind': 'payment'}).kindLabel,
        'سداد',
      );
      expect(
        CustomerLedgerEntry.fromRow({'kind': 'return'}).kindLabel,
        'مرتجع',
      );
      expect(
        CustomerLedgerEntry.fromRow({'kind': 'adjustment'}).kindLabel,
        'تسوية',
      );
      expect(
        CustomerLedgerEntry.fromRow({
          'kind': 'other',
          'reference': ' ',
        }).reference,
        isNull,
      );
    });
  });
}
