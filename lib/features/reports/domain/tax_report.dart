// =============================================================================
//  حسابات التقرير الضريبي (VAT) — دوال نقية قابلة للاختبار بلا Flutter.
//  كل المبالغ بالقرش. النسبة مخزنة بنقاط الأساس (basis points):
//  14% = 1400 نقطة أساس.
// =============================================================================

import 'report_models.dart' show SeriesPoint;

/// تفصيل ضريبي لمبلغ واحد.
class TaxBreakdown {
  const TaxBreakdown({
    required this.netSalesPiasters,
    required this.rateBp,
    required this.inclusive,
    required this.taxPiasters,
    required this.beforeTaxPiasters,
    required this.totalWithTaxPiasters,
  });

  /// الضريبة صفر (لا نسبة أو لا مبيعات).
  static const empty = TaxBreakdown(
    netSalesPiasters: 0,
    rateBp: 0,
    inclusive: true,
    taxPiasters: 0,
    beforeTaxPiasters: 0,
    totalWithTaxPiasters: 0,
  );

  /// يحسب الضريبة على [netSalesPiasters] (بعد خصم المرتجعات).
  ///
  /// - [inclusive] = الأسعار المعروضة **تشمل** الضريبة (الشائع في التجزئة):
  ///   الضريبة = صافي ÷ (1 + النسبة) × النسبة
  /// - [inclusive] = false: الأسعار **بدون** ضريبة، والضريبة تُضاف فوقها.
  factory TaxBreakdown.compute({
    required int netSalesPiasters,
    required int rateBp,
    required bool inclusive,
  }) {
    if (netSalesPiasters <= 0 || rateBp <= 0) {
      return TaxBreakdown(
        netSalesPiasters: netSalesPiasters < 0 ? 0 : netSalesPiasters,
        rateBp: rateBp,
        inclusive: inclusive,
        taxPiasters: 0,
        beforeTaxPiasters: netSalesPiasters < 0 ? 0 : netSalesPiasters,
        totalWithTaxPiasters: netSalesPiasters < 0 ? 0 : netSalesPiasters,
      );
    }
    final ratio = rateBp / 10000;
    if (inclusive) {
      final tax = (netSalesPiasters * ratio / (1 + ratio)).round();
      return TaxBreakdown(
        netSalesPiasters: netSalesPiasters,
        rateBp: rateBp,
        inclusive: true,
        taxPiasters: tax,
        beforeTaxPiasters: netSalesPiasters - tax,
        totalWithTaxPiasters: netSalesPiasters,
      );
    }
    final tax = (netSalesPiasters * ratio).round();
    return TaxBreakdown(
      netSalesPiasters: netSalesPiasters,
      rateBp: rateBp,
      inclusive: false,
      taxPiasters: tax,
      beforeTaxPiasters: netSalesPiasters,
      totalWithTaxPiasters: netSalesPiasters + tax,
    );
  }

  /// صافي المبيعات بعد المرتجعات (كما هو مسجل في الفواتير).
  final int netSalesPiasters;
  final int rateBp;
  final bool inclusive;

  /// قيمة الضريبة المستحقة.
  final int taxPiasters;

  /// الوعاء الضريبي (المبيعات بدون ضريبة).
  final int beforeTaxPiasters;

  /// الإجمالي شامل الضريبة.
  final int totalWithTaxPiasters;

  /// نسبة الضريبة من الوعاء (للتأكيد في العرض).
  int get effectiveRateBp => beforeTaxPiasters == 0
      ? 0
      : (taxPiasters * 10000 / beforeTaxPiasters).round();

  TaxBreakdown operator +(TaxBreakdown other) => TaxBreakdown(
    netSalesPiasters: netSalesPiasters + other.netSalesPiasters,
    rateBp: rateBp,
    inclusive: inclusive,
    taxPiasters: taxPiasters + other.taxPiasters,
    beforeTaxPiasters: beforeTaxPiasters + other.beforeTaxPiasters,
    totalWithTaxPiasters: totalWithTaxPiasters + other.totalWithTaxPiasters,
  );
}

/// شهر داخل التقرير الضريبي.
class TaxMonth {
  const TaxMonth({required this.month, required this.breakdown});

  /// أول يوم في الشهر.
  final DateTime month;
  final TaxBreakdown breakdown;

  int get year => month.year;
  int get monthNumber => month.month;
}

/// يجمع [points] (يومية أو شهرية) في أشهر، ويحسب ضريبة كل شهر.
List<TaxMonth> monthlyTaxReport({
  required List<SeriesPoint> points,
  required int rateBp,
  required bool inclusive,
}) {
  final totals = <String, ({DateTime month, int net})>{};
  for (final p in points) {
    final month = DateTime(p.start.year, p.start.month);
    final key = '${month.year}-${month.month}';
    final current = totals[key];
    totals[key] = (month: month, net: (current?.net ?? 0) + p.netPiasters);
  }
  final list = [
    for (final v in totals.values)
      TaxMonth(
        month: v.month,
        breakdown: TaxBreakdown.compute(
          netSalesPiasters: v.net,
          rateBp: rateBp,
          inclusive: inclusive,
        ),
      ),
  ]..sort((a, b) => a.month.compareTo(b.month));
  return list;
}
