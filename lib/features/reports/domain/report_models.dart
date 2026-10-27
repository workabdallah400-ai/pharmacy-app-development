import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../inventory/domain/inventory_models.dart' show paletteColor;

int _i(Object? v) => (v as num?)?.round() ?? 0;
int _per(Object? v) => math.max(1, _i(v));

String _qty(int q, int per, String unit, String? sub) => Fmt.quantity(
  q,
  perUnit: per,
  unitName: unit,
  subUnitName: per > 1 ? sub : null,
);

// =============================================================================
//  السلسلة الزمنية للمبيعات
// =============================================================================

class SeriesPoint {
  const SeriesPoint({
    required this.start,
    required this.label,
    required this.tooltipLabel,
    this.invoices = 0,
    this.salesPiasters = 0,
    this.refundPiasters = 0,
  });

  final DateTime start;

  /// اسم مختصر للمحور (15/1 أو "يناير")
  final String label;
  final String tooltipLabel;
  final int invoices;
  final int salesPiasters;
  final int refundPiasters;

  int get netPiasters => salesPiasters - refundPiasters;

  SeriesPoint add({int invoices = 0, int sales = 0, int refunds = 0}) =>
      SeriesPoint(
        start: start,
        label: label,
        tooltipLabel: tooltipLabel,
        invoices: this.invoices + invoices,
        salesPiasters: salesPiasters + sales,
        refundPiasters: refundPiasters + refunds,
      );
}

/// سلسلة كاملة لكل أيام الفترة (الأيام بلا مبيعات = صفر).
/// الفترات الأطول من 62 يوماً تُجمع شهرياً.
List<SeriesPoint> buildSalesSeries({
  required DateTime from,
  required DateTime to,
  required List<Map<String, Object?>> salesRows,
  required List<Map<String, Object?>> refundRows,
}) {
  final start = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day);
  final days =
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;
  final monthly = days > 62;
  String keyOf(DateTime d) =>
      monthly ? '${d.year}-${d.month}' : '${d.year}-${d.month}-${d.day}';

  final points = <String, SeriesPoint>{};
  if (monthly) {
    for (
      var m = DateTime(start.year, start.month);
      !m.isAfter(end);
      m = DateTime(m.year, m.month + 1)
    ) {
      points[keyOf(m)] = SeriesPoint(
        start: m,
        label: DateFormat('MMM', 'ar_EG').format(m),
        tooltipLabel: Fmt.digits(DateFormat('MMMM y', 'ar_EG').format(m)),
      );
    }
  } else {
    for (var i = 0; i < days; i++) {
      final d = DateTime(start.year, start.month, start.day + i);
      points[keyOf(d)] = SeriesPoint(
        start: d,
        label: Fmt.digits('${d.day}/${d.month}'),
        tooltipLabel: Fmt.digits(Fmt.dayName(d)),
      );
    }
  }

  for (final r in salesRows) {
    final d = DateTime.tryParse((r['day'] as String?) ?? '');
    final p = d == null ? null : points[keyOf(d)];
    if (d == null || p == null) continue;
    points[keyOf(d)] = p.add(
      invoices: _i(r['invoices']),
      sales: _i(r['total']),
    );
  }
  for (final r in refundRows) {
    final d = DateTime.tryParse((r['day'] as String?) ?? '');
    final p = d == null ? null : points[keyOf(d)];
    if (d == null || p == null) continue;
    points[keyOf(d)] = p.add(refunds: _i(r['total']));
  }
  return points.values.toList(growable: false);
}

// =============================================================================
//  ساعات الذروة
// =============================================================================

String hourLabel(int h) {
  final text = h == 0
      ? '12 ص'
      : h < 12
      ? '$h ص'
      : h == 12
      ? '12 م'
      : '${h - 12} م';
  return Fmt.digits(text);
}

class HourPoint {
  const HourPoint({
    required this.hour,
    required this.invoices,
    required this.salesPiasters,
  });
  final int hour;
  final int invoices;
  final int salesPiasters;
  String get label => hourLabel(hour);
}

List<HourPoint> buildHourly(List<Map<String, Object?>> rows) {
  final byHour = {for (final r in rows) _i(r['hour']): r};
  return [
    for (var h = 0; h < 24; h++)
      HourPoint(
        hour: h,
        invoices: _i(byHour[h]?['invoices']),
        salesPiasters: _i(byHour[h]?['total']),
      ),
  ];
}

// =============================================================================
//  أداء الأصناف
// =============================================================================

class ProductPerformance {
  const ProductPerformance({
    required this.productId,
    required this.name,
    required this.perUnit,
    required this.unitName,
    this.genericName,
    this.categoryName,
    this.categoryColorIndex,
    this.subUnitName,
    this.soldQty = 0,
    this.returnedQty = 0,
    this.damagedQty = 0,
    this.revenuePiasters = 0,
    this.refundPiasters = 0,
    this.costPiasters = 0,
    this.restockedCostPiasters = 0,
    this.invoices = 0,
  });

  factory ProductPerformance.fromRows({
    Map<String, Object?>? sold,
    Map<String, Object?>? returned,
  }) {
    final r = sold ?? returned ?? const <String, Object?>{};
    return ProductPerformance(
      productId: _i(r['product_id']),
      name: (r['name'] as String?) ?? '',
      genericName: r['generic_name'] as String?,
      categoryName: r['category_name'] as String?,
      categoryColorIndex: (r['category_color'] as num?)?.toInt(),
      perUnit: _per(r['sub_units_per_unit']),
      unitName: (r['unit_name'] as String?) ?? 'وحدة',
      subUnitName: r['sub_unit_name'] as String?,
      soldQty: _i(sold?['qty']),
      revenuePiasters: _i(sold?['revenue']),
      costPiasters: _i(sold?['cost']),
      invoices: _i(sold?['invoices']),
      returnedQty: _i(returned?['qty']),
      damagedQty: _i(returned?['damaged_qty']),
      refundPiasters: _i(returned?['refund']),
      restockedCostPiasters: _i(returned?['restocked_cost']),
    );
  }

  /// دمج صفوف المباع والمرتجع لكل صنف
  static List<ProductPerformance> merge(
    List<Map<String, Object?>> sold,
    List<Map<String, Object?>> returned,
  ) {
    final soldById = {for (final r in sold) _i(r['product_id']): r};
    final retById = {for (final r in returned) _i(r['product_id']): r};
    final ids = {...soldById.keys, ...retById.keys};
    return [
      for (final id in ids)
        ProductPerformance.fromRows(sold: soldById[id], returned: retById[id]),
    ];
  }

  final int productId;
  final String name;
  final String? genericName;
  final String? categoryName;
  final int? categoryColorIndex;
  final int perUnit;
  final String unitName;
  final String? subUnitName;

  /// بالوحدة الصغرى
  final int soldQty;
  final int returnedQty;
  final int damagedQty;
  final int revenuePiasters;
  final int refundPiasters;
  final int costPiasters;
  final int restockedCostPiasters;
  final int invoices;

  int get netQty => soldQty - returnedQty;
  int get netRevenuePiasters => revenuePiasters - refundPiasters;

  /// التالف لا تُخصم تكلفته (خسارة فعلية)
  int get netCostPiasters => costPiasters - restockedCostPiasters;
  int get profitPiasters => netRevenuePiasters - netCostPiasters;

  int get marginBp => netRevenuePiasters <= 0
      ? 0
      : (profitPiasters * 10000 / netRevenuePiasters).round();
  int get returnRateBp =>
      soldQty <= 0 ? 0 : (returnedQty * 10000 / soldQty).round();

  Color get categoryColor => paletteColor(categoryColorIndex);
  String formatQuantity(int q) => _qty(q, perUnit, unitName, subUnitName);
}

class CategoryPerformance {
  const CategoryPerformance({
    required this.name,
    required this.colorIndex,
    required this.products,
    required this.netRevenuePiasters,
    required this.profitPiasters,
  });

  final String name;
  final int? colorIndex;
  final int products;
  final int netRevenuePiasters;
  final int profitPiasters;

  Color get color => paletteColor(colorIndex);
}

List<CategoryPerformance> groupByCategory(List<ProductPerformance> items) {
  final groups = <String, List<ProductPerformance>>{};
  for (final p in items) {
    (groups[p.categoryName ?? 'بدون تصنيف'] ??= []).add(p);
  }
  final result = [
    for (final e in groups.entries)
      CategoryPerformance(
        name: e.key,
        colorIndex: e.value.first.categoryColorIndex,
        products: e.value.length,
        netRevenuePiasters: e.value.fold(0, (s, p) => s + p.netRevenuePiasters),
        profitPiasters: e.value.fold(0, (s, p) => s + p.profitPiasters),
      ),
  ]..sort((a, b) => b.netRevenuePiasters.compareTo(a.netRevenuePiasters));
  return result;
}

// =============================================================================
//  المخزون: الراكد والصلاحية والتقييم
// =============================================================================

class SlowMover {
  const SlowMover({
    required this.productId,
    required this.name,
    required this.perUnit,
    required this.unitName,
    required this.stockQty,
    required this.stockCostPiasters,
    this.genericName,
    this.categoryName,
    this.subUnitName,
    this.lastSale,
    this.nearestExpiry,
  });

  factory SlowMover.fromRow(Map<String, Object?> r) => SlowMover(
    productId: _i(r['id']),
    name: (r['name'] as String?) ?? '',
    genericName: r['generic_name'] as String?,
    categoryName: r['category_name'] as String?,
    perUnit: _per(r['sub_units_per_unit']),
    unitName: (r['unit_name'] as String?) ?? 'وحدة',
    subUnitName: r['sub_unit_name'] as String?,
    stockQty: _i(r['sellable_quantity']),
    stockCostPiasters: _i(r['stock_cost']),
    lastSale: DateTime.tryParse((r['last_sale'] as String?) ?? ''),
    nearestExpiry: r['nearest_expiry'] as String?,
  );

  final int productId;
  final String name;
  final String? genericName;
  final String? categoryName;
  final int perUnit;
  final String unitName;
  final String? subUnitName;
  final int stockQty;
  final int stockCostPiasters;
  final DateTime? lastSale;
  final String? nearestExpiry;

  int? get daysSinceSale {
    final last = lastSale;
    return last == null ? null : DateTime.now().difference(last).inDays;
  }

  String formatQuantity(int q) => _qty(q, perUnit, unitName, subUnitName);
}

enum ExpiryBucket {
  expired('منتهية الصلاحية'),
  within30('خلال 30 يوماً'),
  within90('من 31 إلى 90 يوماً'),
  within180('من 91 إلى 180 يوماً');

  const ExpiryBucket(this.label);
  final String label;

  /// لون الشريحة حسب وضع العرض الحالي (داكن/فاتح)
  Color get color => switch (this) {
    ExpiryBucket.expired => AppColors.danger,
    ExpiryBucket.within30 => const Color(0xFFF97316),
    ExpiryBucket.within90 => AppColors.warning,
    ExpiryBucket.within180 => AppColors.info,
  };

  static ExpiryBucket of(int daysLeft) {
    if (daysLeft < 0) return expired;
    if (daysLeft <= 30) return within30;
    if (daysLeft <= 90) return within90;
    return within180;
  }
}

class ExpiryBatch {
  const ExpiryBatch({
    required this.batchId,
    required this.productId,
    required this.productName,
    required this.batchNumber,
    required this.expiryDate,
    required this.daysLeft,
    required this.quantity,
    required this.costPiasters,
    required this.sellPricePiasters,
    required this.perUnit,
    required this.unitName,
    this.subUnitName,
    this.supplierName,
  });

  factory ExpiryBatch.fromRow(Map<String, Object?> r) => ExpiryBatch(
    batchId: _i(r['id']),
    productId: _i(r['product_id']),
    productName: (r['product_name'] as String?) ?? '',
    batchNumber: (r['batch_number'] as String?) ?? '',
    expiryDate: (r['expiry_date'] as String?) ?? '',
    daysLeft: _i(r['days_left']),
    quantity: _i(r['quantity']),
    costPiasters: _i(r['cost_piasters']),
    sellPricePiasters: _i(r['sell_price_piasters']),
    perUnit: _per(r['sub_units_per_unit']),
    unitName: (r['unit_name'] as String?) ?? 'وحدة',
    subUnitName: r['sub_unit_name'] as String?,
    supplierName: r['supplier_name'] as String?,
  );

  final int batchId;
  final int productId;
  final String productName;
  final String batchNumber;
  final String expiryDate;
  final int daysLeft;

  /// بالوحدة الصغرى
  final int quantity;

  /// تكلفة الوحدة الكبرى
  final int costPiasters;
  final int sellPricePiasters;
  final int perUnit;
  final String unitName;
  final String? subUnitName;
  final String? supplierName;

  ExpiryBucket get bucket => ExpiryBucket.of(daysLeft);
  int get costValuePiasters => (quantity * costPiasters / perUnit).round();
  int get retailValuePiasters =>
      (quantity * sellPricePiasters / perUnit).round();
  String get daysLabel => daysLeft < 0
      ? 'منتهية منذ ${Fmt.number(-daysLeft)} يوم'
      : 'متبقي ${Fmt.number(daysLeft)} يوم';
  String formatQuantity(int q) => _qty(q, perUnit, unitName, subUnitName);
}

class CategoryValuation {
  const CategoryValuation({
    required this.name,
    required this.colorIndex,
    required this.products,
    required this.costValuePiasters,
    required this.retailValuePiasters,
  });

  factory CategoryValuation.fromRow(Map<String, Object?> r) =>
      CategoryValuation(
        name: (r['category_name'] as String?) ?? 'بدون تصنيف',
        colorIndex: (r['category_color'] as num?)?.toInt(),
        products: _i(r['products']),
        costValuePiasters: _i(r['cost_value']),
        retailValuePiasters: _i(r['retail_value']),
      );

  final String name;
  final int? colorIndex;
  final int products;
  final int costValuePiasters;
  final int retailValuePiasters;

  int get expectedProfitPiasters => retailValuePiasters - costValuePiasters;
  Color get color => paletteColor(colorIndex);
}

class ReturnReasonStat {
  const ReturnReasonStat({
    required this.reason,
    required this.count,
    required this.totalPiasters,
  });

  factory ReturnReasonStat.fromRow(Map<String, Object?> r) => ReturnReasonStat(
    reason: (r['reason'] as String?) ?? 'غير محدد',
    count: _i(r['count']),
    totalPiasters: _i(r['total']),
  );

  final String reason;
  final int count;
  final int totalPiasters;
}
