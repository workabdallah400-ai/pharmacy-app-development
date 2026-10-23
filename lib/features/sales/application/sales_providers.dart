import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/db_models.dart';
import '../../../core/database/sales_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/sales_models.dart';

/// فترات جاهزة
enum DatePreset {
  today('اليوم'),
  yesterday('أمس'),
  last7('آخر 7 أيام'),
  thisMonth('هذا الشهر'),
  lastMonth('الشهر الماضي'),
  custom('فترة مخصصة');

  const DatePreset(this.label);
  final String label;

  DateTimeRange get range {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    return switch (this) {
      DatePreset.today => DateTimeRange(start: today, end: today),
      DatePreset.yesterday => DateTimeRange(start: yesterday, end: yesterday),
      DatePreset.last7 => DateTimeRange(
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      DatePreset.thisMonth => DateTimeRange(
        start: DateTime(today.year, today.month),
        end: today,
      ),
      DatePreset.lastMonth => DateTimeRange(
        start: DateTime(today.year, today.month - 1),
        end: DateTime(today.year, today.month, 0),
      ),
      DatePreset.custom => DateTimeRange(start: today, end: today),
    };
  }
}

/// حالة فلاتر شاشة الفواتير
class SalesQuery {
  const SalesQuery({
    required this.preset,
    required this.from,
    required this.to,
    this.search = '',
    this.method,
    this.status = SaleStatusFilter.all,
  });

  factory SalesQuery.initial() {
    final r = DatePreset.today.range;
    return SalesQuery(preset: DatePreset.today, from: r.start, to: r.end);
  }

  final DatePreset preset;
  final DateTime from;
  final DateTime to;
  final String search;
  final PaymentMethod? method;
  final SaleStatusFilter status;

  bool get hasExtraFilters =>
      search.isNotEmpty || method != null || status != SaleStatusFilter.all;

  SalesQuery copyWith({
    DatePreset? preset,
    DateTime? from,
    DateTime? to,
    String? search,
    PaymentMethod? method,
    bool clearMethod = false,
    SaleStatusFilter? status,
  }) {
    return SalesQuery(
      preset: preset ?? this.preset,
      from: from ?? this.from,
      to: to ?? this.to,
      search: search ?? this.search,
      method: clearMethod ? null : (method ?? this.method),
      status: status ?? this.status,
    );
  }
}

class SalesQueryNotifier extends Notifier<SalesQuery> {
  @override
  SalesQuery build() {
    // منتصف الليل: "اليوم" / "آخر 7 أيام" ... تُعاد حسابها مع الإبقاء على البحث والفلاتر
    ref.listen<String>(currentDayProvider, (prev, next) {
      if (prev != null && prev != next && state.preset != DatePreset.custom) {
        setPreset(state.preset);
      }
    });
    return SalesQuery.initial();
  }

  void setPreset(DatePreset p) {
    final r = p.range;
    state = state.copyWith(preset: p, from: r.start, to: r.end);
  }

  void setRange(DateTimeRange r) => state = state.copyWith(
    preset: DatePreset.custom,
    from: r.start,
    to: r.end,
  );

  void setSearch(String v) => state = state.copyWith(search: v.trim());

  void setMethod(PaymentMethod? m) => state = m == null
      ? state.copyWith(clearMethod: true)
      : state.copyWith(method: m);

  void setStatus(SaleStatusFilter s) => state = state.copyWith(status: s);

  void clearExtraFilters() =>
      state = SalesQuery(preset: state.preset, from: state.from, to: state.to);
}

final salesQueryProvider = NotifierProvider<SalesQueryNotifier, SalesQuery>(
  SalesQueryNotifier.new,
);

/// قائمة الفواتير — تتحدث تلقائياً بعد أي بيع أو مرتجع (stockRevisionProvider)
final salesListProvider = FutureProvider<List<SaleSummary>>((ref) async {
  ref.watch(stockRevisionProvider);
  final q = ref.watch(salesQueryProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .searchSales(
        from: q.from,
        to: q.to,
        search: q.search,
        paymentMethod: q.method?.code,
        status: q.status,
      );
  return rows.map(SaleSummary.fromRow).toList(growable: false);
});

/// ملخص الفترة المختارة (لا يتأثر بالبحث — فقط بالتاريخ)
final salesTotalsProvider = FutureProvider<SalesPeriodTotals>((ref) {
  ref.watch(stockRevisionProvider);
  final range = ref.watch(salesQueryProvider.select((q) => (q.from, q.to)));
  return ref
      .watch(databaseHelperProvider)
      .salesPeriodTotals(from: range.$1, to: range.$2);
});

/// الفاتورة المحددة
class SelectedSaleNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? id) => state = id;
  void clear() => state = null;
}

final selectedSaleIdProvider = NotifierProvider<SelectedSaleNotifier, int?>(
  SelectedSaleNotifier.new,
);

/// تفاصيل فاتورة كاملة
final saleDetailsProvider = FutureProvider.autoDispose
    .family<SaleDetails?, int>((ref, saleId) async {
      ref.watch(stockRevisionProvider);
      final raw = await ref
          .watch(databaseHelperProvider)
          .getSaleDetailsRaw(saleId);
      return raw == null ? null : SaleDetails.fromRaw(raw);
    });

/// مهلة الاسترجاع بالأيام (الإعدادات — الافتراضي 14)
final returnWindowDaysProvider = Provider<int>((ref) {
  final settings = ref.watch(settingsProvider).value;
  return int.tryParse(settings?['return_window_days'] ?? '') ?? 14;
});

final salesSearchFocusProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'sales-search');
  ref.onDispose(node.dispose);
  return node;
});
