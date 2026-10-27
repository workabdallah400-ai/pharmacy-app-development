import 'dart:convert';
import 'package:crypto/crypto.dart';

/// خوارزمية التشفير وتوليد والتحقق من مفاتيح ترخيص البرنامج.
///
/// كود دارت خالص (Pure Dart) — بدون أي اعتمادية على واجهات Flutter أو dart:ui
/// ليعمل داخل التطبيق وفي أدوات سطر الأوامر والاختبارات بسلاسة.
abstract final class LicenseCodec {
  /// المفتاح السري الرئيسي الخاص بالمطور.
  static const String masterSecret = 'PHARM_SECURE_KEY_2026_@#987!';

  /// تنظيف أي كود جهاز أو ماك أدرس وتحويله لشكل قياسي من أحرف وأرقام إنجليزية كبيرة.
  /// يتجاهل بادئة "PH-" أو "PHARM-" والشرطات والنقاط والمسافات.
  static String cleanMachineId(String input) {
    var s = input.trim().toUpperCase();
    if (s.startsWith('PHARM-')) {
      s = s.substring(6);
    } else if (s.startsWith('PH-')) {
      s = s.substring(3);
    }
    return s.replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  /// تنسيق كود الجهاز كـ كود أنيق يسهل نسخه وقراءته للعميل:
  /// مثال: `PH-F496-344D-5FA3`
  static String formatDisplay(String raw) {
    final clean = cleanMachineId(raw);
    if (clean.length < 8) return 'PH-$clean';
    final buffer = StringBuffer('PH-');
    for (var i = 0; i < clean.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write('-');
      buffer.write(clean[i]);
    }
    return buffer.toString();
  }

  /// تنظيف وتجهيز مفتاح التفعيل المدخل (إزالة الشرطات والمسافات).
  static String cleanKey(String key) {
    return key.trim().replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  }

  /// توليد مفتاح التفعيل المربوط بكود الجهاز:
  /// ينتج كوداً مكوناً من 16 حرفاً في 4 مجموعات: `XXXX-XXXX-XXXX-XXXX`
  static String generateKey(
    String rawMachineCode, {
    String licenseType = 'LIFETIME',
  }) {
    final clean = cleanMachineId(rawMachineCode);
    final payload = utf8.encode('$clean:$licenseType');
    final hmac = Hmac(sha256, utf8.encode(masterSecret));
    final digest = hmac.convert(payload).toString().toUpperCase();
    final rawKey = digest.substring(0, 16);
    return '${rawKey.substring(0, 4)}-${rawKey.substring(4, 8)}-${rawKey.substring(8, 12)}-${rawKey.substring(12, 16)}';
  }

  /// التحقق من صحة مفتاح التفعيل بالنسبة لأي من معرّفات هذا الجهاز.
  static bool verifyKey(
    String enteredKey,
    List<String> availableMachineIds, {
    String licenseType = 'LIFETIME',
  }) {
    final cleanEntered = cleanKey(enteredKey);
    if (cleanEntered.length != 16) return false;

    for (final id in availableMachineIds) {
      final expected = cleanKey(generateKey(id, licenseType: licenseType));
      if (cleanEntered == expected) {
        return true;
      }
    }
    return false;
  }
}
