import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pharmacy_pos/core/database/shifts_dao.dart';
import 'package:pharmacy_pos/features/reports/domain/report_models.dart';
import 'package:pharmacy_pos/features/shifts/domain/shift_models.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar_EG');
  });

  group('buildSalesSeries', () {
    test('يملأ الأيام بدون مبيعات بالصفر ويخصم المرتجعات', () {
      final s = buildSalesSeries(
        from: DateTime(2025, 1, 1),
        to: DateTime(2025, 1, 5),
        salesRows: [
          {'day': '2025-01-02', 'invoices': 3, 'total': 15000},
          {'day': '2025-01-05', 'invoices': 1, 'total': 2000},
        ],
        refundRows: [
          {'day': '2025-01-05', 'total': 500},
        ],
      );
      expect(s, hasLength(5));
      expect(s.map((p) => p.salesPiasters).toList(), [0, 15000, 0, 0, 2000]);
      expect(s.last.netPiasters, 1500);
      expect(s[1].invoices, 3);
    });

    test('الفترات الأطول من 62 يوماً تُجمع شهرياً', () {
      final s = buildSalesSeries(
        from: DateTime(2025, 1, 1),
        to: DateTime(2025, 3, 31),
        salesRows: [
          {'day': '2025-01-10', 'invoices': 1, 'total': 1000},
          {'day': '2025-01-20', 'invoices': 2, 'total': 3000},
          {'day': '2025-03-01', 'invoices': 1, 'total': 500},
        ],
        refundRows: const [],
      );
      expect(s, hasLength(3));
      expect(s.first.salesPiasters, 4000);
      expect(s.first.invoices, 3);
      expect(s[1].salesPiasters, 0);
      expect(s.last.salesPiasters, 500);
    });
  });

  test('أسماء الساعات بنظام 12 ساعة', () {
    expect(hourLabel(0), '12 ص');
    expect(hourLabel(9), '9 ص');
    expect(hourLabel(12), '12 م');
    expect(hourLabel(21), '9 م');
    expect(
      buildHourly(const [
        {'hour': 20, 'invoices': 4, 'total': 9000},
      ]),
      hasLength(24),
    );
  });

  group('ProductPerformance', () {
    final list = ProductPerformance.merge(
      [
        {
          'product_id': 1,
          'name': 'بانادول',
          'sub_units_per_unit': 2,
          'unit_name': 'علبة',
          'sub_unit_name': 'شريط',
          'qty': 10,
          'revenue': 33000,
          'cost': 26400,
          'invoices': 4,
        },
      ],
      [
        {
          'product_id': 1,
          'name': 'بانادول',
          'sub_units_per_unit': 2,
          'unit_name': 'علبة',
          'sub_unit_name': 'شريط',
          'qty': 2,
          'refund': 6600,
          'restocked_cost': 5280,
          'damaged_qty': 0,
        },
        {
          'product_id': 2,
          'name': 'سرنجة',
          'sub_units_per_unit': 1,
          'unit_name': 'قطعة',
          'qty': 1,
          'refund': 300,
          'restocked_cost': 0,
          'damaged_qty': 1,
        },
      ],
    );

    test('صافي الإيراد والتكلفة والربح والهامش ونسبة الإرجاع', () {
      final p = list.firstWhere((x) => x.productId == 1);
      expect(p.netQty, 8);
      expect(p.netRevenuePiasters, 26400);
      expect(p.netCostPiasters, 21120);
      expect(p.profitPiasters, 5280);
      expect(p.marginBp, 2000);
      expect(p.returnRateBp, 2000);
      expect(p.formatQuantity(p.netQty), '4 علبة');
    });

    test('مرتجع تالف لصنف بيع في فترة سابقة = خسارة', () {
      final p = list.firstWhere((x) => x.productId == 2);
      expect(p.soldQty, 0);
      expect(p.damagedQty, 1);
      expect(p.profitPiasters, -300);
    });

    test('التجميع حسب التصنيف', () {
      final cats = groupByCategory(list);
      expect(cats, hasLength(1));
      expect(cats.first.name, 'بدون تصنيف');
      expect(cats.first.products, 2);
    });
  });

  test('فئات الصلاحية', () {
    expect(ExpiryBucket.of(-1), ExpiryBucket.expired);
    expect(ExpiryBucket.of(0), ExpiryBucket.within30);
    expect(ExpiryBucket.of(30), ExpiryBucket.within30);
    expect(ExpiryBucket.of(31), ExpiryBucket.within90);
    expect(ExpiryBucket.of(150), ExpiryBucket.within180);
  });

  group('الورديات', () {
    test('النقدية المتوقعة بالدرج والصافي', () {
      const t = ShiftTotals(
        openingCashPiasters: 50000,
        salesPiasters: 200000,
        cashSalesPiasters: 120000,
        cardSalesPiasters: 60000,
        refundPiasters: 8000,
        cashRefundPiasters: 5000,
        cardRefundPiasters: 3000,
        cashInPiasters: 10000,
        cashOutPiasters: 20000,
      );
      // 500 + 1200 − 50 + 100 − 200 = 1550 ج.م
      expect(t.expectedCashPiasters, 155000);
      expect(t.netSalesPiasters, 192000);
      expect(t.netCardPiasters, 57000);
    });

    test('عدّ الفئات النقدية المصرية', () {
      // 2×200 + 1×50 + 3×1 + 2×0.25 = 453.50 ج.م
      expect(denominationsTotal({20000: 2, 5000: 1, 100: 3, 25: 2}), 45350);
      expect(egyptianDenominations.first.piasters, 20000);
      expect(egyptianDenominations.last.piasters, 25);
    });

    test('وصف الفرق', () {
      expect(differenceLabelOf(0), 'مطابق');
      expect(differenceLabelOf(500), 'زيادة');
      expect(differenceLabelOf(-500), 'عجز');
    });
  });
}
