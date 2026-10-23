import 'dart:math' as math;

import '../../../core/utils/formatters.dart';

enum DiscountType {
  amount('مبلغ (ج.م)'),
  percent('نسبة (%)');

  const DiscountType(this.label);
  final String label;
}

/// خصم على صنف أو على الفاتورة كاملة.
/// - amount: [value] بالقرش
/// - percent: [value] بنقاط الأساس (1000 = 10%) لتجنب الكسور العشرية
class Discount {
  const Discount.none() : type = DiscountType.amount, value = 0;

  const Discount.amount(int piasters)
    : type = DiscountType.amount,
      value = piasters;

  const Discount.percent(int basisPoints)
    : type = DiscountType.percent,
      value = basisPoints;

  final DiscountType type;
  final int value;

  static const int maxBasisPoints = 10000; // 100%

  bool get isNone => value <= 0;

  /// قيمة الخصم الفعلية بالقرش على مبلغ [base] — لا تتجاوز المبلغ نفسه
  int applyTo(int base) {
    if (base <= 0 || value <= 0) return 0;
    final raw = type == DiscountType.amount
        ? value
        : (base * math.min(value, maxBasisPoints) / maxBasisPoints).round();
    return math.min(math.max(raw, 0), base);
  }

  /// "10%" أو "5.00 ج.م"
  String get label =>
      type == DiscountType.percent ? Fmt.percent(value) : Fmt.egp(value);

  @override
  bool operator ==(Object other) =>
      other is Discount && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);
}
