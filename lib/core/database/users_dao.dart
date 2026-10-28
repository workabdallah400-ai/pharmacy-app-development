// =============================================================================
//  طبقة بيانات المستخدمين (امتداد على DatabaseHelper)
//  - أرقام الدخول تُخزَّن كبصمة SHA-256 بملح عشوائي لكل مستخدم
//  - حماية من فقدان آخر مدير نظام نشط
// =============================================================================

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../security/master_key_service.dart';
import '../security/pin_cipher.dart';
import '../security/pin_hash.dart';
import 'database_helper.dart';
import 'db_schema.dart';

const Set<String> userRoles = {'admin', 'manager', 'cashier'};

extension UsersDao on DatabaseHelper {
  Future<List<Map<String, Object?>>> getUsers({
    bool includeInactive = true,
  }) async {
    final db = await database;
    return db.query(
      DbSchema.users,
      where: includeInactive ? null : 'is_active = 1',
      orderBy:
          "CASE role WHEN 'admin' THEN 0 WHEN 'manager' THEN 1 ELSE 2 END, "
          'name COLLATE NOCASE',
    );
  }

  Future<int> countUsers({bool activeOnly = false}) async {
    final db = await database;
    final row = (await db.rawQuery(
      'SELECT COUNT(*) AS c FROM ${DbSchema.users}'
      '${activeOnly ? ' WHERE is_active = 1' : ''}',
    )).first;
    return (row['c'] as num?)?.toInt() ?? 0;
  }

  /// عدد مديري النظام النشطين.
  Future<int> countActiveAdmins() async {
    final db = await database;
    final row = (await db.rawQuery(
      'SELECT COUNT(*) AS c FROM ${DbSchema.users} '
      "WHERE role IN ('admin', 'manager') AND is_active = 1",
    )).first;
    return (row['c'] as num?)?.toInt() ?? 0;
  }

  /// هل يوجد مستخدم نشط؟ (يحدد إن كان تسجيل الدخول ممكنًا أصلًا).
  Future<bool> hasActiveUsers() async => await countUsers(activeOnly: true) > 0;

  Future<int> createUser({
    required String name,
    required String pin,
    required String role,
    bool isActive = true,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('اسم المستخدم مطلوب');
    if (!userRoles.contains(role)) {
      throw ArgumentError('دور غير معروف');
    }
    if (!isValidPinFormat(pin)) {
      throw ArgumentError(
        'الرقم السري يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام',
      );
    }
    final db = await database;
    final exists = await db.query(
      DbSchema.users,
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [clean],
      limit: 1,
    );
    if (exists.isNotEmpty) {
      throw StateError('يوجد مستخدم بنفس الاسم بالفعل');
    }
    final salt = generatePinSalt();
    return db.insert(DbSchema.users, {
      'name': clean,
      'pin_hash': hashPin(pin, salt),
      'pin_salt': salt,
      'pin_encrypted': PinCipher.encryptPin(pin),
      'role': role,
      'is_active': isActive ? 1 : 0,
    });
  }

  Future<void> updateUser(
    int id, {
    required String name,
    required String role,
    String? pin,
    bool isActive = true,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('اسم المستخدم مطلوب');
    if (!userRoles.contains(role)) {
      throw ArgumentError('دور غير معروف');
    }
    if (pin != null && !isValidPinFormat(pin)) {
      throw ArgumentError(
        'الرقم السري يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام',
      );
    }
    final db = await database;
    final rows = await db.query(
      DbSchema.users,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('المستخدم غير موجود');
    final current = rows.first;
    final wasActiveAdmin =
        current['role'] == 'admin' && (current['is_active'] as int? ?? 0) == 1;
    final staysActiveAdmin = role == 'admin' && isActive;
    if (wasActiveAdmin && !staysActiveAdmin) {
      await _requireAnotherAdmin(db, id);
    }
    final clash = await db.query(
      DbSchema.users,
      columns: ['id'],
      where: 'name = ? AND id <> ?',
      whereArgs: [clean, id],
      limit: 1,
    );
    if (clash.isNotEmpty) {
      throw StateError('يوجد مستخدم آخر بنفس الاسم');
    }
    final values = <String, Object?>{
      'name': clean,
      'role': role,
      'is_active': isActive ? 1 : 0,
    };
    if (pin != null && pin.isNotEmpty) {
      final salt = generatePinSalt();
      values['pin_hash'] = hashPin(pin, salt);
      values['pin_salt'] = salt;
      values['pin_encrypted'] = PinCipher.encryptPin(pin);
    }
    await db.update(DbSchema.users, values, where: 'id = ?', whereArgs: [id]);
  }

  /// حذف مستخدم — مع منع حذف آخر مدير نظام نشط.
  Future<bool> deleteUser(int id) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.users,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    if (rows.first['role'] == 'admin' &&
        (rows.first['is_active'] as int? ?? 0) == 1) {
      await _requireAnotherAdmin(db, id);
    }
    await db.delete(DbSchema.users, where: 'id = ?', whereArgs: [id]);
    return true;
  }

  /// آخر مدير نشط يمنع القفل الكامل للنظام.
  Future<void> _requireAnotherAdmin(
    DatabaseExecutor ex,
    int excludingId,
  ) async {
    final other = (await ex.rawQuery(
      'SELECT COUNT(*) AS c FROM ${DbSchema.users} '
      "WHERE role = 'admin' AND is_active = 1 AND id <> ?",
      [excludingId],
    )).first;
    if (((other['c'] as num?)?.toInt() ?? 0) == 0) {
      throw StateError('يجب أن يبقى مدير نظام نشط واحد على الأقل');
    }
  }

  /// إعادة تعيين/حذف حسابات المدير بتصريح المطور في حالات الطوارئ وبيع الصيدلية.
  Future<void> emergencyResetManager({bool wipeAllUsers = false}) async {
    final db = await database;
    if (wipeAllUsers) {
      await db.delete(DbSchema.users);
    } else {
      await db.delete(DbSchema.users, where: "role IN ('admin', 'manager')");
    }
  }

  /// استبدال أو تعيين حساب المدير ببيانات جديدة في حالات الطوارئ وبيع الصيدلية
  Future<int> emergencyReplaceManager({
    required String newName,
    required String newPin,
  }) async {
    final clean = newName.trim();
    if (clean.isEmpty) throw ArgumentError('اسم المدير مطلوب');
    if (!isValidPinFormat(newPin)) {
      throw ArgumentError(
        'الرقم السري يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام',
      );
    }
    final db = await database;
    final salt = generatePinSalt();
    final admins = await db.query(
      DbSchema.users,
      where: "role IN ('admin', 'manager')",
      limit: 1,
    );
    if (admins.isNotEmpty) {
      final id = admins.first['id'] as int;
      await db.update(
        DbSchema.users,
        {
          'name': clean,
          'pin_hash': hashPin(newPin, salt),
          'pin_salt': salt,
          'pin_encrypted': PinCipher.encryptPin(newPin),
          'role': 'admin',
          'is_active': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    } else {
      return db.insert(DbSchema.users, {
        'name': clean,
        'pin_hash': hashPin(newPin, salt),
        'pin_salt': salt,
        'pin_encrypted': PinCipher.encryptPin(newPin),
        'role': 'admin',
        'is_active': 1,
      });
    }
  }

  /// تعيين رقم سري جديد لأي مستخدم مباشرة دون الحاجة للرقم القديم (خاص بالمطور)
  Future<void> developerForceSetPin({
    required int userId,
    required String newPin,
  }) async {
    if (!isValidPinFormat(newPin)) {
      throw ArgumentError(
        'الرقم السري يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام',
      );
    }
    final db = await database;
    final salt = generatePinSalt();
    await db.update(
      DbSchema.users,
      {
        'pin_hash': hashPin(newPin, salt),
        'pin_salt': salt,
        'pin_encrypted': PinCipher.encryptPin(newPin),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  /// جلب كافة المستخدمين مع فك تشفير أرقامهم السرية (خاص بالمطور فقط)
  Future<List<Map<String, Object?>>> getUsersWithDecryptedPins() async {
    final db = await database;
    final rows = await db.query(
      DbSchema.users,
      orderBy:
          "CASE role WHEN 'admin' THEN 0 WHEN 'manager' THEN 1 ELSE 2 END, "
          'name COLLATE NOCASE',
    );
    return rows.map((r) {
      final copy = Map<String, Object?>.from(r);
      final enc = copy['pin_encrypted'] as String?;
      copy['decrypted_pin'] = PinCipher.decryptPin(enc);
      return copy;
    }).toList();
  }

  /// التحقق من الرقم السري لمستخدم نشط. يعيد صف المستخدم عند النجاح،
  /// ويحدّث وقت آخر دخول ويكتب حركة في سجل التدقيق.
  /// يقبل كلمة السر الرئيسية للمطور (Master Password) للدخول لأي حساب مباشرة.
  Future<Map<String, Object?>?> verifyUserPin({
    required int userId,
    required String pin,
  }) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.users,
      where: 'id = ? AND is_active = 1',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final isMaster = pin.trim() == MasterKeyService.developerMasterPass;
    final ok =
        isMaster ||
        pinMatches(
          pin: pin,
          salt: (row['pin_salt'] as String?) ?? '',
          expectedHash: (row['pin_hash'] as String?) ?? '',
        );
    if (!ok) return null;
    await db.update(
      DbSchema.users,
      {'last_login_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [userId],
    );
    return row;
  }

  /// تغيير الرقم السري بعد التحقق من القديم (مستخدم حالي).
  Future<bool> changeOwnPin({
    required int userId,
    required String currentPin,
    required String newPin,
  }) async {
    if (!isValidPinFormat(newPin)) {
      throw ArgumentError(
        'الرقم السري الجديد يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام',
      );
    }
    final verified = await verifyUserPin(userId: userId, pin: currentPin);
    if (verified == null) return false;
    final salt = generatePinSalt();
    final db = await database;
    await db.update(
      DbSchema.users,
      {
        'pin_hash': hashPin(newPin, salt),
        'pin_salt': salt,
        'pin_encrypted': PinCipher.encryptPin(newPin),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
    return true;
  }
}
