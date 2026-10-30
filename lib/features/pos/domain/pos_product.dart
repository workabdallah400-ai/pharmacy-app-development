import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';

/// صنف كما يظهر في شاشة الكاشير (من العرض v_product_stock)
class PosProduct {
  const PosProduct({
    required this.id,
    required this.name,
    required this.unitName,
    required this.perUnit,
    required this.sellPricePiasters,
    required this.sellableQuantity,
    this.genericName,
    this.barcode,
    this.manufacturer,
    this.categoryId,
    this.categoryName,
    this.categoryColorIndex,
    this.subUnitName,
    this.customSubUnitPricePiasters,
    this.imagePath,
    this.allowSubUnitSale = false,
    this.reorderLevel = 0,
    this.requiresPrescription = false,
    this.nearestExpiry,
  });

  factory PosProduct.fromRow(Map<String, Object?> r) {
    int asInt(String key) => (r[key] as num?)?.toInt() ?? 0;

    return PosProduct(
      id: asInt('id'),
      name: (r['name'] as String?) ?? '',
      genericName: r['generic_name'] as String?,
      barcode: r['barcode'] as String?,
      manufacturer: r['manufacturer'] as String?,
      categoryId: (r['category_id'] as num?)?.toInt(),
      categoryName: r['category_name'] as String?,
      categoryColorIndex: (r['category_color'] as num?)?.toInt(),
      unitName: (r['unit_name'] as String?) ?? 'علبة',
      subUnitName: r['sub_unit_name'] as String?,
      customSubUnitPricePiasters: (r['sub_unit_price_piasters'] as num?)
          ?.toInt(),
      imagePath: r['image_path'] as String?,
      perUnit: math.max(1, asInt('sub_units_per_unit')),
      sellPricePiasters: asInt('sell_price_piasters'),
      allowSubUnitSale: asInt('allow_sub_unit_sale') == 1,
      sellableQuantity: asInt('sellable_quantity'),
      reorderLevel: asInt('reorder_level'),
      requiresPrescription: asInt('requires_prescription') == 1,
      nearestExpiry: r['nearest_expiry'] as String?,
    );
  }

  final int id;
  final String name;
  final String? genericName;
  final String? barcode;
  final String? manufacturer;
  final int? categoryId;
  final String? categoryName;
  final int? categoryColorIndex;

  /// الوحدة الكبرى (علبة) والصغرى (شريط)
  final String unitName;
  final String? subUnitName;
  final int? customSubUnitPricePiasters;
  final String? imagePath;

  /// عدد الوحدات الصغرى في الوحدة الكبرى
  final int perUnit;

  /// سعر الجمهور للوحدة الكبرى بالقرش
  final int sellPricePiasters;
  final bool allowSubUnitSale;

  /// الرصيد الصالح للبيع (غير منتهي) بالوحدة الصغرى
  final int sellableQuantity;
  final int reorderLevel;
  final bool requiresPrescription;

  /// أقرب تاريخ انتهاء لتشغيلة صالحة (YYYY-MM-DD)
  final String? nearestExpiry;

  /// هل الوحدة الكبرى علبة؟
  bool get isBox =>
      unitName == 'علبة' ||
      unitName.contains('علبة') ||
      unitName.toLowerCase().contains('box');

  /// هل يمكن البيع بالوحدة الصغرى (الشريط)؟ متاح لأي علبة أو أي صنف به أكثر من شريط
  bool get canSellSubUnit => isBox || perUnit > 1 || allowSubUnitSale;

  /// اسم الوحدة الصغرى (الافتراضي "شريط" لأي علبة)
  String get subUnitDisplayName =>
      (subUnitName?.trim().isNotEmpty ?? false) ? subUnitName! : 'شريط';

  /// عدد الشرائط الفعلي في العلبة
  int get stripsPerBox {
    if (perUnit > 1) return perUnit;
    if (isBox) return 2;
    return 1;
  }

  /// سعر الوحدة الصغرى = إما سعر مخصص أو (سعر العلبة ÷ عدد الشرائط)
  int get subUnitPricePiasters {
    if (customSubUnitPricePiasters != null && customSubUnitPricePiasters! > 0) {
      return customSubUnitPricePiasters!;
    }
    final count = stripsPerBox;
    return count <= 1 ? sellPricePiasters : (sellPricePiasters / count).round();
  }

  bool get isOutOfStock => sellableQuantity <= 0;

  int? get daysToNearestExpiry =>
      nearestExpiry == null ? null : Fmt.daysUntil(nearestExpiry!);

  Color get categoryColor {
    final palette = AppColors.categoryPalette;
    final i = categoryColorIndex ?? 0;
    return palette[i.abs() % palette.length];
  }

  /// عرض كمية بالوحدتين: "3 علبة + 1 شريط"
  String formatQuantity(int subUnits) => Fmt.quantity(
    subUnits,
    perUnit: stripsPerBox,
    unitName: unitName,
    subUnitName: isBox ? subUnitDisplayName : subUnitName,
  );
}
