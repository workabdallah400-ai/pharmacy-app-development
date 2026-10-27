import 'package:flutter/painting.dart';

import '../../../core/database/db_models.dart';
import '../../../core/database/sales_dao.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/money_math.dart';

int _i(Object? v) => (v as num?)?.round() ?? 0;
int _perUnit(Object? v) => _i(v) < 1 ? 1 : _i(v);
DateTime _dt(Object? v) =>
    DateTime.tryParse((v as String?) ?? '') ?? DateTime.now();

/// حالة الفاتورة
enum SaleState {
  completed('مكتملة'),
  partial('مرتجع جزئي'),
  returned('مرتجعة بالكامل');

  const SaleState(this.label);
  final String label;

  /// لون الحالة حسب وضع العرض الحالي (داكن/فاتح)
  Color get color => switch (this) {
    SaleState.completed => AppColors.success,
    SaleState.partial => AppColors.warning,
    SaleState.returned => AppColors.danger,
  };

  static SaleState of({required String? status, required int returnsCount}) {
    if (status == 'returned') return returned;
    return returnsCount > 0 ? partial : completed;
  }
}

/// صف في قائمة الفواتير
class SaleSummary {
  const SaleSummary({
    required this.id,
    required this.invoiceNumber,
    required this.createdAt,
    required this.totalPiasters,
    required this.returnedPiasters,
    required this.discountPiasters,
    required this.paymentMethod,
    required this.productsCount,
    required this.returnsCount,
    required this.state,
    this.customerName,
  });

  factory SaleSummary.fromRow(Map<String, Object?> r) {
    final returnsCount = _i(r['returns_count']);
    return SaleSummary(
      id: _i(r['id']),
      invoiceNumber: (r['invoice_number'] as String?) ?? '',
      createdAt: _dt(r['created_at']),
      totalPiasters: _i(r['total_piasters']),
      returnedPiasters: _i(r['returned_piasters']),
      discountPiasters:
          _i(r['items_discount_piasters']) + _i(r['discount_piasters']),
      paymentMethod: PaymentMethod.fromCode(r['payment_method'] as String?),
      customerName: r['customer_name'] as String?,
      productsCount: _i(r['products_count']),
      returnsCount: returnsCount,
      state: SaleState.of(
        status: r['status'] as String?,
        returnsCount: returnsCount,
      ),
    );
  }

  final int id;
  final String invoiceNumber;
  final DateTime createdAt;
  final int totalPiasters;
  final int returnedPiasters;
  final int discountPiasters;
  final PaymentMethod paymentMethod;
  final String? customerName;
  final int productsCount;
  final int returnsCount;
  final SaleState state;

  int get netPiasters => totalPiasters - returnedPiasters;
}

/// بند بيع (سطر لكل تشغيلة صُرف منها الصنف)
class SaleLine {
  const SaleLine({
    required this.id,
    required this.productId,
    required this.productName,
    required this.batchId,
    required this.batchNumber,
    required this.expiryDate,
    required this.quantity,
    required this.unitPricePiasters,
    required this.discountPiasters,
    required this.lineTotalPiasters,
    required this.paidPiasters,
    required this.returnedQuantity,
    required this.refundedPiasters,
    required this.perUnit,
    required this.unitName,
    this.subUnitName,
    this.genericName,
  });

  factory SaleLine.fromRow(
    Map<String, Object?> r, {
    required int paidPiasters,
  }) => SaleLine(
    id: _i(r['id']),
    productId: _i(r['product_id']),
    productName: (r['product_name'] as String?) ?? '',
    genericName: r['generic_name'] as String?,
    batchId: _i(r['batch_id']),
    batchNumber: (r['batch_number'] as String?) ?? '',
    expiryDate: (r['expiry_date'] as String?) ?? '',
    quantity: _i(r['quantity']),
    unitPricePiasters: _i(r['unit_price_piasters']),
    discountPiasters: _i(r['discount_piasters']),
    lineTotalPiasters: _i(r['line_total_piasters']),
    paidPiasters: paidPiasters,
    returnedQuantity: _i(r['returned_quantity']),
    refundedPiasters: _i(r['refunded_piasters']),
    perUnit: _perUnit(r['sub_units_per_unit']),
    unitName: (r['unit_name'] as String?) ?? 'وحدة',
    subUnitName: r['sub_unit_name'] as String?,
  );

  /// معرّف بند البيع (sale_items.id)
  final int id;
  final int productId;
  final String productName;
  final String? genericName;
  final int batchId;
  final String batchNumber;
  final String expiryDate;

  /// بالوحدة الصغرى
  final int quantity;
  final int unitPricePiasters;

  /// خصم الصنف
  final int discountPiasters;

  /// بعد خصم الصنف
  final int lineTotalPiasters;

  /// ما دفعه العميل فعلياً لهذا البند (بعد نصيبه من خصم الفاتورة)
  final int paidPiasters;

  final int returnedQuantity;
  final int refundedPiasters;
  final int perUnit;
  final String unitName;
  final String? subUnitName;

  int get remainingQuantity => quantity - returnedQuantity;
  bool get isFullyReturned => remainingQuantity <= 0;
  bool get isBatchExpired => Fmt.daysUntil(expiryDate) < 0;

  String formatQuantity(int q) => Fmt.quantity(
    q,
    perUnit: perUnit,
    unitName: unitName,
    subUnitName: perUnit > 1 ? subUnitName : null,
  );
}

/// سطر في الإيصال المطبوع — يجمع تشغيلات نفس الصنف في سطر واحد
class ReceiptLine {
  const ReceiptLine({
    required this.productId,
    required this.productName,
    required this.subQuantity,
    required this.discountPiasters,
    required this.netPiasters,
    required this.perUnit,
    required this.unitName,
    this.subUnitName,
  });

  factory ReceiptLine.of(SaleLine l) => ReceiptLine(
    productId: l.productId,
    productName: l.productName,
    subQuantity: l.quantity,
    discountPiasters: l.discountPiasters,
    netPiasters: l.lineTotalPiasters,
    perUnit: l.perUnit,
    unitName: l.unitName,
    subUnitName: l.subUnitName,
  );

  final int productId;
  final String productName;
  final int subQuantity;
  final int discountPiasters;
  final int netPiasters;
  final int perUnit;
  final String unitName;
  final String? subUnitName;

  ReceiptLine merge(SaleLine l) => ReceiptLine(
    productId: productId,
    productName: productName,
    subQuantity: subQuantity + l.quantity,
    discountPiasters: discountPiasters + l.discountPiasters,
    netPiasters: netPiasters + l.lineTotalPiasters,
    perUnit: perUnit,
    unitName: unitName,
    subUnitName: subUnitName,
  );

  String get quantityLabel => Fmt.quantity(
    subQuantity,
    perUnit: perUnit,
    unitName: unitName,
    subUnitName: perUnit > 1 ? subUnitName : null,
  );
}

/// بند في إيصال مرتجع
class ReturnRecordItem {
  const ReturnRecordItem({
    required this.saleItemId,
    required this.productName,
    required this.batchNumber,
    required this.quantity,
    required this.refundPiasters,
    required this.restocked,
    required this.perUnit,
    required this.unitName,
    this.subUnitName,
  });

  factory ReturnRecordItem.fromRow(Map<String, Object?> r) => ReturnRecordItem(
    saleItemId: _i(r['sale_item_id']),
    productName: (r['product_name'] as String?) ?? '',
    batchNumber: (r['batch_number'] as String?) ?? '',
    quantity: _i(r['quantity']),
    refundPiasters: _i(r['refund_piasters']),
    restocked: _i(r['restocked']) == 1,
    perUnit: _perUnit(r['sub_units_per_unit']),
    unitName: (r['unit_name'] as String?) ?? 'وحدة',
    subUnitName: r['sub_unit_name'] as String?,
  );

  final int saleItemId;
  final String productName;
  final String batchNumber;
  final int quantity;
  final int refundPiasters;
  final bool restocked;
  final int perUnit;
  final String unitName;
  final String? subUnitName;

  String get quantityLabel => Fmt.quantity(
    quantity,
    perUnit: perUnit,
    unitName: unitName,
    subUnitName: perUnit > 1 ? subUnitName : null,
  );
}

/// عملية مرتجع مسجلة
class ReturnRecord {
  const ReturnRecord({
    required this.id,
    required this.returnNumber,
    required this.createdAt,
    required this.refundPiasters,
    required this.refundMethod,
    required this.items,
    this.reason,
    this.notes,
  });

  final int id;
  final String returnNumber;
  final DateTime createdAt;
  final int refundPiasters;
  final PaymentMethod refundMethod;
  final String? reason;
  final String? notes;
  final List<ReturnRecordItem> items;
}

/// الفاتورة كاملة: الرأس + البنود + المرتجعات
class SaleDetails {
  const SaleDetails({
    required this.id,
    required this.invoiceNumber,
    required this.createdAt,
    required this.subtotalPiasters,
    required this.itemsDiscountPiasters,
    required this.invoiceDiscountPiasters,
    required this.totalPiasters,
    required this.tenderedPiasters,
    required this.changePiasters,
    required this.returnedPiasters,
    required this.paymentMethod,
    required this.status,
    required this.lines,
    required this.returns,
    this.customerName,
    this.notes,
  });

  factory SaleDetails.fromRaw(SaleDetailsRaw raw) {
    final s = raw.sale;

    // نصيب كل بند من خصم الفاتورة — نفس الحساب المستخدم في processReturn
    final shares = MoneyMath.splitProportionally(_i(s['discount_piasters']), [
      for (final r in raw.lines) _i(r['line_total_piasters']),
    ]);
    final lines = [
      for (var i = 0; i < raw.lines.length; i++)
        SaleLine.fromRow(
          raw.lines[i],
          paidPiasters: _i(raw.lines[i]['line_total_piasters']) - shares[i],
        ),
    ];

    final itemsByReturn = <int, List<ReturnRecordItem>>{};
    for (final r in raw.returnItems) {
      (itemsByReturn[_i(r['return_id'])] ??= []).add(
        ReturnRecordItem.fromRow(r),
      );
    }
    final returns = [
      for (final r in raw.returns)
        ReturnRecord(
          id: _i(r['id']),
          returnNumber: (r['return_number'] as String?) ?? '',
          createdAt: _dt(r['created_at']),
          refundPiasters: _i(r['refund_piasters']),
          refundMethod: PaymentMethod.fromCode(r['refund_method'] as String?),
          reason: r['reason'] as String?,
          notes: r['notes'] as String?,
          items: itemsByReturn[_i(r['id'])] ?? const [],
        ),
    ];

    return SaleDetails(
      id: _i(s['id']),
      invoiceNumber: (s['invoice_number'] as String?) ?? '',
      createdAt: _dt(s['created_at']),
      subtotalPiasters: _i(s['subtotal_piasters']),
      itemsDiscountPiasters: _i(s['items_discount_piasters']),
      invoiceDiscountPiasters: _i(s['discount_piasters']),
      totalPiasters: _i(s['total_piasters']),
      tenderedPiasters: _i(s['paid_piasters']),
      changePiasters: _i(s['change_piasters']),
      returnedPiasters: _i(s['returned_piasters']),
      paymentMethod: PaymentMethod.fromCode(s['payment_method'] as String?),
      customerName: s['customer_name'] as String?,
      notes: s['notes'] as String?,
      status: (s['status'] as String?) ?? 'completed',
      lines: lines,
      returns: returns,
    );
  }

  final int id;
  final String invoiceNumber;
  final DateTime createdAt;
  final int subtotalPiasters;
  final int itemsDiscountPiasters;
  final int invoiceDiscountPiasters;
  final int totalPiasters;

  /// المبلغ الذي سلّمه العميل
  final int tenderedPiasters;
  final int changePiasters;
  final int returnedPiasters;
  final PaymentMethod paymentMethod;
  final String? customerName;
  final String? notes;
  final String status;
  final List<SaleLine> lines;
  final List<ReturnRecord> returns;

  SaleState get state =>
      SaleState.of(status: status, returnsCount: returns.length);

  int get netPiasters => totalPiasters - returnedPiasters;
  int get totalDiscountPiasters =>
      itemsDiscountPiasters + invoiceDiscountPiasters;

  /// عدد الأيام منذ البيع (بالتاريخ وليس بالساعات)
  int get daysSinceSale {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final saleDay = DateTime(createdAt.year, createdAt.month, createdAt.day);
    return today.difference(saleDay).inDays;
  }

  bool get canReturn =>
      state != SaleState.returned && lines.any((l) => l.remainingQuantity > 0);

  /// أقصى ما يمكن رده للعميل الآن
  int get refundablePiasters =>
      lines.fold(0, (s, l) => s + (l.paidPiasters - l.refundedPiasters));

  /// أسطر الإيصال (تجميع تشغيلات الصنف الواحد)
  List<ReceiptLine> get receiptLines {
    final byProduct = <int, ReceiptLine>{};
    for (final l in lines) {
      byProduct.update(
        l.productId,
        (e) => e.merge(l),
        ifAbsent: () => ReceiptLine.of(l),
      );
    }
    return byProduct.values.toList(growable: false);
  }

  ReturnRecord? returnById(int id) {
    for (final r in returns) {
      if (r.id == id) return r;
    }
    return null;
  }
}
