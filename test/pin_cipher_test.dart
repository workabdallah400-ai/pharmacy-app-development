import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/security/pin_cipher.dart';

void main() {
  group('PinCipher Tests', () {
    test('encrypts and decrypts PIN correctly', () {
      const pins = ['1234', '0000', '98765432', '5678', '112233'];
      for (final pin in pins) {
        final encrypted = PinCipher.encryptPin(pin);
        expect(encrypted, isNotEmpty);
        expect(encrypted, isNot(equals(pin))); // Must not be plaintext

        final decrypted = PinCipher.decryptPin(encrypted);
        expect(decrypted, equals(pin));
      }
    });

    test('handles empty or null safely', () {
      expect(PinCipher.encryptPin(''), isEmpty);
      expect(PinCipher.decryptPin(null), equals('مشفر قديم'));
      expect(PinCipher.decryptPin(''), equals('مشفر قديم'));
      expect(PinCipher.decryptPin('invalid base64!@#'), equals('تعذر الفك'));
    });
  });
}
