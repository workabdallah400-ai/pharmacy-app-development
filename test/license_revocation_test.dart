import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/security/license_codec.dart';
import 'package:pharmacy_pos/core/security/license_service.dart';

void main() {
  group('License Revocation Tests', () {
    test('generateRevocationKey يولد كود يبدأ بـ REV ويطابق بصمة الجهاز', () {
      const machineId = 'PH-F496-344D-5FA3';
      final revKey = LicenseCodec.generateRevocationKey(machineId);

      expect(revKey.startsWith('REV-'), isTrue);
      expect(
        LicenseCodec.isRevocationKey(revKey, const ['F496344D5FA3']),
        isTrue,
      );
      expect(
        LicenseCodec.isRevocationKey(revKey, const ['ANOTHER_DEVICE_123']),
        isFalse,
      );
    });

    test('LicenseInfo مع isRevoked يعيد canAccessApp = false', () {
      const info = LicenseInfo(
        isActivated: true,
        primaryMachineId: 'PH-F496-344D-5FA3',
        isRevoked: true,
      );

      expect(info.canAccessApp, isFalse);
      expect(info.statusDescription, contains('إيقاف أو إلغاء ترخيص'));
    });
  });
}
