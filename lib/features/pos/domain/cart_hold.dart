import 'dart:convert';

import 'cart_item.dart';
import 'discount.dart';

/// سطر محفوظ من سلة معلّقة (لا يحمل نسخة من الصنف — يُعاد تحميله من القاعدة).
class CartHoldLine {
  const CartHoldLine({
    required this.productId,
    required this.quantity,
    required this.bySubUnit,
    this.discountType = DiscountType.amount,
    this.discountValue = 0,
  });

  factory CartHoldLine.fromJson(Map<String, Object?> j) {
    final type = DiscountType.values.firstWhere(
      (t) => t.name == (j['discount_type'] as String?),
      orElse: () => DiscountType.amount,
    );
    return CartHoldLine(
      productId: (j['product_id'] as num?)?.toInt() ?? 0,
      quantity: (j['quantity'] as num?)?.toInt() ?? 0,
      bySubUnit: j['by_sub_unit'] == true,
      discountType: type,
      discountValue: (j['discount_value'] as num?)?.toInt() ?? 0,
    );
  }

  final int productId;
  final int quantity;
  final bool bySubUnit;
  final DiscountType discountType;
  final int discountValue;

  Discount get discount => DiscountType.amount == discountType
      ? Discount.amount(discountValue)
      : Discount.percent(discountValue);

  Map<String, Object?> toJson() => {
    'product_id': productId,
    'quantity': quantity,
    'by_sub_unit': bySubUnit,
    'discount_type': discountType.name,
    'discount_value': discountValue,
  };
}

/// فاتورة معلّقة كما تُعرض في قائمة الاستكمال.
class HeldCart {
  const HeldCart({
    required this.id,
    required this.label,
    required this.itemsJson,
    required this.totalPiasters,
    required this.itemCount,
    required this.createdAt,
    this.customerName,
  });

  factory HeldCart.fromRow(Map<String, Object?> r) => HeldCart(
    id: (r['id'] as num?)?.toInt() ?? 0,
    label: (r['label'] as String?) ?? '',
    customerName: (r['customer_name'] as String?)?.trim(),
    itemsJson: (r['items_json'] as String?) ?? '',
    totalPiasters: (r['total_piasters'] as num?)?.toInt() ?? 0,
    itemCount: (r['item_count'] as num?)?.toInt() ?? 0,
    createdAt: (r['created_at'] as String?) ?? '',
  );

  final int id;
  final String label;
  final String? customerName;
  final String itemsJson;
  final int totalPiasters;
  final int itemCount;
  final String createdAt;

  /// بنود السلة (بدون أسعار — تُحمَّل الأصناف من القاعدة عند الاستكمال).
  List<CartHoldLine> get lines => decodeCartItems(itemsJson);
}

/// ترميز بنود السلة إلى JSON للتخزين في قاعدة البيانات.
String encodeCartItems(List<CartItem> items) => jsonEncode([
  for (final i in items)
    CartHoldLine(
      productId: i.product.id,
      quantity: i.quantity,
      bySubUnit: i.bySubUnit,
      discountType: i.discount.type,
      discountValue: i.discount.value,
    ).toJson(),
]);

/// فك ترميز بنود سلة معلّقة. يعيد قائمة فارغة عند تلف المحتوى.
List<CartHoldLine> decodeCartItems(String json) {
  try {
    final decoded = jsonDecode(json);
    if (decoded is! List) return const [];
    return [
      for (final row in decoded)
        if (row is Map) CartHoldLine.fromJson(row.cast<String, Object?>()),
    ];
  } catch (_) {
    return const [];
  }
}
