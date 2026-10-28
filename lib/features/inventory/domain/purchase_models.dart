/// نماذج وم helpers فواتير المشتريات وحساب الموردين — كل المبالغ بالقرش.
library;

/// بند في نموذج فاتورة مشتريات (قبل الحفظ).
class PurchaseLineInput {
  const PurchaseLineInput({
    required this.productId,
    required this.batchNumber,
    required this.expiryDate,
    required this.quantity,
    required this.bonusQuantity,
    required this.costPiasters,
    this.discountPercent = 0.0,
  });

  final int productId;
  final String batchNumber;
  final DateTime expiryDate;

  /// بالوحدة الصغرى (تُدخل في الواجهة بالوحدة الكبرى ثم تُحوَّل).
  final int quantity;
  final int bonusQuantity;

  /// سعر شراء الوحدة الكبرى.
  final int costPiasters;

  /// نسبة الخصم للبند (مثلاً 20.0 = 20%).
  final double discountPercent;

  Map<String, Object?> toDbLine() => {
    'productId': productId,
    'batchNumber': batchNumber.trim(),
    'expiryDate': expiryDate,
    'quantity': quantity,
    'bonusQuantity': bonusQuantity,
    'costPiasters': costPiasters,
    'discountPercent': discountPercent,
  };
}

/// تحويل مدخلات الصلاحية المختصرة إلى تاريخ (آخر يوم في الشهر).
///
/// يقبل: `12/2027` أو `12-2027` أو `122027` أو `12/27`.
DateTime? parseExpiryInput(String input) {
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  int month;
  int year;
  if (digits.length == 6) {
    month = int.parse(digits.substring(0, 2));
    year = int.parse(digits.substring(2));
  } else if (digits.length == 4) {
    month = int.parse(digits.substring(0, 2));
    final yy = int.parse(digits.substring(2));
    year = yy >= 70 ? 1900 + yy : 2000 + yy;
  } else if (digits.length == 5) {
    // مثل 1/2027
    month = int.parse(digits.substring(0, 1));
    year = int.parse(digits.substring(1));
  } else {
    return null;
  }
  if (month < 1 || month > 12 || year < 2000 || year > 2100) return null;
  return DateTime(year, month + 1, 0);
}

/// صيغة العرض المختصرة للصلاحية: MM/YYYY
String formatExpiryInput(DateTime date) =>
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// إجمالي البند قبل الخصم = سعر الوحدة الكبرى × عدد الوحدات الكبرى.
int purchaseLineGrossTotal({
  required int costPiasters,
  required int quantitySubUnits,
  required int perUnit,
}) {
  if (costPiasters <= 0 || quantitySubUnits <= 0) return 0;
  final per = perUnit <= 0 ? 1 : perUnit;
  return (costPiasters * quantitySubUnits / per).round();
}

/// قيمة الخصم المالي للبند بالقرش.
int purchaseLineDiscountAmount({
  required int costPiasters,
  required int quantitySubUnits,
  required int perUnit,
  double discountPercent = 0.0,
}) {
  final gross = purchaseLineGrossTotal(
    costPiasters: costPiasters,
    quantitySubUnits: quantitySubUnits,
    perUnit: perUnit,
  );
  if (discountPercent <= 0) return 0;
  final pct = discountPercent.clamp(0.0, 100.0);
  return (gross * (pct / 100.0)).round();
}

/// صافي قيمة بند الفاتورة بعد الخصم.
int purchaseLineTotal({
  required int costPiasters,
  required int quantitySubUnits,
  required int perUnit,
  double discountPercent = 0.0,
}) {
  final gross = purchaseLineGrossTotal(
    costPiasters: costPiasters,
    quantitySubUnits: quantitySubUnits,
    perUnit: perUnit,
  );
  if (gross <= 0) return 0;
  if (discountPercent <= 0) return gross;
  final pct = discountPercent.clamp(0.0, 100.0);
  final discountAmount = (gross * (pct / 100.0)).round();
  return (gross - discountAmount).clamp(0, gross);
}

/// تحقق من بند واحد — يعيد رسالة عربية أو null.
String? validatePurchaseLine({
  required int productId,
  required String batchNumber,
  required String expiryText,
  required int quantity,
  required int costPiasters,
}) {
  if (productId <= 0) return 'اختر الصنف';
  if (batchNumber.trim().isEmpty) return 'رقم التشغيلة مطلوب';
  if (parseExpiryInput(expiryText) == null) {
    return 'الصلاحية غير صحيحة (MM/YYYY)';
  }
  if (quantity <= 0) return 'الكمية يجب أن تكون أكبر من صفر';
  if (costPiasters < 0) return 'سعر الشراء لا يكون سالبًا';
  return null;
}

/// ملخص فاتورة مشتريات لعرضها في القائمة.
class PurchaseInvoiceSummary {
  const PurchaseInvoiceSummary({
    required this.id,
    required this.invoiceNumber,
    required this.invoiceDate,
    required this.totalPiasters,
    required this.paidPiasters,
    required this.itemsCount,
    this.subtotalPiasters = 0,
    this.discountPiasters = 0,
    this.supplierName,
  });

  factory PurchaseInvoiceSummary.fromRow(Map<String, Object?> r) {
    int asInt(String k) => (r[k] as num?)?.toInt() ?? 0;
    final supplier = (r['supplier_name'] as String?)?.trim();
    final total = asInt('total_piasters');
    final subtotal = asInt('subtotal_piasters');
    return PurchaseInvoiceSummary(
      id: asInt('id'),
      invoiceNumber: (r['invoice_number'] as String?) ?? '',
      invoiceDate: (r['invoice_date'] as String?) ?? '',
      subtotalPiasters: subtotal > 0 ? subtotal : total,
      discountPiasters: asInt('discount_piasters'),
      totalPiasters: total,
      paidPiasters: asInt('paid_piasters'),
      itemsCount: asInt('items_count'),
      supplierName: (supplier == null || supplier.isEmpty) ? null : supplier,
    );
  }

  final int id;
  final String invoiceNumber;
  final String invoiceDate;
  final int subtotalPiasters;
  final int discountPiasters;
  final int totalPiasters;
  final int paidPiasters;
  final int itemsCount;
  final String? supplierName;

  int get remainingPiasters => totalPiasters - paidPiasters;
}

/// أرصدة حساب المورد.
class SupplierLedger {
  const SupplierLedger({
    required this.purchases,
    required this.payments,
    required this.returns,
  });

  factory SupplierLedger.fromMap(Map<String, int> m) => SupplierLedger(
    purchases: m['purchases'] ?? 0,
    payments: m['payments'] ?? 0,
    returns: m['returns'] ?? 0,
  );

  final int purchases;
  final int payments;
  final int returns;

  /// موجب = مستحق للمورد ، سالب = رصيد لنا عنده.
  int get balance => purchases - payments - returns;
}

/// سطر في كشف حساب المورد (فاتورة/دفعة/مرتجع).
class SupplierLedgerEntry {
  const SupplierLedgerEntry({
    required this.kind,
    required this.reference,
    required this.occurredAt,
    required this.debitPiasters,
    required this.creditPiasters,
  });

  factory SupplierLedgerEntry.fromRow(Map<String, Object?> r) {
    int asInt(String k) => (r[k] as num?)?.toInt() ?? 0;
    return SupplierLedgerEntry(
      kind: (r['kind'] as String?) ?? 'invoice',
      reference: (r['reference'] as String?) ?? '',
      occurredAt: (r['occurred_at'] as String?) ?? '',
      debitPiasters: asInt('debit_piasters'),
      creditPiasters: asInt('credit_piasters'),
    );
  }

  final String kind;
  final String reference;
  final String occurredAt;
  final int debitPiasters;
  final int creditPiasters;

  bool get isInvoice => kind == 'invoice';
  bool get isPayment => kind == 'payment';
  bool get isReturn => kind == 'return';

  String get kindLabel => switch (kind) {
    'invoice' => 'فاتورة',
    'payment' => 'دفعة',
    'return' => 'مرتجع',
    _ => kind,
  };
}
