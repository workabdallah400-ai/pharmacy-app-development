import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/reports/domain/report_models.dart';
import 'package:pharmacy_pos/features/reports/domain/tax_report.dart';

void main() {
  group('TaxBreakdown — الأسعار تشمل الضريبة', () {
    test('14% على 1140 قرشًا = 140 قرشًا ضريبة', () {
      final t = TaxBreakdown.compute(
        netSalesPiasters: 1140,
        rateBp: 1400,
        inclusive: true,
      );
      expect(t.taxPiasters, 140);
      expect(t.beforeTaxPiasters, 1000);
      expect(t.totalWithTaxPiasters, 1140);
      expect(t.netSalesPiasters, 1140);
    });

    test('النسبة الفعلية تعود إلى 14% تقريبًا', () {
      final t = TaxBreakdown.compute(
        netSalesPiasters: 11400,
        rateBp: 1400,
        inclusive: true,
      );
      expect(t.taxPiasters, 1400);
      expect(t.beforeTaxPiasters, 10000);
      expect(t.effectiveRateBp, 1400);
    });

    test('الإجمالي = الوعاء + الضريبة دائمًا', () {
      for (final net in [1, 7, 999, 12345, 1000003]) {
        final t = TaxBreakdown.compute(
          netSalesPiasters: net,
          rateBp: 1400,
          inclusive: true,
        );
        expect(
          t.beforeTaxPiasters + t.taxPiasters,
          t.netSalesPiasters,
          reason: 'net=$net',
        );
      }
    });
  });

  group('TaxBreakdown — الأسعار بدون ضريبة', () {
    test('14% على 1000 = 140 والفرق يُضاف', () {
      final t = TaxBreakdown.compute(
        netSalesPiasters: 1000,
        rateBp: 1400,
        inclusive: false,
      );
      expect(t.taxPiasters, 140);
      expect(t.beforeTaxPiasters, 1000);
      expect(t.totalWithTaxPiasters, 1140);
    });

    test('الإجمالي = الوعاء + الضريبة', () {
      for (final net in [1, 33, 2500, 987654]) {
        final t = TaxBreakdown.compute(
          netSalesPiasters: net,
          rateBp: 1400,
          inclusive: false,
        );
        expect(t.beforeTaxPiasters + t.taxPiasters, t.totalWithTaxPiasters);
      }
    });
  });

  group('TaxBreakdown — الحالات الحدّية', () {
    test('نسبة صفر = لا ضريبة', () {
      final t = TaxBreakdown.compute(
        netSalesPiasters: 5000,
        rateBp: 0,
        inclusive: true,
      );
      expect(t.taxPiasters, 0);
      expect(t.beforeTaxPiasters, 5000);
    });

    test('صافي صفر أو سالب يُعامل كصفر', () {
      for (final net in [0, -1500]) {
        final t = TaxBreakdown.compute(
          netSalesPiasters: net,
          rateBp: 1400,
          inclusive: false,
        );
        expect(t.taxPiasters, 0);
        expect(t.beforeTaxPiasters, 0);
      }
    });

    test('الجمع يراكم كل الحقول', () {
      final a = TaxBreakdown.compute(
        netSalesPiasters: 1000,
        rateBp: 1400,
        inclusive: true,
      );
      final b = TaxBreakdown.compute(
        netSalesPiasters: 2000,
        rateBp: 1400,
        inclusive: true,
      );
      final sum = a + b;
      expect(sum.netSalesPiasters, 3000);
      expect(sum.taxPiasters, a.taxPiasters + b.taxPiasters);
      expect(sum.beforeTaxPiasters, a.beforeTaxPiasters + b.beforeTaxPiasters);
    });
  });

  group('monthlyTaxReport', () {
    test('يجمع الأيام في شهر واحد', () {
      final points = [
        SeriesPoint(
          start: DateTime(2026, 3, 1),
          label: '1',
          tooltipLabel: '1',
          salesPiasters: 1000,
        ),
        SeriesPoint(
          start: DateTime(2026, 3, 15),
          label: '15',
          tooltipLabel: '15',
          salesPiasters: 2000,
        ),
      ];
      final months = monthlyTaxReport(
        points: points,
        rateBp: 1400,
        inclusive: true,
      );
      expect(months, hasLength(1));
      expect(months.first.breakdown.netSalesPiasters, 3000);
    });

    test('يفصل الأشهر ويرتبها تصاعديًا ويخصم المرتجعات', () {
      final points = [
        SeriesPoint(
          start: DateTime(2026, 1, 5),
          label: '5',
          tooltipLabel: '5',
          salesPiasters: 5000,
        ),
        SeriesPoint(
          start: DateTime(2026, 2, 5),
          label: '5',
          tooltipLabel: '5',
          salesPiasters: 3000,
        ),
        SeriesPoint(
          start: DateTime(2026, 2, 20),
          label: '20',
          tooltipLabel: '20',
          refundPiasters: 1000,
        ),
      ];
      final months = monthlyTaxReport(
        points: points,
        rateBp: 1400,
        inclusive: true,
      );
      expect(months, hasLength(2));
      expect(months[0].month, DateTime(2026, 1));
      expect(months[0].breakdown.netSalesPiasters, 5000);
      expect(months[1].month, DateTime(2026, 2));
      expect(months[1].breakdown.netSalesPiasters, 2000);
    });

    test('قائمة فارغة = لا أشهر', () {
      expect(
        monthlyTaxReport(points: const [], rateBp: 1400, inclusive: true),
        isEmpty,
      );
    });
  });
}
