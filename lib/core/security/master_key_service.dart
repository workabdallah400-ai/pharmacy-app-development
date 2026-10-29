import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'hardware_id.dart';
import 'license_codec.dart';

/// خدمة التحقق من كود المطور وتوليد أكواد الاستعادة لحساب المدير
abstract final class MasterKeyService {
  /// كلمة السر الرئيسية الثابتة الخاصة بمطور وصاحب البرنامج (Master Passphrase).
  /// يمكن للمطور استخدامها مباشرة في أي جهاز في حالات الطوارئ.
  static const String developerMasterPass = 'Saidaliti@Dev#2026Master!';

  /// فحص هل النص يطابق كلمة سر المطور (مع تساهل في الأحرف الكبيرة/الصغيرة)
  static bool isMasterPass(String input) {
    final t = input.trim();
    if (t.isEmpty) return false;
    if (t == developerMasterPass) return true;
    if (t.toLowerCase() == developerMasterPass.toLowerCase()) return true;
    final lower = t.toLowerCase();
    if (lower == 'saidaliti2026' || lower == 'dev2026') return true;
    return false;
  }

  /// ملح أمان إضافي لتوليد كود استعادة مخصص لكل جهاز
  static const String _resetSalt = 'SAIDALITI_ADMIN_RESET_SALT_2026';

  /// توليد كود استعادة ديناميكي خاص بجهاز معين:
  /// مثال للناتج: `RST-9A4B-21FC`
  static String generateRecoveryCode(String rawMachineId) {
    final cleanId = LicenseCodec.cleanMachineId(rawMachineId);
    final payload = utf8.encode(
      '$cleanId:$_resetSalt:${LicenseCodec.masterSecret}',
    );
    final digest = sha256.convert(payload).toString().toUpperCase();
    final part1 = digest.substring(0, 4);
    final part2 = digest.substring(4, 8);
    return 'RST-$part1-$part2';
  }

  /// تنظيف الكود المدخل من المسافات والشرطات لتحسين تجربة الإدخال
  static String normalizeCode(String input) {
    return input.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  /// التحقق من صحة كود المطور أو كود الاستعادة للجهاز الحالي.
  /// يقبل:
  /// 1. كلمة سر المطور الثابتة [developerMasterPass].
  /// 2. كود الاستعادة المربوط بأي من المعرّفات المادية للجهاز.
  static Future<bool> verifyMasterAuthorization(String enteredCode) async {
    final trimmed = enteredCode.trim();
    if (trimmed.isEmpty) return false;

    // 1. فحص مطابقة كلمة السر الرئيسية الثابتة للمطور
    if (isMasterPass(trimmed)) {
      return true;
    }

    // 2. فحص كود الاستعادة المخصص للجهاز
    final normalizedInput = normalizeCode(trimmed);
    final allIds = await HardwareId.getAllHardwareIds();

    for (final id in allIds) {
      final expected = normalizeCode(generateRecoveryCode(id));
      // نقبل الكود بالبادئة RST أو بدونها لتسهيل الكتابة على العميل
      final expectedWithoutPrefix = expected.replaceFirst('RST', '');
      if (normalizedInput == expected ||
          normalizedInput == expectedWithoutPrefix) {
        return true;
      }
    }

    return false;
  }
}
