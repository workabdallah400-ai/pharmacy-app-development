import '../../../core/database/db_models.dart';
import 'discount.dart';
import 'pos_product.dart';

/// بند في سلة الكاشير (غير قابل للتعديل — كل تغيير ينتج نسخة جديدة)
class CartItem {
  const CartItem({
    required this.product,
    required this.quantity,
    this.bySubUnit = false,
    this.discount = const Discount.none(),
  });

  final PosProduct product;

  /// الكمية بوحدة البيع المختارة (علبة أو شريط)
  final int quantity;

  /// true = البيع بالشريط ، false = البيع بالعلبة
  final bool bySubUnit;

  final Discount discount;

  /// مفتاح فريد: نفس الصنف قد يظهر مرتين (سطر علب + سطر شرائط)
  static String keyFor(int productId, {required bool bySubUnit}) =>
      '$productId:${bySubUnit ? 'sub' : 'unit'}';

  String get key => keyFor(product.id, bySubUnit: bySubUnit);

  /// الكمية بالوحدة الصغرى (لخصم المخزون)
  int get subQuantity => bySubUnit ? quantity : quantity * product.perUnit;

  /// سعر وحدة البيع المختارة
  int get unitPricePiasters =>
      bySubUnit ? product.subUnitPricePiasters : product.sellPricePiasters;

  String get unitLabel =>
      bySubUnit ? (product.subUnitName ?? product.unitName) : product.unitName;

  int get grossPiasters => quantity * unitPricePiasters;
  int get discountPiasters => discount.applyTo(grossPiasters);
  int get netPiasters => grossPiasters - discountPiasters;

  CartItem copyWith({
    PosProduct? product,
    int? quantity,
    bool? bySubUnit,
    Discount? discount,
  }) {
    return CartItem(
      product: product ?? this.product,
      quantity: quantity ?? this.quantity,
      bySubUnit: bySubUnit ?? this.bySubUnit,
      discount: discount ?? this.discount,
    );
  }

  CheckoutLine toCheckoutLine() => CheckoutLine(
    productId: product.id,
    productName: product.name,
    quantity: subQuantity,
    grossPiasters: grossPiasters,
    discountPiasters: discountPiasters,
  );
}

/// حالة السلة الكاملة + كل الحسابات المشتقة (بالقرش)
class CartState {
  const CartState({
    this.items = const [],
    this.invoiceDiscount = const Discount.none(),
    this.selectedKey,
  });

  final List<CartItem> items;
  final Discount invoiceDiscount;

  /// البند المحدد حالياً (للتحكم بلوحة المفاتيح)
  final String? selectedKey;

  bool get isEmpty => items.isEmpty;
  int get linesCount => items.length;

  CartItem? get selectedItem {
    for (final i in items) {
      if (i.key == selectedKey) return i;
    }
    return null;
  }

  /// الإجمالي قبل أي خصم
  int get subtotalPiasters => items.fold(0, (s, i) => s + i.grossPiasters);

  /// مجموع خصومات الأصناف
  int get itemsDiscountPiasters =>
      items.fold(0, (s, i) => s + i.discountPiasters);

  /// بعد خصم الأصناف — وهو الأساس الذي يُحسب عليه خصم الفاتورة
  int get afterItemsDiscountPiasters =>
      subtotalPiasters - itemsDiscountPiasters;

  int get invoiceDiscountPiasters =>
      invoiceDiscount.applyTo(afterItemsDiscountPiasters);

  int get totalDiscountPiasters =>
      itemsDiscountPiasters + invoiceDiscountPiasters;

  /// الإجمالي المستحق
  int get totalPiasters => afterItemsDiscountPiasters - invoiceDiscountPiasters;

  bool get requiresPrescription =>
      items.any((i) => i.product.requiresPrescription);

  /// الكمية المحجوزة في السلة لصنف (بالوحدة الصغرى) — اختيارياً باستثناء سطر
  int reservedSubQuantity(int productId, {String? excludingKey}) {
    var total = 0;
    for (final i in items) {
      if (i.product.id == productId && i.key != excludingKey) {
        total += i.subQuantity;
      }
    }
    return total;
  }

  CartState copyWith({
    List<CartItem>? items,
    Discount? invoiceDiscount,
    String? selectedKey,
    bool clearSelection = false,
  }) {
    return CartState(
      items: items ?? this.items,
      invoiceDiscount: invoiceDiscount ?? this.invoiceDiscount,
      selectedKey: clearSelection ? null : (selectedKey ?? this.selectedKey),
    );
  }
}

/// فاتورة مكتملة: نتيجة قاعدة البيانات + نسخة من بنود السلة (لعرض الإيصال)
class CompletedSale {
  const CompletedSale({required this.result, required this.items});

  final SaleResult result;
  final List<CartItem> items;
}
