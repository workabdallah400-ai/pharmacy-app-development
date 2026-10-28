import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:pharmacy_pos/core/database/users_dao.dart';
import 'package:pharmacy_pos/core/security/master_key_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('MasterKeyService Tests', () {
    test('generateRecoveryCode is deterministic and formatted properly', () {
      final code1 = MasterKeyService.generateRecoveryCode('PH-F496-344D-5FA3');
      final code2 = MasterKeyService.generateRecoveryCode('PH-F496-344D-5FA3');
      expect(code1, equals(code2));
      expect(code1.startsWith('RST-'), isTrue);
      expect(code1.length, equals(13)); // RST-XXXX-XXXX
    });

    test('generateRecoveryCode is insensitive to case and separators', () {
      final code1 = MasterKeyService.generateRecoveryCode('PH-F496-344D-5FA3');
      final code2 = MasterKeyService.generateRecoveryCode('f496344d5fa3');
      expect(code1, equals(code2));
    });

    test(
      'verifyMasterAuthorization accepts developer master passphrase',
      () async {
        final valid = await MasterKeyService.verifyMasterAuthorization(
          MasterKeyService.developerMasterPass,
        );
        expect(valid, isTrue);
      },
    );

    test('verifyMasterAuthorization rejects invalid codes', () async {
      expect(await MasterKeyService.verifyMasterAuthorization(''), isFalse);
      expect(
        await MasterKeyService.verifyMasterAuthorization('WRONG_CODE_123'),
        isFalse,
      );
    });
  });

  group('UsersDao Emergency Reset Tests', () {
    late DatabaseHelper db;
    late Directory tempDir;

    setUp(() async {
      sqfliteFfiInit();
      tempDir = await Directory.systemTemp.createTemp('master_key_test_');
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
      'emergencyResetManager wipes admin while preserving cashiers',
      () async {
        // Create admin and cashier
        await db.createUser(name: 'المدير الأول', pin: '1234', role: 'admin');
        await db.createUser(name: 'كاشير 1', pin: '5678', role: 'cashier');

        expect(await db.countUsers(), equals(2));
        expect(await db.countActiveAdmins(), equals(1));

        // Reset manager only
        await db.emergencyResetManager(wipeAllUsers: false);

        expect(await db.countActiveAdmins(), equals(0));
        expect(await db.countUsers(), equals(1));

        final remaining = await db.getUsers();
        expect(remaining.first['name'], equals('كاشير 1'));
        expect(remaining.first['role'], equals('cashier'));
      },
    );

    test('emergencyResetManager with wipeAll wipes all users', () async {
      await db.createUser(name: 'مدير الصيدلية', pin: '1234', role: 'admin');
      await db.createUser(name: 'كاشير 1', pin: '5678', role: 'cashier');

      await db.emergencyResetManager(wipeAllUsers: true);

      expect(await db.countUsers(), equals(0));
      expect(await db.countActiveAdmins(), equals(0));
    });

    test('replaces manager with new manager credentials', () async {
      await db.createUser(name: 'المدير القديم', pin: '1111', role: 'admin');
      await db.createUser(name: 'كاشير', pin: '2222', role: 'cashier');

      await db.emergencyResetManager(wipeAllUsers: false);
      final newId = await db.createUser(
        name: 'المدير الجديد',
        pin: '9999',
        role: 'admin',
      );

      expect(newId, greaterThan(0));
      expect(await db.countActiveAdmins(), equals(1));
      expect(await db.countUsers(), equals(2));

      final users = await db.getUsers();
      expect(users.any((u) => u['name'] == 'المدير الجديد'), isTrue);
      expect(users.any((u) => u['name'] == 'المدير القديم'), isFalse);
      expect(users.any((u) => u['name'] == 'كاشير'), isTrue);
    });
  });
}
