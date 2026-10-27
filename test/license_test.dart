import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/security/hardware_id.dart';
import 'package:pharmacy_pos/core/security/license_codec.dart';

void main() {
  group('HardwareId and Codec normalization', () {
    test('normalizes raw MAC and prefixed codes consistently', () {
      const mac = 'F4-96-34-4D-5F-A3';
      const clean = 'F496344D5FA3';

      expect(HardwareId.normalize(mac), clean);
      expect(HardwareId.normalize('PH-F496-344D-5FA3'), clean);
      expect(HardwareId.normalize('PHARM-F496-344D-5FA3'), clean);
      expect(HardwareId.normalize('f4:96:34:4d:5f:a3'), clean);
    });

    test('formats clean code into human-friendly display format', () {
      expect(HardwareId.formatDisplay('F496344D5FA3'), 'PH-F496-344D-5FA3');
      expect(
        HardwareId.formatDisplay('PH-F496-344D-5FA3'),
        'PH-F496-344D-5FA3',
      );
    });
  });

  group('License generation and verification', () {
    const machine1 = 'F4-96-34-4D-5F-A3';
    const machine2 = 'A4-4C-C8-4B-2C-7C';

    test('generates 16-character grouped key', () {
      final key = LicenseCodec.generateKey(machine1);
      expect(
        key,
        matches(r'^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$'),
      );
    });

    test('validates key on the same machine regardless of formatting', () {
      final key = LicenseCodec.generateKey(machine1);
      final clean = LicenseCodec.cleanMachineId(machine1);

      expect(LicenseCodec.verifyKey(key, [clean]), isTrue);
      // lowercase / without dashes
      expect(LicenseCodec.verifyKey(key.toLowerCase(), [clean]), isTrue);
      expect(LicenseCodec.verifyKey(key.replaceAll('-', ''), [clean]), isTrue);
    });

    test('rejects key generated for another machine', () {
      final keyForMachine1 = LicenseCodec.generateKey(machine1);
      final clean2 = LicenseCodec.cleanMachineId(machine2);

      expect(LicenseCodec.verifyKey(keyForMachine1, [clean2]), isFalse);
    });

    test('accepts key if machine has multiple adapters and one matches', () {
      final keyForWifi = LicenseCodec.generateKey(machine1);
      final allAdapters = [
        LicenseCodec.cleanMachineId(machine2),
        LicenseCodec.cleanMachineId(machine1),
      ];

      expect(LicenseCodec.verifyKey(keyForWifi, allAdapters), isTrue);
    });

    test('rejects invalid or tampered keys', () {
      final clean = LicenseCodec.cleanMachineId(machine1);
      expect(LicenseCodec.verifyKey('0000-0000-0000-0000', [clean]), isFalse);
      expect(LicenseCodec.verifyKey('TOO-SHORT', [clean]), isFalse);
      expect(LicenseCodec.verifyKey('', [clean]), isFalse);
    });
  });
}
