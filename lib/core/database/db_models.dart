/// نماذج بيانات خفيفة يستخدمها DatabaseHelper في عمليات الصرف والبيع
library;

/// طرق الدفع المدعومة
enum PaymentMethod {
  cash('cash', 'نقدي'),
  card('card', 'بطاقة بنكية'),
  wallet('wallet', 'محفظة إلكترونية');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String? code) =>
      values.firstWhere((m) => m.code == code, orElse: () => cash);
}

/// بند في سلة الكاشير جاهز للحفظ
///
/// جميع المبالغ بالقرش، والكمية بالوحدة الصغرى (مثلاً الشريط).
/// [grossPiasters] يُحسب في السلة حسب وحدة البيع المختارة (علبة/شريط)
/// لتجنب أخطاء التقريب عند قسمة سعر العلبة على عدد الشرائط.
class CheckoutLine {
  const CheckoutLine({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.grossPiasters,
    this.discountPiasters = 0,
  });

  final int productId;
  final String productName;

  /// الكمية بالوحدة الصغرى
  final int quantity;

  /// إجمالي البند قبل الخصم
  final int grossPiasters;

  /// خصم الصنف (مبلغ ثابت محسوب مسبقاً)
  final int discountPiasters;

  int get netPiasters => grossPiasters - discountPiasters;

  /// سعر الوحدة الصغرى (للتسجيل في بنود الفاتورة)
  int get unitPricePiasters =>
      quantity <= 0 ? 0 : (grossPiasters / quantity).round();
}

/// نتيجة تخصيص FEFO: كم سيُصرف من كل تشغيلة
class FefoAllocation {
  const FefoAllocation({
    required this.batchId,
    required this.batchNumber,
    required this.expiryDate,
    required this.quantity,
  });

  final int batchId;
  final String batchNumber;
  final String expiryDate;

  /// الكمية المصروفة بالوحدة الصغرى
  final int quantity;

  @override
  String toString() =>
      'FefoAllocation(تشغيلة: $batchNumber، انتهاء: $expiryDate، كمية: $quantity)';
}

/// نتيجة إتمام عملية البيع
class SaleResult {
  const SaleResult({
    required this.saleId,
    required this.invoiceNumber,
    required this.createdAt,
    required this.paymentMethod,
    required this.subtotalPiasters,
    required this.itemsDiscountPiasters,
    required this.invoiceDiscountPiasters,
    required this.totalPiasters,
    required this.paidPiasters,
    required this.changePiasters,
    required this.allocations,
    this.creditPiasters = 0,
    this.customerName,
  });

  final int saleId;
  final String invoiceNumber;
  final DateTime createdAt;
  final PaymentMethod paymentMethod;

  final int subtotalPiasters;
  final int itemsDiscountPiasters;
  final int invoiceDiscountPiasters;
  final int totalPiasters;
  final int paidPiasters;
  final int changePiasters;

  /// الجزء الآجل من الفاتورة (0 = فاتورة مدفوعة بالكامل).
  final int creditPiasters;
  final String? customerName;

  bool get isCredit => creditPiasters > 0;

  int get totalDiscountPiasters =>
      itemsDiscountPiasters + invoiceDiscountPiasters;

  /// تفاصيل الصرف من التشغيلات لكل صنف (productId -> allocations)
  final Map<int, List<FefoAllocation>> allocations;
}

/// رصيد افتتاحي يُدخل مع إنشاء صنف جديد
class OpeningBatch {
  const OpeningBatch({
    required this.batchNumber,
    required this.expiryDate,
    required this.quantity,
    required this.costPiasters,
    this.supplierId,
  });

  final String batchNumber;
  final DateTime expiryDate;

  /// بالوحدة الصغرى
  final int quantity;

  /// تكلفة الوحدة الكبرى بالقرش
  final int costPiasters;
  final int? supplierId;
}

/// إحصائيات لوحة المخزون
class InventoryStats {
  const InventoryStats({
    required this.activeProducts,
    required this.outOfStock,
    required this.lowStock,
    required this.nearExpiryBatches,
    required this.expiredBatches,
    required this.costValuePiasters,
    required this.retailValuePiasters,
    required this.expiredValuePiasters,
  });

  final int activeProducts;
  final int outOfStock;
  final int lowStock;
  final int nearExpiryBatches;
  final int expiredBatches;

  /// قيمة المخزون الصالح بسعر التكلفة
  final int costValuePiasters;

  /// قيمة المخزون الصالح بسعر الجمهور
  final int retailValuePiasters;

  /// قيمة التشغيلات المنتهية (خسارة محتملة)
  final int expiredValuePiasters;

  int get expectedProfitPiasters => retailValuePiasters - costValuePiasters;
}

/// استثناء: الرصيد الصالح للبيع غير كافٍ
class InsufficientStockException implements Exception {
  const InsufficientStockException({
    required this.productId,
    required this.productName,
    required this.requested,
    required this.available,
  });

  final int productId;
  final String productName;
  final int requested;
  final int available;

  @override
  String toString() =>
      'الرصيد غير كافٍ للصنف "$productName": المطلوب $requested والمتاح $available فقط';
}

/// استثناء: خطأ في بيانات الفاتورة (سلة فارغة، مبلغ مدفوع غير كافٍ ...)
class CheckoutException implements Exception {
  const CheckoutException(this.message);
  final String message;

  @override
  String toString() => message;
}
