import 'dart:math' as math;

/// مورد مع إحصائيات التوريد (تُحسب من جدول التشغيلات).
class SupplierInfo {
  const SupplierInfo({
    required this.id,
    required this.name,
    this.phone,
    this.address,
    this.batchCount = 0,
    this.purchaseValue = 0,
    this.lastDelivery,
  });

  factory SupplierInfo.fromRow(Map<String, Object?> r) => SupplierInfo(
    id: (r['id'] as num).toInt(),
    name: (r['name'] as String?) ?? '',
    phone: r['phone'] as String?,
    address: r['address'] as String?,
    batchCount: (r['batch_count'] as num?)?.toInt() ?? 0,
    purchaseValue: (r['purchase_value'] as num?)?.round() ?? 0,
    lastDelivery: r['last_delivery'] as String?,
  );

  final int id;
  final String name;
  final String? phone;
  final String? address;

  /// عدد التشغيلات التي وصلت من هذا المورد.
  final int batchCount;

  /// إجمالي قيمة المشتريات بالقرش.
  final int purchaseValue;

  /// تاريخ آخر توريد (نص ISO من SQLite).
  final String? lastDelivery;

  bool get hasHistory => batchCount > 0;
}

/// سطر في سجل توريدات المورد.
class SupplierDelivery {
  const SupplierDelivery({
    required this.id,
    required this.productName,
    required this.batchNumber,
    required this.quantity,
    required this.costPiasters,
    required this.receivedAt,
    required this.expiryDate,
    required this.subUnitsPerUnit,
  });

  factory SupplierDelivery.fromRow(Map<String, Object?> r) => SupplierDelivery(
    id: (r['id'] as num).toInt(),
    productName: (r['product_name'] as String?) ?? '',
    batchNumber: (r['batch_number'] as String?) ?? '',
    quantity: (r['quantity'] as num?)?.toInt() ?? 0,
    costPiasters: (r['cost_piasters'] as num?)?.toInt() ?? 0,
    receivedAt: (r['received_at'] as String?) ?? '',
    expiryDate: (r['expiry_date'] as String?) ?? '',
    subUnitsPerUnit: math.max(
      (r['sub_units_per_unit'] as num?)?.toInt() ?? 1,
      1,
    ),
  );

  final int id;
  final String productName;
  final String batchNumber;

  /// الكمية بوحدة الصرف الصغرى.
  final int quantity;
  final int costPiasters;
  final String receivedAt;
  final String expiryDate;
  final int subUnitsPerUnit;

  /// قيمة هذه التشغيلة بالقرش.
  int get valuePiasters => (quantity * costPiasters / subUnitsPerUnit).round();
}
