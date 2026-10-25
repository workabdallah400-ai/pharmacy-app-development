import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/inventory/domain/purchase_models.dart';

void main() {
  group('مدخلات الصلاحية', () {
    test('يقبل الأشكال الشائعة ويحوّلها لآخر يوم في الشهر', () {
      expect(parseExpiryInput('12/2027'), DateTime(2027, 12, 31));
      expect(parseExpiryInput('12-2027'), DateTime(2027, 12, 31));
      expect(parseExpiryInput('122027'), DateTime(2027, 12, 31));
      expect(parseExpiryInput('1/2027'), DateTime(2027, 1, 31));
      expect(parseExpiryInput('12/27'), DateTime(2027, 12, 31));
      expect(parseExpiryInput('02/2028'), DateTime(2028, 2, 29)); // كبيسة
      expect(parseExpiryInput('2027/05'), isNull);
    });

    test('يرفض المدخلات غير الصالحة', () {
      expect(parseExpiryInput(''), isNull);
      expect(parseExpiryInput('abc'), isNull);
      expect(parseExpiryInput('13/2027'), isNull);
      expect(parseExpiryInput('00/2027'), isNull);
      expect(parseExpiryInput('12/1999'), isNull);
      expect(parseExpiryInput('123'), isNull);
    });

    test('صيغة العرض MM/YYYY', () {
      expect(formatExpiryInput(DateTime(2027, 3, 15)), '03/2027');
      expect(formatExpiryInput(DateTime(2028, 12, 31)), '12/2028');
    });
  });

  group('قيمة بند الفاتورة', () {
    test('سعر الوحدة الكبرى × عدد الوحدات', () {
      expect(
        purchaseLineTotal(costPiasters: 5000, quantitySubUnits: 10, perUnit: 2),
        25000,
      );
      expect(
        purchaseLineTotal(costPiasters: 750, quantitySubUnits: 3, perUnit: 3),
        750,
      );
      expect(
        purchaseLineTotal(costPiasters: 1000, quantitySubUnits: 1, perUnit: 3),
        333,
      );
    });

    test('صفر عند غياب السعر أو الكمية', () {
      expect(
        purchaseLineTotal(costPiasters: 0, quantitySubUnits: 10, perUnit: 2),
        0,
      );
      expect(
        purchaseLineTotal(costPiasters: 5000, quantitySubUnits: 0, perUnit: 2),
        0,
      );
    });
  });

  group('تحقق بند الفاتورة', () {
    test('يقبل البند الصحيح', () {
      expect(
        validatePurchaseLine(
          productId: 1,
          batchNumber: 'B-1',
          expiryText: '12/2027',
          quantity: 4,
          costPiasters: 5000,
        ),
        isNull,
      );
    });

    test('يعيد رسالة عربية لكل خطأ', () {
      String? validate({
        int productId = 1,
        String batchNumber = 'B-1',
        String expiryText = '12/2027',
        int quantity = 4,
        int costPiasters = 5000,
      }) => validatePurchaseLine(
        productId: productId,
        batchNumber: batchNumber,
        expiryText: expiryText,
        quantity: quantity,
        costPiasters: costPiasters,
      );

      expect(validate(productId: 0), contains('الصنف'));
      expect(validate(batchNumber: '  '), contains('التشغيلة'));
      expect(validate(expiryText: 'xx'), contains('الصلاحية'));
      expect(validate(quantity: 0), contains('الكمية'));
      expect(validate(costPiasters: -1), contains('سعر الشراء'));
    });
  });

  group('ملخص الفاتورة وكشف الحساب', () {
    test('PurchaseInvoiceSummary يحسب المتبقي ويتعامل مع مورد فارغ', () {
      final a = PurchaseInvoiceSummary.fromRow({
        'id': 3,
        'invoice_number': 'INV-1',
        'invoice_date': '2026-01-05',
        'total_piasters': 25000,
        'paid_piasters': 10000,
        'items_count': 2,
        'supplier_name': 'شركة',
      });
      expect(a.remainingPiasters, 15000);
      expect(a.supplierName, 'شركة');

      final b = PurchaseInvoiceSummary.fromRow({
        'id': 4,
        'invoice_number': 'INV-2',
        'total_piasters': 5000,
        'paid_piasters': 5000,
      });
      expect(b.supplierName, isNull);
      expect(b.itemsCount, 0);
      expect(b.remainingPiasters, 0);
    });

    test('SupplierLedger: الرصيد = مشتريات − مدفوعات − مرتجعات', () {
      final l = SupplierLedger.fromMap({
        'purchases': 50000,
        'payments': 20000,
        'returns': 5000,
        'balance': 25000,
      });
      expect(l.balance, 25000);
      expect(SupplierLedger.fromMap(const {}).balance, 0);
    });

    test('SupplierLedgerEntry يترجم أنواع الحركات', () {
      final invoice = SupplierLedgerEntry.fromRow({
        'kind': 'invoice',
        'reference': 'INV-1',
        'occurred_at': '2026-01-05',
        'debit_piasters': 5000,
        'credit_piasters': 0,
      });
      expect(invoice.isInvoice, isTrue);
      expect(invoice.kindLabel, 'فاتورة');
      expect(invoice.debitPiasters, 5000);
      expect(invoice.creditPiasters, 0);

      expect(
        SupplierLedgerEntry.fromRow({'kind': 'payment'}).kindLabel,
        'دفعة',
      );
      expect(
        SupplierLedgerEntry.fromRow({'kind': 'return'}).kindLabel,
        'مرتجع',
      );
    });
  });
}
