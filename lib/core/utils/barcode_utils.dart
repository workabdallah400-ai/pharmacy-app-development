/// أدوات الباركود الداخلي للصيدلية.
///
/// الأصناف التي لا تحمل باركودًا من الشركة (كثير من الأدوية المصرية والعملات
/// الكبيرة) تحتاج كودًا داخليًا ليُطبع على الملصق ويُقرأ بالماسح.
library;

/// بادئة الباركود الداخلي — «29» لا تُستخدم في باركودات EAN المصرية عادةً.
const String internalBarcodePrefix = '29';

/// أقصى معرّف يمكن تمثيله (6 أرقام) ← 8 أرقام إجمالًا.
const int maxInternalBarcodeProductId = 999999;

/// باركود داخلي ثابت مشتق من معرّف الصنف: `29` + 6 أرقام (مثل 29000123).
///
/// ثابت لا يتغير بتغير الاسم أو السعر، وفريد لكل صنف، ويعمل مع Code-128
/// المستخدم في طباعة الملصقات.
String? internalBarcodeFor(int productId) {
  if (productId <= 0 || productId > maxInternalBarcodeProductId) return null;
  return '$internalBarcodePrefix${productId.toString().padLeft(6, '0')}';
}

/// هل الكود من النوع الداخلي الذي تولّده الصيدلية؟
bool isInternalBarcode(String code) {
  final value = code.trim();
  if (value.length != 8 || !value.startsWith(internalBarcodePrefix)) {
    return false;
  }
  return int.tryParse(value.substring(internalBarcodePrefix.length)) != null;
}
