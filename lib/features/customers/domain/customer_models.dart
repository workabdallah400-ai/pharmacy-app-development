/// نماذج العملاء والبيع الآجل — كل المبالغ بالقرش.
library;

/// عميل الصيدلية مع رصيده الحالي (موجب = مديونية عليه).
class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.creditLimitPiasters,
    required this.balancePiasters,
    this.phone,
    this.address,
    this.notes,
    this.isActive = true,
    this.lastActivity,
  });

  factory Customer.fromRow(Map<String, Object?> r) {
    int asInt(String k) => (r[k] as num?)?.toInt() ?? 0;
    String? clean(String k) {
      final v = (r[k] as String?)?.trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return Customer(
      id: asInt('id'),
      name: (r['name'] as String?) ?? '',
      phone: clean('phone'),
      address: clean('address'),
      notes: clean('notes'),
      creditLimitPiasters: asInt('credit_limit_piasters'),
      balancePiasters: asInt('balance_piasters'),
      isActive: asInt('is_active') == 1,
      lastActivity: clean('last_activity'),
    );
  }

  final int id;
  final String name;
  final String? phone;
  final String? address;
  final String? notes;

  /// 0 = بلا حد ائتمان.
  final int creditLimitPiasters;

  /// الرصيد الحالي: موجب = عليه، سالب = له.
  final int balancePiasters;
  final bool isActive;
  final String? lastActivity;

  bool get hasDebt => balancePiasters > 0;
  bool get hasCredit => balancePiasters < 0;
  bool get hasLimit => creditLimitPiasters > 0;

  /// المتاح من الحد الائتماني (`null` إن كان بلا حد).
  int? get availableCreditPiasters =>
      hasLimit ? creditLimitPiasters - balancePiasters : null;

  /// رسالة رفض إن كانت الفاتورة ستتجاوز الحد، وإلا null.
  String? checkCreditLimit(int invoicePiasters) {
    if (invoicePiasters <= 0) return null;
    final available = availableCreditPiasters;
    if (available == null) return null;
    if (invoicePiasters > available) {
      return 'الحد الائتماني للعميل $name لا يكفي — المتاح '
          '${(available < 0 ? 0 : available) / 100} ج.م';
    }
    return null;
  }
}

/// سطر في كشف حساب العميل.
class CustomerLedgerEntry {
  const CustomerLedgerEntry({
    required this.id,
    required this.kind,
    required this.amountPiasters,
    required this.createdAt,
    this.reference,
    this.note,
  });

  factory CustomerLedgerEntry.fromRow(Map<String, Object?> r) {
    final ref = (r['reference'] as String?)?.trim();
    final note = (r['note'] as String?)?.trim();
    return CustomerLedgerEntry(
      id: (r['id'] as num?)?.toInt() ?? 0,
      kind: (r['kind'] as String?) ?? 'adjustment',
      amountPiasters: (r['amount_piasters'] as num?)?.toInt() ?? 0,
      reference: (ref == null || ref.isEmpty) ? null : ref,
      note: (note == null || note.isEmpty) ? null : note,
      createdAt: (r['created_at'] as String?) ?? '',
    );
  }

  final int id;
  final String kind;

  /// موجب = مديونية جديدة، سالب = سداد/مرتجع.
  final int amountPiasters;
  final String? reference;
  final String? note;
  final String createdAt;

  bool get isSale => kind == 'sale';
  bool get isPayment => kind == 'payment';
  bool get isReturn => kind == 'return';

  String get kindLabel => switch (kind) {
    'sale' => 'فاتورة آجلة',
    'payment' => 'سداد',
    'return' => 'مرتجع',
    'adjustment' => 'تسوية',
    _ => kind,
  };
}

/// إجماليات حساب العميل.
class CustomerLedger {
  const CustomerLedger({this.sales = 0, this.payments = 0, this.returns = 0});

  factory CustomerLedger.fromMap(Map<String, int> m) => CustomerLedger(
    sales: m['sales'] ?? 0,
    payments: m['payments'] ?? 0,
    returns: m['returns'] ?? 0,
  );

  /// إجمالي الفواتير الآجلة (موجب).
  final int sales;

  /// إجمالي المسدد.
  final int payments;

  /// إجمالي ما خُصم من الحساب بالمرتجعات.
  final int returns;

  int get balance => sales - payments - returns;
}

/// أعلى حد ائتمان مسموح به (1,000,000 ج.م) — حماية من الأخطاء المطبعية.
const int maxCreditLimitPiasters = 100000000;

/// أعلى مبلغ لحركة حساب عميل (99,999.99 ج.م).
const int maxCustomerAmountPiasters = 9999999;
