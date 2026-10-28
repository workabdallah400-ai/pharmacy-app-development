import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/security/license_codec.dart';

void main() {
  group('Time-Limited License Codec Tests', () {
    const testMachineId = 'PH-F496-344D-5FA3';
    const altMachineId = 'PH-1122-3344-5566';

    test('generates and verifies Lifetime license', () {
      final key = LicenseCodec.generateLifetimeKey(testMachineId);
      expect(
        key,
        matches(r'^[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}$'),
      );

      final result = LicenseCodec.verifyKeyDetails(key, [testMachineId]);
      expect(result.isValid, isTrue);
      expect(result.isLifetime, isTrue);
      expect(result.isExpired, isFalse);
    });

    test('generates and verifies Expiring license for future date', () {
      final futureDate = DateTime.now().add(const Duration(days: 30));
      final key = LicenseCodec.generateExpiringKey(testMachineId, futureDate);

      expect(key.startsWith('EXP-'), isTrue);

      final result = LicenseCodec.verifyKeyDetails(key, [testMachineId]);
      expect(result.isValid, isTrue);
      expect(result.isLifetime, isFalse);
      expect(result.isExpired, isFalse);
      expect(result.remainingDays, inInclusiveRange(29, 31));
    });

    test('detects expired license when date is in the past', () {
      final pastDate = DateTime(2025, 1, 1);
      final key = LicenseCodec.generateExpiringKey(testMachineId, pastDate);

      final result = LicenseCodec.verifyKeyDetails(key, [
        testMachineId,
      ], checkDate: DateTime(2026, 1, 1));
      expect(result.isValid, isFalse);
      expect(result.isExpired, isTrue);
    });

    test('detects tamper attempt if date in key is modified', () {
      final key = LicenseCodec.generateDaysKey(testMachineId, 10);
      // Change the date in the key manually:
      final tamperedKey = key.replaceFirst('EXP-20', 'EXP-29');

      final result = LicenseCodec.verifyKeyDetails(tamperedKey, [
        testMachineId,
      ]);
      expect(result.isValid, isFalse);
      expect(result.failureReason, contains('غير صالح لهذا الجهاز'));
    });

    test('detects clock rollback attempt', () {
      final futureDate = DateTime(2026, 12, 31);
      final key = LicenseCodec.generateExpiringKey(testMachineId, futureDate);

      // System clock rolled back to 2024 while last known database activity was 2026
      final result = LicenseCodec.verifyKeyDetails(
        key,
        [testMachineId],
        checkDate: DateTime(2024, 1, 1),
        lastKnownDate: DateTime(2026, 6, 1),
      );

      expect(result.isValid, isFalse);
      expect(result.isClockManipulated, isTrue);
    });

    test('rejects key generated for different machine ID', () {
      final key = LicenseCodec.generateLifetimeKey(testMachineId);
      final result = LicenseCodec.verifyKeyDetails(key, [altMachineId]);
      expect(result.isValid, isFalse);
    });
  });
}
