import 'dart:io';
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:pharmacy_pos/core/database/users_dao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main(List<String> args) async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbHelper = DatabaseHelper.instance;
  try {
    final users = await dbHelper.getUsersWithDecryptedPins();

    stdout.writeln(
      '================================================================',
    );
    stdout.writeln('  قائمة حسابات المستخدمين وكلمات المرور (أداة المطور)');
    stdout.writeln(
      '================================================================',
    );

    if (users.isEmpty) {
      stdout.writeln('لا يوجد مستخدمون في قاعدة البيانات حالياً.');
      return;
    }

    for (final u in users) {
      final id = u['id'];
      final name = u['name'];
      final role = u['role'];
      final pin = u['decrypted_pin'];
      final active = u['is_active'] == 1 ? 'نشط' : 'معطل';
      final lastLogin = u['last_login_at'] ?? 'لم يدخل بعد';

      stdout.writeln('[$id] المستخدم: $name | الدور: $role | الحالة: $active');
      stdout.writeln('    🔑 الرقم السري (PIN): $pin');
      stdout.writeln('    🕒 آخر تسجيل دخول : $lastLogin');
      stdout.writeln(
        '----------------------------------------------------------------',
      );
    }
  } catch (e) {
    stdout.writeln('خطأ أثناء قراءة المستخدمين: $e');
  } finally {
    exit(0);
  }
}
