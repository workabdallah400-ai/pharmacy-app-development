import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/db_models.dart';
import 'package:pharmacy_pos/core/database/sales_dao.dart';
import 'package:pharmacy_pos/core/utils/money_math.dart';
import 'package:pharmacy_pos/features/sales/domain/sales_models.dart';

/// فاتورة تجريبية: بانادول (4 شرائط = 132 ج.م) مصروفة من تشغيلتين
/// + سرنجة (3 قطع = 9 ج.م)، وخصم فاتورة 10 ج.م
SaleDetailsRaw _raw({int returnedFirst = 0, String status = 'completed'}) => (
  sale: {
    'id': 1,
    'invoice_number': 'INV-20250115-0001',
    'created_at': '2025-01-15 10:30:00',
    'subtotal_piasters': 14100,
    'items_discount_piasters': 0,
    'discount_piasters': 1000,
    'total_piasters': 13100,
    'paid_piasters': 15000,
    'change_piasters': 1900,
    'returned_piasters': 0,
    'payment_method': 'cash',
    'status': status,
  },
  lines: [
    _line(
      id: 10,
      productId: 1,
      qty: 1,
      total: 3300,
      batch: 'PX-2402',
      returned: returnedFirst,
    ),
    _line(id: 11, productId: 1, qty: 3, total: 9900, batch: 'PX-2405'),
    _line(
      id: 12,
      productId: 2,
      qty: 3,
      total: 900,
      batch: 'SY-0001',
      perUnit: 1,
    ),
  ],
  returns: const [],
  returnItems: const [],
);

Map<String, Object?> _line({
  required int id,
  required int productId,
  required int qty,
  required int total,
  required String batch,
  int returned = 0,
  int perUnit = 2,
}) => {
  'id': id,
  'product_id': productId,
  'product_name': productId == 1 ? 'بانادول اكسترا' : 'سرنجة 5 مل',
  'batch_id': id,
  'batch_number': batch,
  'expiry_date': '2030-01-31',
  'quantity': qty,
  'unit_price_piasters': total ~/ qty,
  'discount_piasters': 0,
  'line_total_piasters': total,
  'returned_quantity': returned,
  'refunded_piasters': 0,
  'sub_units_per_unit': perUnit,
  'unit_name': perUnit > 1 ? 'علبة' : 'قطعة',
  'sub_unit_name': perUnit > 1 ? 'شريط' : null,
};

void main() {
  group('MoneyMath.refundFor (الحساب التراكمي)', () {
    test('مجموع المرتجعات الجزئية = المدفوع بالضبط', () {
      const paid = 1000; // 10 ج.م مقابل 3 وحدات (لا تقبل القسمة)
      final r1 = MoneyMath.refundFor(
        paid: paid,
        totalQty: 3,
        alreadyReturned: 0,
        quantity: 1,
      );
      final r2 = MoneyMath.refundFor(
        paid: paid,
        totalQty: 3,
        alreadyReturned: 1,
        quantity: 1,
      );
      final r3 = MoneyMath.refundFor(
        paid: paid,
        totalQty: 3,
        alreadyReturned: 2,
        quantity: 1,
      );
      expect([r1, r2, r3], [333, 333, 334]);
      expect(r1 + r2 + r3, paid);
    });

    test('إرجاع الكل دفعة واحدة = المدفوع', () {
      expect(
        MoneyMath.refundFor(
          paid: 9877,
          totalQty: 7,
          alreadyReturned: 0,
          quantity: 7,
        ),
        9877,
      );
    });

    test('لا يتجاوز الكمية المتبقية ولا يقبل قيم سالبة', () {
      expect(
        MoneyMath.refundFor(
          paid: 1000,
          totalQty: 2,
          alreadyReturned: 1,
          quantity: 5,
        ),
        500,
      );
      expect(
        MoneyMath.refundFor(
          paid: 1000,
          totalQty: 2,
          alreadyReturned: 0,
          quantity: 0,
        ),
        0,
      );
      expect(
        MoneyMath.refundFor(
          paid: 0,
          totalQty: 2,
          alreadyReturned: 0,
          quantity: 1,
        ),
        0,
      );
    });
  });

  group('SaleDetails.fromRaw', () {
    test('خصم الفاتورة يوزع على البنود ومجموع المدفوع = إجمالي الفاتورة', () {
      final sale = SaleDetails.fromRaw(_raw());
      final paid = sale.lines.map((l) => l.paidPiasters).toList();
      // 1000 قرش موزعة بنسبة 3300 : 9900 : 900
      expect(paid, [3300 - 234, 9900 - 702, 900 - 64]);
      expect(paid.reduce((a, b) => a + b), sale.totalPiasters);
    });

    test('الإيصال يجمع تشغيلات الصنف الواحد في سطر واحد', () {
      final lines = SaleDetails.fromRaw(_raw()).receiptLines;
      expect(lines, hasLength(2));
      expect(lines.first.subQuantity, 4);
      expect(lines.first.quantityLabel, '2 علبة');
      expect(lines.first.netPiasters, 13200);
    });

    test('حالة الفاتورة وإمكانية المرتجع', () {
      final clean = SaleDetails.fromRaw(_raw());
      expect(clean.state, SaleState.completed);
      expect(clean.canReturn, isTrue);
      expect(clean.paymentMethod, PaymentMethod.cash);

      final returned = SaleDetails.fromRaw(_raw(status: 'returned'));
      expect(returned.state, SaleState.returned);
      expect(returned.canReturn, isFalse);
    });

    test('المتبقي للمرتجع بعد مرتجع سابق', () {
      final sale = SaleDetails.fromRaw(_raw(returnedFirst: 1));
      expect(sale.lines.first.remainingQuantity, 0);
      expect(sale.lines.first.isFullyReturned, isTrue);
      expect(sale.lines[1].remainingQuantity, 3);
    });
  });

  group('SaleState.of', () {
    test('مكتملة / جزئي / كلي', () {
      expect(
        SaleState.of(status: 'completed', returnsCount: 0),
        SaleState.completed,
      );
      expect(
        SaleState.of(status: 'completed', returnsCount: 2),
        SaleState.partial,
      );
      expect(
        SaleState.of(status: 'returned', returnsCount: 1),
        SaleState.returned,
      );
    });
  });

  group('SalesPeriodTotals', () {
    test('الصافي والنقدية بالدرج والربح التقديري', () {
      const t = SalesPeriodTotals(
        invoices: 4,
        salesPiasters: 100000,
        cashSalesPiasters: 70000,
        refundPiasters: 10000,
        cashRefundPiasters: 6000,
        cogsPiasters: 72000,
        returnedCogsPiasters: 7000,
      );
      expect(t.netPiasters, 90000);
      expect(t.cashInDrawerPiasters, 64000);
      expect(t.averageInvoicePiasters, 25000);
      expect(t.estimatedProfitPiasters, 90000 - 65000);
    });
  });
}
