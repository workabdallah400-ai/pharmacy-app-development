import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/reports_dao.dart';
import '../../../core/database/sales_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../../sales/application/sales_providers.dart' show DatePreset;
import '../domain/report_models.dart';

/// فترة التقرير + الفترة السابقة المماثلة للمقارنة
class ReportRange {
  const ReportRange({
    required this.preset,
    required this.from,
    required this.to,
  });

  factory ReportRange.of(DatePreset preset) {
    final r = preset.range;
    return ReportRange(preset: preset, from: r.start, to: r.end);
  }

  final DatePreset preset;
  final DateTime from;
  final DateTime to;

  /// عدد الأيام (بتوقيت UTC لتجنب أثر التوقيت الصيفي)
  int get days =>
      DateTime.utc(
        to.year,
        to.month,
        to.day,
      ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
      1;

  /// نفس عدد الأيام مباشرة قبل بداية الفترة
  ReportRange get previous => ReportRange(
    preset: DatePreset.custom,
    from: DateTime(from.year, from.month, from.day - days),
    to: DateTime(from.year, from.month, from.day - 1),
  );
}

class ReportRangeNotifier extends Notifier<ReportRange> {
  @override
  ReportRange build() {
    ref.listen<String>(currentDayProvider, (prev, next) {
      if (prev != null && prev != next && state.preset != DatePreset.custom) {
        state = ReportRange.of(state.preset);
      }
    });
    return ReportRange.of(DatePreset.thisMonth);
  }

  void setPreset(DatePreset p) => state = ReportRange.of(p);

  void setRange(DateTime from, DateTime to) =>
      state = ReportRange(preset: DatePreset.custom, from: from, to: to);
}

final reportRangeProvider = NotifierProvider<ReportRangeNotifier, ReportRange>(
  ReportRangeNotifier.new,
);

/// ملخص الفترة
final reportTotalsProvider = FutureProvider<SalesPeriodTotals>((ref) {
  ref.watch(stockRevisionProvider);
  final r = ref.watch(reportRangeProvider);
  return ref
      .watch(databaseHelperProvider)
      .salesPeriodTotals(from: r.from, to: r.to);
});

/// ملخص الفترة السابقة (لنسب التغير)
final previousTotalsProvider = FutureProvider<SalesPeriodTotals>((ref) {
  ref.watch(stockRevisionProvider);
  final prev = ref.watch(reportRangeProvider).previous;
  return ref
      .watch(databaseHelperProvider)
      .salesPeriodTotals(from: prev.from, to: prev.to);
});

final salesSeriesProvider = FutureProvider<List<SeriesPoint>>((ref) async {
  ref.watch(stockRevisionProvider);
  final r = ref.watch(reportRangeProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .dailyRows(from: r.from, to: r.to);
  return buildSalesSeries(
    from: r.from,
    to: r.to,
    salesRows: rows.sales,
    refundRows: rows.refunds,
  );
});

final hourlyProvider = FutureProvider<List<HourPoint>>((ref) async {
  ref.watch(stockRevisionProvider);
  final r = ref.watch(reportRangeProvider);
  return buildHourly(
    await ref.watch(databaseHelperProvider).hourlyRows(from: r.from, to: r.to),
  );
});

final productPerformanceProvider = FutureProvider<List<ProductPerformance>>((
  ref,
) async {
  ref.watch(stockRevisionProvider);
  final r = ref.watch(reportRangeProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .productPerformanceRows(from: r.from, to: r.to);
  return ProductPerformance.merge(rows.sold, rows.returned);
});

final categoryPerformanceProvider = FutureProvider<List<CategoryPerformance>>((
  ref,
) async {
  return groupByCategory(await ref.watch(productPerformanceProvider.future));
});

/// أيام الركود المختارة (افتراضياً 60)
class IdleDaysNotifier extends Notifier<int> {
  @override
  int build() => 60;

  void set(int days) => state = days;
}

final idleDaysProvider = NotifierProvider<IdleDaysNotifier, int>(
  IdleDaysNotifier.new,
);

final slowMoversProvider = FutureProvider<List<SlowMover>>((ref) async {
  ref.watch(stockRevisionProvider);
  final days = ref.watch(idleDaysProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .slowMoverRows(idleDays: days);
  return rows.map(SlowMover.fromRow).toList(growable: false);
});

final expiryReportProvider = FutureProvider<List<ExpiryBatch>>((ref) async {
  ref.watch(stockRevisionProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .expiryRows(withinDays: 180);
  return rows.map(ExpiryBatch.fromRow).toList(growable: false);
});

final valuationProvider = FutureProvider<List<CategoryValuation>>((ref) async {
  ref.watch(stockRevisionProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .valuationByCategoryRows();
  return rows.map(CategoryValuation.fromRow).toList(growable: false);
});

final returnReasonsProvider = FutureProvider<List<ReturnReasonStat>>((
  ref,
) async {
  ref.watch(stockRevisionProvider);
  final r = ref.watch(reportRangeProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .returnReasonRows(from: r.from, to: r.to);
  return rows.map(ReturnReasonStat.fromRow).toList(growable: false);
});
