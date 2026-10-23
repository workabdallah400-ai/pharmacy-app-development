import '../../../core/utils/formatters.dart';

int _i(Object? v) => (v as num?)?.round() ?? 0;
int? _iN(Object? v) => (v as num?)?.round();
DateTime? _dt(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// وردية كاشير
class Shift {
  const Shift({
    required this.id,
    required this.number,
    required this.cashierName,
    required this.openedAt,
    required this.openingCashPiasters,
    required this.isOpen,
    this.closedAt,
    this.expectedCashPiasters,
    this.countedCashPiasters,
    this.differencePiasters,
    this.salesPiasters,
    this.refundsPiasters,
    this.invoicesCount,
    this.notes,
  });

  factory Shift.fromRow(Map<String, Object?> r) => Shift(
    id: _i(r['id']),
    number: (r['shift_number'] as String?) ?? '',
    cashierName: (r['cashier_name'] as String?) ?? '',
    openedAt: _dt(r['opened_at']) ?? DateTime.now(),
    closedAt: _dt(r['closed_at']),
    openingCashPiasters: _i(r['opening_cash_piasters']),
    expectedCashPiasters: _iN(r['expected_cash_piasters']),
    countedCashPiasters: _iN(r['counted_cash_piasters']),
    differencePiasters: _iN(r['difference_piasters']),
    salesPiasters: _iN(r['sales_piasters']),
    refundsPiasters: _iN(r['refunds_piasters']),
    invoicesCount: _iN(r['invoices_count']),
    notes: r['notes'] as String?,
    isOpen: r['status'] == 'open',
  );

  final int id;
  final String number;
  final String cashierName;
  final DateTime openedAt;
  final DateTime? closedAt;
  final int openingCashPiasters;

  /// تُملأ عند الإغلاق
  final int? expectedCashPiasters;
  final int? countedCashPiasters;

  /// موجب = زيادة ، سالب = عجز
  final int? differencePiasters;
  final int? salesPiasters;
  final int? refundsPiasters;
  final int? invoicesCount;
  final String? notes;
  final bool isOpen;

  Duration get duration => (closedAt ?? DateTime.now()).difference(openedAt);

  String get durationLabel {
    final h = duration.inHours;
    final m = duration.inMinutes % 60;
    if (h == 0) return '${Fmt.number(m)} دقيقة';
    return '${Fmt.number(h)} ساعة و ${Fmt.number(m)} دقيقة';
  }
}

String differenceLabelOf(int diff) =>
    diff == 0 ? 'مطابق' : (diff > 0 ? 'زيادة' : 'عجز');

/// إيداع / سحب نقدية من الدرج
class CashMovement {
  const CashMovement({
    required this.id,
    required this.isIn,
    required this.amountPiasters,
    required this.reason,
    required this.createdAt,
  });

  factory CashMovement.fromRow(Map<String, Object?> r) => CashMovement(
    id: _i(r['id']),
    isIn: r['type'] == 'in',
    amountPiasters: _i(r['amount_piasters']),
    reason: (r['reason'] as String?) ?? '',
    createdAt: _dt(r['created_at']) ?? DateTime.now(),
  );

  final int id;
  final bool isIn;
  final int amountPiasters;
  final String reason;
  final DateTime createdAt;
}

const List<String> cashOutReasons = [
  'مصروفات نثرية',
  'دفع لمورد',
  'سحب للخزنة',
  'سلفة موظف',
  'أخرى',
];

const List<String> cashInReasons = [
  'تغذية فكة',
  'إيداع من الخزنة',
  'تحصيل مبلغ آجل',
  'أخرى',
];

/// فئة نقدية مصرية (للجرد عند إغلاق الوردية)
class Denomination {
  const Denomination(this.piasters, this.label, {this.isCoin = false});
  final int piasters;
  final String label;
  final bool isCoin;
}

const List<Denomination> egyptianDenominations = [
  Denomination(20000, '200 جنيه'),
  Denomination(10000, '100 جنيه'),
  Denomination(5000, '50 جنيه'),
  Denomination(2000, '20 جنيه'),
  Denomination(1000, '10 جنيه'),
  Denomination(500, '5 جنيه'),
  Denomination(100, '1 جنيه', isCoin: true),
  Denomination(50, '50 قرش', isCoin: true),
  Denomination(25, '25 قرش', isCoin: true),
];

/// إجمالي الجرد بالقرش: {قيمة الفئة: العدد}
int denominationsTotal(Map<int, int> counts) =>
    counts.entries.fold<int>(0, (s, e) => s + e.key * e.value);
