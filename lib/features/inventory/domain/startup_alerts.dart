/// نماذج تنبيهات بدء التشغيل: صلاحية منتهية/قريبة ورصيد منخفض.
library;

/// تشغيلة تحتاج انتباهًا (منتهية أو قاربت على الانتهاء).
class ExpiringBatch {
  const ExpiringBatch({
    required this.batchId,
    required this.productId,
    required this.productName,
    required this.batchNumber,
    required this.expiryDate,
    required this.quantity,
    required this.costPiasters,
    required this.perUnit,
    required this.unitName,
    required this.daysLeft,
  });

  factory ExpiringBatch.fromRow(Map<String, Object?> r) {
    final per = (r['per_unit'] as num?)?.toInt() ?? 1;
    return ExpiringBatch(
      batchId: (r['batch_id'] as num?)?.toInt() ?? 0,
      productId: (r['product_id'] as num?)?.toInt() ?? 0,
      productName: (r['product_name'] as String?) ?? '',
      batchNumber: (r['batch_number'] as String?) ?? '',
      expiryDate: (r['expiry_date'] as String?) ?? '',
      quantity: (r['quantity'] as num?)?.toInt() ?? 0,
      costPiasters: (r['cost_piasters'] as num?)?.toInt() ?? 0,
      perUnit: per <= 0 ? 1 : per,
      unitName: (r['unit_name'] as String?) ?? 'وحدة',
      daysLeft: (r['days_left'] as num?)?.toInt() ?? 0,
    );
  }

  final int batchId;
  final int productId;
  final String productName;
  final String batchNumber;
  final String expiryDate;

  /// الكمية المتبقية بالوحدة الصغرى.
  final int quantity;
  final int costPiasters;
  final int perUnit;
  final String unitName;

  /// الأيام المتبقية (سالب = منتهية).
  final int daysLeft;

  bool get isExpired => daysLeft < 0;

  /// قيمة المخزون بالقرش.
  int get valuePiasters => (quantity * costPiasters / perUnit).round();
}

/// صنف رصيده عند حد إعادة الطلب أو أقل.
class LowStockItem {
  const LowStockItem({
    required this.productId,
    required this.name,
    required this.sellableQuantity,
    required this.reorderLevel,
    required this.perUnit,
    required this.unitName,
    this.subUnitName,
    this.nearestExpiry,
  });

  factory LowStockItem.fromRow(Map<String, Object?> r) {
    final per = (r['per_unit'] as num?)?.toInt() ?? 1;
    String? clean(String k) {
      final v = (r[k] as String?)?.trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return LowStockItem(
      productId: (r['product_id'] as num?)?.toInt() ?? 0,
      name: (r['product_name'] as String?) ?? '',
      sellableQuantity: (r['sellable_quantity'] as num?)?.toInt() ?? 0,
      reorderLevel: (r['reorder_level'] as num?)?.toInt() ?? 0,
      perUnit: per <= 0 ? 1 : per,
      unitName: (r['unit_name'] as String?) ?? 'وحدة',
      subUnitName: clean('sub_unit_name'),
      nearestExpiry: clean('nearest_expiry'),
    );
  }

  final int productId;
  final String name;

  /// الرصيد الصالح للبيع بالوحدة الصغرى.
  final int sellableQuantity;
  final int reorderLevel;
  final int perUnit;
  final String unitName;
  final String? subUnitName;
  final String? nearestExpiry;

  bool get hasSubUnit => perUnit > 1 && subUnitName != null;

  /// نسبة الرصيد إلى حد إعادة الطلب (0..1) — للترتيب.
  double get ratio => reorderLevel <= 0 ? 0 : sellableQuantity / reorderLevel;
}

/// حصيلة التنبيهات عند بدء التشغيل.
class StartupAlerts {
  const StartupAlerts({
    this.expired = const [],
    this.nearExpiry = const [],
    this.lowStock = const [],
  });

  factory StartupAlerts.fromMap(Map<String, List<Map<String, Object?>>> m) {
    List<Map<String, Object?>> list(String key) =>
        m[key] ?? const <Map<String, Object?>>[];
    return StartupAlerts(
      expired: list('expired').map(ExpiringBatch.fromRow).toList(),
      nearExpiry: list('near_expiry').map(ExpiringBatch.fromRow).toList(),
      lowStock: list('low_stock').map(LowStockItem.fromRow).toList(),
    );
  }

  final List<ExpiringBatch> expired;
  final List<ExpiringBatch> nearExpiry;
  final List<LowStockItem> lowStock;

  int get total => expired.length + nearExpiry.length + lowStock.length;

  bool get isEmpty => total == 0;

  int get expiredValuePiasters =>
      expired.fold(0, (s, b) => s + b.valuePiasters);

  int get nearExpiryValuePiasters =>
      nearExpiry.fold(0, (s, b) => s + b.valuePiasters);
}
