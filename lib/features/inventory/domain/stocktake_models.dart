/// نماذج الجرد الشامل — الرصيد الدفتري مقابل الجرد الفعلي لكل تشغيلة.
library;

class StocktakeLine {
  const StocktakeLine({
    required this.batchId,
    required this.productId,
    required this.productName,
    required this.batchNumber,
    required this.systemQuantity,
    required this.perUnit,
    required this.unitName,
    this.genericName,
    this.barcode,
    this.subUnitName,
    this.expiryDate,
  });

  factory StocktakeLine.fromRow(Map<String, Object?> r) {
    String? clean(String key) {
      final v = (r[key] as String?)?.trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    int asInt(String key) => (r[key] as num?)?.toInt() ?? 0;

    return StocktakeLine(
      batchId: asInt('batch_id'),
      productId: asInt('product_id'),
      productName: (r['product_name'] as String?) ?? '',
      genericName: clean('generic_name'),
      barcode: clean('barcode'),
      batchNumber: (r['batch_number'] as String?) ?? '',
      expiryDate: clean('expiry_date'),
      systemQuantity: asInt('quantity'),
      perUnit: asInt('per_unit') <= 0 ? 1 : asInt('per_unit'),
      unitName: (r['unit_name'] as String?) ?? 'وحدة',
      subUnitName: clean('sub_unit_name'),
    );
  }

  final int batchId;
  final int productId;
  final String productName;
  final String? genericName;
  final String? barcode;
  final String batchNumber;
  final String? expiryDate;

  /// الرصيد المسجل في النظام (بالوحدة الصغرى).
  final int systemQuantity;

  /// عدد الوحدات الصغرى في الوحدة الكبرى.
  final int perUnit;
  final String unitName;
  final String? subUnitName;

  bool get hasSubUnit => perUnit > 1 && subUnitName != null;

  /// الفرق بين الجرد الفعلي والنظام (موجب = زيادة).
  int diffOf(int counted) => counted - systemQuantity;

  bool get isExpired {
    final d = expiryDate;
    if (d == null) return false;
    final date = DateTime.tryParse(d);
    if (date == null) return false;
    final now = DateTime.now();
    return date.isBefore(DateTime(now.year, now.month, now.day));
  }
}

/// نتيجة حفظ الجرد.
class StocktakeResult {
  const StocktakeResult({
    this.changed = 0,
    this.increases = 0,
    this.decreases = 0,
    this.netUnits = 0,
  });

  factory StocktakeResult.fromMap(Map<String, Object?> m) => StocktakeResult(
    changed: (m['changed'] as num?)?.toInt() ?? 0,
    increases: (m['increases'] as num?)?.toInt() ?? 0,
    decreases: (m['decreases'] as num?)?.toInt() ?? 0,
    netUnits: (m['net_units'] as num?)?.toInt() ?? 0,
  );

  /// عدد التشغيلات التي تغيّر رصيدها.
  final int changed;
  final int increases;
  final int decreases;

  /// صافي الفرق بالوحدة الصغرى (+ زيادة / − عجز).
  final int netUnits;

  bool get isEmpty => changed == 0;
}
