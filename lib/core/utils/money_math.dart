import 'dart:math' as math;

/// عمليات مالية دقيقة بالقرش (أعداد صحيحة فقط — بدون كسور عشرية)
abstract final class MoneyMath {
  /// توزيع مبلغ على أجزاء بالتناسب مع الأوزان
  /// مع ضمان أن مجموع الأجزاء = المبلغ بالضبط (الفرق يُضاف للجزء الأخير).
  static List<int> splitProportionally(int amount, List<int> weights) {
    if (weights.isEmpty) return const [];
    final totalWeight = weights.fold<int>(0, (s, w) => s + w);
    if (totalWeight <= 0 || amount == 0) {
      return List<int>.filled(weights.length, 0);
    }
    final parts = <int>[];
    var allocated = 0;
    for (var i = 0; i < weights.length; i++) {
      if (i == weights.length - 1) {
        parts.add(amount - allocated);
      } else {
        final part = amount * weights[i] ~/ totalWeight;
        parts.add(part);
        allocated += part;
      }
    }
    return parts;
  }

  /// قيمة الاسترداد عند إرجاع [quantity] وحدة من بند دفع العميل فيه [paid] قرشاً
  /// مقابل [totalQty] وحدة، وسبق إرجاع [alreadyReturned] منها.
  ///
  /// الحساب تراكمي:
  ///   refund = ⌊paid × (السابق + الحالي) ÷ الكل⌋ − ⌊paid × السابق ÷ الكل⌋
  /// ← مهما تعددت المرتجعات الجزئية، مجموعها عند إرجاع الكل = المدفوع بالضبط.
  static int refundFor({
    required int paid,
    required int totalQty,
    required int alreadyReturned,
    required int quantity,
  }) {
    if (totalQty <= 0 || quantity <= 0 || paid <= 0) return 0;
    final upTo = math.min(alreadyReturned + quantity, totalQty);
    final before = paid * alreadyReturned ~/ totalQty;
    final after = paid * upTo ~/ totalQty;
    return math.max(0, after - before);
  }
}
