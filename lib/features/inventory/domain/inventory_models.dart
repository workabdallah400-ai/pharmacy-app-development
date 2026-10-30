import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
int? _intOrNull(Object? v) => (v as num?)?.toInt();

Color paletteColor(int? index) {
  final palette = AppColors.categoryPalette;
  return palette[(index ?? 0).abs() % palette.length];
}

/// حالة رصيد الصنف
enum StockLevel {
  ok('متوفر'),
  low('رصيد منخفض'),
  out('نفد'),
  inactive('موقوف');

  const StockLevel(this.label);
  final String label;

  /// لون الحالة حسب وضع العرض الحالي (داكن/فاتح)
  Color get color => switch (this) {
    StockLevel.ok => AppColors.success,
    StockLevel.low => AppColors.warning,
    StockLevel.out => AppColors.danger,
    StockLevel.inactive => AppColors.textMuted,
  };
}

/// صنف في شاشة المخزون (من العرض v_product_stock)
class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    required this.unitId,
    required this.unitName,
    required this.perUnit,
    required this.sellPricePiasters,
    required this.sellableQuantity,
    required this.expiredQuantity,
    required this.activeBatches,
    required this.reorderLevel,
    required this.isActive,
    this.barcode,
    this.genericName,
    this.manufacturer,
    this.categoryId,
    this.categoryName,
    this.categoryColorIndex,
    this.subUnitId,
    this.subUnitName,
    this.subUnitPricePiasters,
    this.imagePath,
    this.allowSubUnitSale = false,
    this.requiresPrescription = false,
    this.nearestExpiry,
  });

  factory InventoryItem.fromRow(Map<String, Object?> r) => InventoryItem(
    id: _int(r['id']),
    name: (r['name'] as String?) ?? '',
    barcode: r['barcode'] as String?,
    genericName: r['generic_name'] as String?,
    manufacturer: r['manufacturer'] as String?,
    categoryId: _intOrNull(r['category_id']),
    categoryName: r['category_name'] as String?,
    categoryColorIndex: _intOrNull(r['category_color']),
    unitId: _int(r['unit_id']),
    unitName: (r['unit_name'] as String?) ?? 'وحدة',
    subUnitId: _intOrNull(r['sub_unit_id']),
    subUnitName: r['sub_unit_name'] as String?,
    subUnitPricePiasters: _intOrNull(r['sub_unit_price_piasters']),
    imagePath: r['image_path'] as String?,
    perUnit: math.max(1, _int(r['sub_units_per_unit'])),
    sellPricePiasters: _int(r['sell_price_piasters']),
    allowSubUnitSale: _int(r['allow_sub_unit_sale']) == 1,
    reorderLevel: _int(r['reorder_level']),
    requiresPrescription: _int(r['requires_prescription']) == 1,
    isActive: _int(r['is_active']) == 1,
    sellableQuantity: _int(r['sellable_quantity']),
    expiredQuantity: _int(r['expired_quantity']),
    activeBatches: _int(r['active_batches']),
    nearestExpiry: r['nearest_expiry'] as String?,
  );

  final int id;
  final String name;
  final String? barcode;
  final String? genericName;
  final String? manufacturer;
  final int? categoryId;
  final String? categoryName;
  final int? categoryColorIndex;
  final int unitId;
  final String unitName;
  final int? subUnitId;
  final String? subUnitName;
  final int? subUnitPricePiasters;
  final String? imagePath;
  final int perUnit;
  final int sellPricePiasters;
  final bool allowSubUnitSale;

  /// حد إعادة الطلب بالوحدة الصغرى
  final int reorderLevel;
  final bool requiresPrescription;
  final bool isActive;

  /// بالوحدة الصغرى
  final int sellableQuantity;
  final int expiredQuantity;
  final int activeBatches;
  final String? nearestExpiry;

  bool get hasSubUnit => perUnit > 1 && subUnitName != null;

  InventoryItem copyWith({
    String? name,
    String? barcode,
    String? genericName,
    String? manufacturer,
    int? categoryId,
    String? categoryName,
    int? categoryColorIndex,
    int? unitId,
    String? unitName,
    int? subUnitId,
    String? subUnitName,
    int? perUnit,
    int? sellPricePiasters,
    bool? allowSubUnitSale,
    int? reorderLevel,
    bool? requiresPrescription,
    bool? isActive,
    int? sellableQuantity,
    int? expiredQuantity,
    int? activeBatches,
    String? nearestExpiry,
  }) {
    return InventoryItem(
      id: id,
      name: name ?? this.name,
      barcode: barcode ?? this.barcode,
      genericName: genericName ?? this.genericName,
      manufacturer: manufacturer ?? this.manufacturer,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      categoryColorIndex: categoryColorIndex ?? this.categoryColorIndex,
      unitId: unitId ?? this.unitId,
      unitName: unitName ?? this.unitName,
      subUnitId: subUnitId ?? this.subUnitId,
      subUnitName: subUnitName ?? this.subUnitName,
      perUnit: perUnit ?? this.perUnit,
      sellPricePiasters: sellPricePiasters ?? this.sellPricePiasters,
      allowSubUnitSale: allowSubUnitSale ?? this.allowSubUnitSale,
      reorderLevel: reorderLevel ?? this.reorderLevel,
      requiresPrescription: requiresPrescription ?? this.requiresPrescription,
      isActive: isActive ?? this.isActive,
      sellableQuantity: sellableQuantity ?? this.sellableQuantity,
      expiredQuantity: expiredQuantity ?? this.expiredQuantity,
      activeBatches: activeBatches ?? this.activeBatches,
      nearestExpiry: nearestExpiry ?? this.nearestExpiry,
    );
  }

  Color get categoryColor => paletteColor(categoryColorIndex);

  int? get daysToExpiry =>
      nearestExpiry == null ? null : Fmt.daysUntil(nearestExpiry!);

  StockLevel get stockLevel {
    if (!isActive) return StockLevel.inactive;
    if (sellableQuantity <= 0) return StockLevel.out;
    if (sellableQuantity <= reorderLevel) return StockLevel.low;
    return StockLevel.ok;
  }

  String formatQuantity(int subUnits) => Fmt.quantity(
    subUnits,
    perUnit: perUnit,
    unitName: unitName,
    subUnitName: hasSubUnit ? subUnitName : null,
  );
}

/// حالة صلاحية التشغيلة
enum ExpiryStatus {
  expired('منتهية'),
  critical('أقل من 30 يوم'),
  near('قاربت على الانتهاء'),
  ok('صالحة');

  const ExpiryStatus(this.label);
  final String label;

  /// لون الحالة حسب وضع العرض الحالي (داكن/فاتح)
  Color get color => switch (this) {
    ExpiryStatus.expired || ExpiryStatus.critical => AppColors.danger,
    ExpiryStatus.near => AppColors.warning,
    ExpiryStatus.ok => AppColors.success,
  };

  static ExpiryStatus of(int daysLeft, {int nearDays = 90}) {
    if (daysLeft < 0) return expired;
    if (daysLeft <= 30) return critical;
    if (daysLeft <= nearDays) return near;
    return ok;
  }
}

/// تشغيلة (دفعة) لصنف
class BatchInfo {
  const BatchInfo({
    required this.id,
    required this.productId,
    required this.batchNumber,
    required this.expiryDate,
    required this.quantity,
    required this.initialQuantity,
    required this.costPiasters,
    required this.receivedAt,
    this.supplierId,
    this.supplierName,
  });

  factory BatchInfo.fromRow(Map<String, Object?> r) => BatchInfo(
    id: _int(r['id']),
    productId: _int(r['product_id']),
    batchNumber: (r['batch_number'] as String?) ?? '',
    expiryDate: (r['expiry_date'] as String?) ?? '',
    quantity: _int(r['quantity']),
    initialQuantity: _int(r['initial_quantity']),
    costPiasters: _int(r['cost_piasters']),
    receivedAt: (r['received_at'] as String?) ?? '',
    supplierId: _intOrNull(r['supplier_id']),
    supplierName: r['supplier_name'] as String?,
  );

  final int id;
  final int productId;
  final String batchNumber;
  final String expiryDate;

  /// بالوحدة الصغرى
  final int quantity;
  final int initialQuantity;

  /// تكلفة الوحدة الكبرى
  final int costPiasters;
  final String receivedAt;
  final int? supplierId;
  final String? supplierName;

  int get daysLeft => Fmt.daysUntil(expiryDate);
  bool get isExpired => daysLeft < 0;
  DateTime? get expiry => DateTime.tryParse(expiryDate);

  /// نسبة المتبقي من الكمية المستلمة
  double get remainingRatio => initialQuantity <= 0
      ? 0
      : (quantity / initialQuantity).clamp(0, 1).toDouble();
}

/// أنواع حركات المخزون
enum MovementType {
  purchase('purchase', 'استلام'),
  sale('sale', 'بيع'),
  returned('return', 'مرتجع'),
  adjustment('adjustment', 'تسوية جرد'),
  expired('expired', 'إعدام منتهي');

  const MovementType(this.code, this.label);
  final String code;
  final String label;

  /// لون الحركة حسب وضع العرض الحالي (داكن/فاتح)
  Color get color => switch (this) {
    MovementType.purchase => AppColors.success,
    MovementType.sale => AppColors.info,
    MovementType.returned => AppColors.secondary,
    MovementType.adjustment => AppColors.warning,
    MovementType.expired => AppColors.danger,
  };

  static MovementType fromCode(String? code) =>
      values.firstWhere((t) => t.code == code, orElse: () => adjustment);
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.type,
    required this.quantity,
    required this.createdAt,
    this.reference,
    this.batchNumber,
  });

  factory StockMovement.fromRow(Map<String, Object?> r) => StockMovement(
    id: _int(r['id']),
    type: MovementType.fromCode(r['type'] as String?),
    quantity: _int(r['quantity']),
    createdAt:
        DateTime.tryParse((r['created_at'] as String?) ?? '') ?? DateTime.now(),
    reference: r['reference'] as String?,
    batchNumber: r['batch_number'] as String?,
  );

  final int id;
  final MovementType type;

  /// موجب = وارد ، سالب = صادر (بالوحدة الصغرى)
  final int quantity;
  final DateTime createdAt;
  final String? reference;
  final String? batchNumber;
}

/// تصنيف دوائي مع عدد الأصناف
class CategoryInfo {
  const CategoryInfo({
    required this.id,
    required this.name,
    required this.colorIndex,
    required this.sortOrder,
    this.productsCount = 0,
  });

  factory CategoryInfo.fromRow(Map<String, Object?> r) => CategoryInfo(
    id: _int(r['id']),
    name: (r['name'] as String?) ?? '',
    colorIndex: _int(r['color']),
    sortOrder: _int(r['sort_order']),
    productsCount: _int(r['products_count']),
  );

  final int id;
  final String name;
  final int colorIndex;
  final int sortOrder;
  final int productsCount;

  Color get color => paletteColor(colorIndex);
}

/// عنصر قائمة بسيط (وحدة / مورد)
class LookupItem {
  const LookupItem(this.id, this.name);

  factory LookupItem.fromRow(Map<String, Object?> r) =>
      LookupItem(_int(r['id']), (r['name'] as String?) ?? '');

  final int id;
  final String name;

  @override
  bool operator ==(Object other) => other is LookupItem && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// القوائم المرجعية لنماذج الإدخال
class InventoryLookups {
  const InventoryLookups({
    required this.categories,
    required this.units,
    required this.suppliers,
  });

  final List<CategoryInfo> categories;
  final List<LookupItem> units;
  final List<LookupItem> suppliers;
}
