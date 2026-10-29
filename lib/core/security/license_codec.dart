import 'dart:convert';
import 'package:crypto/crypto.dart';

/// نتيجة التحقق من مفتاح الترخيص
class LicenseValidationResult {
  const LicenseValidationResult({
    required this.isValid,
    required this.licenseType,
    this.isExpired = false,
    this.isClockManipulated = false,
    this.expiresAt,
    this.remainingDays,
    this.failureReason,
  });

  final bool isValid;
  final String licenseType; // 'LIFETIME' or 'EXPIRING'
  final bool isExpired;
  final bool isClockManipulated;
  final DateTime? expiresAt;
  final int? remainingDays;
  final String? failureReason;

  bool get isLifetime => licenseType == 'LIFETIME';
}

/// خوارزمية التشفير وتوليد والتحقق من مفاتيح ترخيص البرنامج.
///
/// يدعم نوعين من التراخيص:
/// 1. مدى الحياة (LIFETIME): `XXXX-XXXX-XXXX-XXXX`
/// 2. محدد بمدة (EXPIRING): `EXP-YYYYMMDD-XXXX-XXXX-XXXX-XXXX`
///
/// كود دارت خالص (Pure Dart) — بدون أي اعتمادية على واجهات Flutter أو dart:ui
abstract final class LicenseCodec {
  /// المفتاح السري الرئيسي الخاص بالمطور.
  static const String masterSecret = 'PHARM_SECURE_KEY_2026_@#987!';

  /// تنظيف أي كود جهاز أو ماك أدرس وتحويله لشكل قياسي من أحرف وأرقام إنجليزية كبيرة.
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

  /// تنسيق التاريخ بصيغة YYYYMMDD
  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  /// توليد مفتاح ترخيص دائم مدى الحياة:
  /// ينتج كوداً مكوناً من 16 حرفاً: `XXXX-XXXX-XXXX-XXXX`
  static String generateLifetimeKey(String rawMachineCode) {
    final clean = cleanMachineId(rawMachineCode);
    final payload = utf8.encode('$clean:LIFETIME');
    final hmac = Hmac(sha256, utf8.encode(masterSecret));
    final digest = hmac.convert(payload).toString().toUpperCase();
    final rawKey = digest.substring(0, 16);
    return '${rawKey.substring(0, 4)}-${rawKey.substring(4, 8)}-${rawKey.substring(8, 12)}-${rawKey.substring(12, 16)}';
  }

  /// توليد مفتاح ترخيص مؤقت حتى تاريخ محدد:
  /// مثال: `EXP-20261231-XXXX-XXXX-XXXX-XXXX`
  static String generateExpiringKey(String rawMachineCode, DateTime expiresAt) {
    final clean = cleanMachineId(rawMachineCode);
    final dateStr = formatDateKey(expiresAt);
    final payload = utf8.encode('$clean:EXP-$dateStr');
    final hmac = Hmac(sha256, utf8.encode(masterSecret));
    final digest = hmac.convert(payload).toString().toUpperCase();
    final rawKey = digest.substring(0, 16);
    return 'EXP-$dateStr-${rawKey.substring(0, 4)}-${rawKey.substring(4, 8)}-${rawKey.substring(8, 12)}-${rawKey.substring(12, 16)}';
  }

  /// توليد مفتاح لعدد معين من الأيام
  static String generateDaysKey(String rawMachineCode, int days) {
    final target = DateTime.now().add(Duration(days: days));
    return generateExpiringKey(rawMachineCode, target);
  }

  /// توليد مفتاح لعدد معين من الشهور
  static String generateMonthsKey(String rawMachineCode, int months) {
    final now = DateTime.now();
    final target = DateTime(now.year, now.month + months, now.day);
    return generateExpiringKey(rawMachineCode, target);
  }

  /// توليد مفتاح لعدد معين من السنوات
  static String generateYearsKey(String rawMachineCode, int years) {
    final now = DateTime.now();
    final target = DateTime(now.year + years, now.month, now.day);
    return generateExpiringKey(rawMachineCode, target);
  }

  /// توليد كود عام (LIFETIME أو EXPIRING)
  static String generateKey(
    String rawMachineCode, {
    String licenseType = 'LIFETIME',
    DateTime? expiresAt,
  }) {
    if (licenseType == 'EXPIRING' && expiresAt != null) {
      return generateExpiringKey(rawMachineCode, expiresAt);
    }
    return generateLifetimeKey(rawMachineCode);
  }

  /// توليد كود إلغاء / إيقاف ترخيص لجهاز معين (Revocation Kill-Code):
  /// ينتج كوداً بصيغة: REV-XXXX-XXXX-XXXX-XXXX
  static String generateRevocationKey(String rawMachineCode) {
    final clean = cleanMachineId(rawMachineCode);
    final payload = utf8.encode('$clean:REVOKED');
    final hmac = Hmac(sha256, utf8.encode(masterSecret));
    final digest = hmac.convert(payload).toString().toUpperCase();
    final rawKey = digest.substring(0, 16);
    return 'REV-${rawKey.substring(0, 4)}-${rawKey.substring(4, 8)}-${rawKey.substring(8, 12)}-${rawKey.substring(12, 16)}';
  }

  /// التحقق هل الكود المدخل هو كود إلغاء ترخيص لهذا الجهاز
  static bool isRevocationKey(
    String enteredKey,
    List<String> availableMachineIds,
  ) {
    final cleanEntered = cleanKey(enteredKey);
    for (final rawId in availableMachineIds) {
      final cleanId = cleanMachineId(rawId);
      final expected = cleanKey(generateRevocationKey(cleanId));
      if (cleanEntered == expected) return true;
    }
    return false;
  }

  /// فحص تفصيلي لصحة وصلاحية المفتاح
  static LicenseValidationResult verifyKeyDetails(
    String enteredKey,
    List<String> availableMachineIds, {
    DateTime? checkDate,
    DateTime? lastKnownDate,
  }) {
    final now = checkDate ?? DateTime.now();
    final clean = cleanKey(enteredKey);

    // 1. فحص هل هو كود مؤقت يبدأ بـ EXP
    if (clean.startsWith('EXP')) {
      if (clean.length != 27) {
        return const LicenseValidationResult(
          isValid: false,
          licenseType: 'EXPIRING',
          failureReason: 'طول كود التفعيل المؤقت غير صحيح',
        );
      }
      final dateStr = clean.substring(3, 11);
      final sigPart = clean.substring(11);

      final year = int.tryParse(dateStr.substring(0, 4));
      final month = int.tryParse(dateStr.substring(4, 6));
      final day = int.tryParse(dateStr.substring(6, 8));

      if (year == null ||
          month == null ||
          day == null ||
          month < 1 ||
          month > 12 ||
          day < 1 ||
          day > 31) {
        return const LicenseValidationResult(
          isValid: false,
          licenseType: 'EXPIRING',
          failureReason: 'صيغة تاريخ انتهاء الترخيص في الكود غير صالحة',
        );
      }

      final expiresAt = DateTime(year, month, day, 23, 59, 59);

      // فحص التوقيع الرقمي مع المعرفات المتاحة لهذا الجهاز
      var signatureMatched = false;
      for (final id in availableMachineIds) {
        final cleanId = cleanMachineId(id);
        final payload = utf8.encode('$cleanId:EXP-$dateStr');
        final hmac = Hmac(sha256, utf8.encode(masterSecret));
        final digest = hmac.convert(payload).toString().toUpperCase();
        final expectedSig = digest.substring(0, 16);
        if (sigPart == expectedSig) {
          signatureMatched = true;
          break;
        }
      }

      if (!signatureMatched) {
        return const LicenseValidationResult(
          isValid: false,
          licenseType: 'EXPIRING',
          failureReason: 'كود التفعيل غير صالح لهذا الجهاز',
        );
      }

      // فحص التلاعب بالوقت (Clock Rollback)
      if (lastKnownDate != null &&
          now.isBefore(lastKnownDate.subtract(const Duration(hours: 12)))) {
        return LicenseValidationResult(
          isValid: false,
          licenseType: 'EXPIRING',
          isExpired: true,
          isClockManipulated: true,
          expiresAt: expiresAt,
          failureReason: 'تم اكتشاف تلاعب أو تقديم/تأخير في تاريخ ووقت النظام',
        );
      }

      // فحص الانتهاء
      if (now.isAfter(expiresAt)) {
        return LicenseValidationResult(
          isValid: false,
          licenseType: 'EXPIRING',
          isExpired: true,
          expiresAt: expiresAt,
          remainingDays: 0,
          failureReason: 'انتهت فترة صلاحية هذا الترخيص',
        );
      }

      final diff = expiresAt.difference(now);
      final remaining = diff.isNegative ? 0 : diff.inDays + 1;

      return LicenseValidationResult(
        isValid: true,
        licenseType: 'EXPIRING',
        expiresAt: expiresAt,
        remainingDays: remaining,
      );
    }

    // 2. فحص كود مدى الحياة (LIFETIME)
    if (clean.length == 16) {
      for (final id in availableMachineIds) {
        final expected = cleanKey(generateLifetimeKey(id));
        if (clean == expected) {
          return const LicenseValidationResult(
            isValid: true,
            licenseType: 'LIFETIME',
          );
        }
      }
    }

    return const LicenseValidationResult(
      isValid: false,
      licenseType: 'UNKNOWN',
      failureReason: 'كود التفعيل غير صالح لهذا الجهاز',
    );
  }

  /// التحقق السريع من صحة مفتاح التفعيل (للتوافق مع الاستخدامات السابقة).
  static bool verifyKey(
    String enteredKey,
    List<String> availableMachineIds, {
    String licenseType = 'LIFETIME',
  }) {
    final result = verifyKeyDetails(enteredKey, availableMachineIds);
    return result.isValid;
  }
}
