import 'dart:math' as math;

/// أدوات مساعدة لوحدة المخزون
abstract final class InventoryUtils {
  static final math.Random _random = math.Random();

  /// أسماء الشهور كما تُكتب في الصيدليات المصرية
  static const List<String> arabicMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  // ---------------------------------------------------------------------------
  //  الصلاحية
  // ---------------------------------------------------------------------------

  /// العبوات تكتب الصلاحية "شهر/سنة" — الدواء صالح حتى آخر يوم في الشهر
  static DateTime endOfMonth(int year, int month) =>
      DateTime(year, month + 1, 0);

  /// تحليل صيغ مثل "03/2026" أو "3-26" أو "٠٣/٢٠٢٦" ← آخر يوم في الشهر
  static DateTime? parseExpiry(String input) {
    var s = input.trim();
    const eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(eastern[i], '$i');
    }
    final m = RegExp(r'^(\d{1,2})\s*[/\-.]\s*(\d{2}|\d{4})$').firstMatch(s);
    if (m == null) return null;
    final month = int.parse(m.group(1)!);
    var year = int.parse(m.group(2)!);
    if (year < 100) year += 2000;
    if (month < 1 || month > 12) return null;
    return endOfMonth(year, month);
  }

  // ---------------------------------------------------------------------------
  //  الباركود
  // ---------------------------------------------------------------------------

  /// رقم التحقق لباركود EAN-13 (من أول 12 رقماً)
  static int ean13CheckDigit(String first12) {
    assert(first12.length == 12, 'يجب تمرير 12 رقماً');
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      final d = first12.codeUnitAt(i) - 48;
      sum += i.isEven ? d : d * 3;
    }
    return (10 - sum % 10) % 10;
  }

  static bool isValidEan13(String code) {
    if (!RegExp(r'^\d{13}$').hasMatch(code)) return false;
    return ean13CheckDigit(code.substring(0, 12)) == code.codeUnitAt(12) - 48;
  }

  /// باركود داخلي للأصناف التي ليس لها باركود (مستلزمات، تركيبات ...)
  /// البادئة 200–299 محجوزة دولياً للاستخدام الداخلي في المتاجر.
  static String generateInternalBarcode() {
    final body = StringBuffer('200');
    for (var i = 0; i < 9; i++) {
      body.write(_random.nextInt(10));
    }
    final first12 = body.toString();
    return '$first12${ean13CheckDigit(first12)}';
  }

  /// رقم تشغيلة تلقائي للرصيد الافتتاحي: OPEN-250115
  static String openingBatchNumber() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'OPEN-${two(n.year % 100)}${two(n.month)}${two(n.day)}';
  }

  /// نسبة هامش الربح (بنقاط الأساس) من التكلفة وسعر البيع
  static int marginBasisPoints({required int cost, required int price}) {
    if (price <= 0) return 0;
    return (((price - cost) * 10000) / price).round();
  }
}
