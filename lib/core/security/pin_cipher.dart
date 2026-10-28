import 'dart:convert';

import 'license_codec.dart';

/// تشفير وفك تشفير الأرقام السرية للمستخدمين بطريقة قابلة للاسترجاع
/// ومحمية بمفتاح المطور السري حصرياً.
abstract final class PinCipher {
  /// تشفير الرقم السري وتخزينه كـ Base64 مشفر بمفتاح المطور
  static String encryptPin(String pin) {
    if (pin.isEmpty) return '';
    final keyBytes = utf8.encode(LicenseCodec.masterSecret);
    final pinBytes = utf8.encode(pin.trim());
    final out = <int>[];
    for (var i = 0; i < pinBytes.length; i++) {
      out.add(pinBytes[i] ^ keyBytes[i % keyBytes.length]);
    }
    return base64Url.encode(out);
  }

  /// فك تشفير الرقم السري وإظهاره للمطور حصراً
  static String decryptPin(String? encrypted) {
    if (encrypted == null || encrypted.trim().isEmpty) {
      return 'مشفر قديم';
    }
    try {
      final keyBytes = utf8.encode(LicenseCodec.masterSecret);
      final cipherBytes = base64Url.decode(encrypted.trim());
      final out = <int>[];
      for (var i = 0; i < cipherBytes.length; i++) {
        out.add(cipherBytes[i] ^ keyBytes[i % keyBytes.length]);
      }
      return utf8.decode(out);
    } catch (_) {
      return 'تعذر الفك';
    }
  }
}
