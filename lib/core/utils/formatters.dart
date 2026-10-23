import 'package:intl/intl.dart';

/// أدوات تنسيق العملة المصرية (ج.م) والكميات والتواريخ بالعربية
abstract final class Fmt {
  /// true = عرض الأرقام الهندية (١٢٣) — false = الأرقام العربية الغربية (123)
  static bool useArabicDigits = false;

  static const String currencySymbol = 'ج.م';

  static final NumberFormat _money = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _int = NumberFormat('#,##0', 'en_US');

  static const _western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  static const _eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

  /// تحويل الأرقام حسب الإعداد
  static String digits(String input) {
    if (!useArabicDigits) return input;
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(_western[i], _eastern[i]);
    }
    return out.replaceAll('.', '٫').replaceAll(',', '٬');
  }

  /// 12550 قرش ← "125.50 ج.م"
  static String egp(int piasters, {bool withSymbol = true}) {
    final value = _money.format(piasters / 100);
    final text = digits(value);
    return withSymbol ? '$text $currencySymbol' : text;
  }

  /// تحويل نص مُدخل ("125.5" أو "١٢٥٫٥") إلى قروش
  static int parseEgp(String input) {
    var s = input.trim();
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(_eastern[i], _western[i]);
    }
    s = s.replaceAll('٫', '.').replaceAll('٬', '').replaceAll(',', '');
    final value = double.tryParse(s) ?? 0;
    return (value * 100).round();
  }

  static String number(num n) => digits(_int.format(n));

  /// تحويل الأرقام الهندية (١٢٣) إلى غربية (123) قبل التحليل
  static String normalizeDigits(String input) {
    var s = input;
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(_eastern[i], _western[i]);
    }
    return s.replaceAll('٫', '.').replaceAll('٬', '');
  }

  /// تحليل عدد صحيح مُدخل (يقبل ١٢ أو 12)
  static int? parseInt(String input) =>
      int.tryParse(normalizeDigits(input).trim());

  /// النسبة مخزنة بـ "نقاط الأساس": 1250 ← "12.5%"
  static String percent(int basisPoints) {
    final value = basisPoints / 100;
    final text = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
    return '${digits(text)}%';
  }

  /// "12.5" ← 1250 نقطة أساس (نفس منطق parseEgp: ×100)
  static int parsePercentBp(String input) => parseEgp(input);

  /// تحويل القروش لنص قابل للتعديل في حقل إدخال: 12550 ← "125.5"
  static String editableAmount(int piasters) {
    if (piasters % 100 == 0) return (piasters ~/ 100).toString();
    return (piasters / 100).toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  }

  /// عرض الكمية بالوحدتين: 7 شرائط (2 شريط/علبة) ← "3 علبة + 1 شريط"
  static String quantity(
    int subUnits, {
    required int perUnit,
    required String unitName,
    String? subUnitName,
  }) {
    if (perUnit <= 1 || subUnitName == null) {
      return '${number(subUnits)} $unitName';
    }
    final whole = subUnits ~/ perUnit;
    final rest = subUnits % perUnit;
    if (rest == 0) return '${number(whole)} $unitName';
    if (whole == 0) return '${number(rest)} $subUnitName';
    return '${number(whole)} $unitName + ${number(rest)} $subUnitName';
  }

  /// "2025-03-14" ← "14 مارس 2025"
  static String date(String isoDate) {
    final d = DateTime.tryParse(isoDate);
    if (d == null) return isoDate;
    return digits(DateFormat('d MMMM y', 'ar_EG').format(d));
  }

  /// صيغة الصلاحية المعتادة على العبوات المصرية: "03/2026"
  static String expiry(String isoDate) {
    final d = DateTime.tryParse(isoDate);
    if (d == null) return isoDate;
    return digits('${d.month.toString().padLeft(2, '0')}/${d.year}');
  }

  static String dayName(DateTime d) =>
      DateFormat('EEEE، d MMMM y', 'ar_EG').format(d);

  static String time(DateTime d) =>
      digits(DateFormat('hh:mm:ss a', 'ar_EG').format(d));

  /// عدد الأيام المتبقية على الانتهاء (سالب = منتهي)
  static int daysUntil(String isoDate) {
    final d = DateTime.tryParse(isoDate);
    if (d == null) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return d.difference(today).inDays;
  }
}
