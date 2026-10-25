/// تطبيع نص عربي/إنجليزي للبحث:
/// - إزالة التشكيل والتطويل
/// - توحيد الألف (أ إ آ ← ا) والتاء المربوطة (ة ← ه) والياء (ى ← ي)
/// - تحويل الأرقام الهندية إلى إنجليزية
/// - تصغير الحروف اللاتينية وحذف الترقيم الزائد
///
/// نفس التطبيع يُستخدم في بناء فهرس البحث (FTS5) وفي تجهيز استعلام المستخدم،
/// حتى يجد «اسبرين» صنف «أسبرين» ويكتب «٨١» فيجد «81».
String normalizeArabicText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if ((rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 || // ألف خنجرية
        rune == 0x0640) {
      // تطويل
      continue;
    }
    switch (rune) {
      case 0x0622 || 0x0623 || 0x0625: // آ أ إ
        buffer.write('ا');
      case 0x0629: // ة
        buffer.write('ه');
      case 0x0649: // ى
        buffer.write('ي');
      case 0x0660 || 0x0661 || 0x0662 || 0x0663 || 0x0664:
      case 0x0665 || 0x0666 || 0x0667 || 0x0668 || 0x0669:
        buffer.writeCharCode(rune - 0x0660 + 0x30);
      case 0x06F0 || 0x06F1 || 0x06F2 || 0x06F3 || 0x06F4:
      case 0x06F5 || 0x06F6 || 0x06F7 || 0x06F8 || 0x06F9:
        buffer.writeCharCode(rune - 0x06F0 + 0x30);
      default:
        final ch = String.fromCharCode(rune).toLowerCase();
        final code = ch.codeUnitAt(0);
        final isWord =
            (code >= 0x0621 && code <= 0x064A) ||
            (code >= 0x30 && code <= 0x39) ||
            (code >= 0x61 && code <= 0x7A);
        buffer.write(isWord ? ch : ' ');
    }
  }
  return buffer.toString().trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// نص فهرس البحث لصنف: الاسم + المادة الفعالة + الشركة + الباركود بعد التطبيع.
String buildProductSearchBody({
  required String name,
  String? genericName,
  String? manufacturer,
  String? barcode,
}) {
  final parts = <String>[];
  for (final value in [name, genericName, manufacturer, barcode]) {
    final normalized = normalizeArabicText(value ?? '');
    if (normalized.isNotEmpty) parts.add(normalized);
  }
  return parts.join(' ');
}

/// يحوّل استعلام المستخدم إلى صيغة FTS5 بادئة لكل كلمة.
///
/// مثال: «باناد اكسترا» ← `"باناد"* AND "اكسترا"*` — فيطابق أي كلمة تبدأ
/// بالكلمات المكتوبة بأي ترتيب. يعيد null إذا لم يتبقَّ نص صالح للبحث.
String? buildFtsQuery(String input) {
  final normalized = normalizeArabicText(input);
  if (normalized.isEmpty) return null;
  final tokens = normalized.split(' ').where((t) => t.isNotEmpty);
  final parts = [
    for (final token in tokens) '"${token.replaceAll('"', '""')}"*',
  ];
  if (parts.isEmpty) return null;
  return parts.join(' AND ');
}
