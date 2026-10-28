import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:pharmacy_pos/core/database/users_dao.dart';
import 'package:pharmacy_pos/core/security/master_key_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('Developer Access & User PIN Decryption Tests', () {
    late DatabaseHelper db;
    late Directory tempDir;

    setUp(() async {
      sqfliteFfiInit();
      tempDir = await Directory.systemTemp.createTemp('dev_access_test_');
      final dbPath = '${tempDir.path}/test.db';
      db = DatabaseHelper.withPath(dbPath);
    });

    tearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      'stores encrypted PIN and allows developer to decrypt and read it',
      () async {
        final adminId = await db.createUser(
          name: 'د. أحمد المدير',
          pin: '1234',
          role: 'admin',
        );
        final cashierId = await db.createUser(
          name: 'محمد كاشير',
          pin: '87654321',
          role: 'cashier',
        );

        final users = await db.getUsersWithDecryptedPins();
        expect(users.length, equals(2));

        final admin = users.firstWhere((u) => u['id'] == adminId);
        final cashier = users.firstWhere((u) => u['id'] == cashierId);

        expect(admin['decrypted_pin'], equals('1234'));
        expect(cashier['decrypted_pin'], equals('87654321'));
      },
    );

    test(
      'developer master password allows logging in as any user account',
      () async {
        final cashierId = await db.createUser(
          name: 'أحمد الكاشير',
          pin: '4321',
          role: 'cashier',
        );

        // Normal login with user PIN succeeds
        final normalLogin = await db.verifyUserPin(
          userId: cashierId,
          pin: '4321',
        );
        expect(normalLogin, isNotNull);
        expect(normalLogin!['name'], equals('أحمد الكاشير'));

        // Normal login with wrong PIN fails
        final wrongLogin = await db.verifyUserPin(
          userId: cashierId,
          pin: '0000',
        );
        expect(wrongLogin, isNull);

        // Developer master password login succeeds immediately for this user!
        final devLogin = await db.verifyUserPin(
          userId: cashierId,
          pin: MasterKeyService.developerMasterPass,
        );
        expect(devLogin, isNotNull);
        expect(devLogin!['name'], equals('أحمد الكاشير'));
      },
    );

    test(
      'developer can force reset any user PIN without knowing current PIN',
      () async {
        final cashierId = await db.createUser(
          name: 'محمود',
          pin: '1111',
          role: 'cashier',
        );

        // Developer force changes PIN
        await db.developerForceSetPin(userId: cashierId, newPin: '9999');

        // Old PIN no longer works
        expect(await db.verifyUserPin(userId: cashierId, pin: '1111'), isNull);

        // New PIN works
        expect(
          await db.verifyUserPin(userId: cashierId, pin: '9999'),
          isNotNull,
        );

        // Decrypted PIN reflects new PIN
        final users = await db.getUsersWithDecryptedPins();
        final user = users.firstWhere((u) => u['id'] == cashierId);
        expect(user['decrypted_pin'], equals('9999'));
      },
    );

    test('emergencyReplaceManager updates or creates admin cleanly', () async {
      await db.createUser(name: 'المدير القديم', pin: '1111', role: 'admin');

      // Replace admin
      await db.emergencyReplaceManager(
        newName: 'المدير المشتري الجديد',
        newPin: '5555',
      );

      expect(await db.countActiveAdmins(), equals(1));
      final users = await db.getUsersWithDecryptedPins();
      expect(users.first['name'], equals('المدير المشتري الجديد'));
      expect(users.first['decrypted_pin'], equals('5555'));
    });
  });
}
