// ignore_for_file: avoid_print

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main(List<String> args) async {
  sqfliteFfiInit();
  final databaseFactory = databaseFactoryFfi;

  print('=============================================================');
  print('    أداة الطوارئ لإعادة تعيين وحذف حساب المدير (خاص بالمطور)');
  print('=============================================================');

  final wipeAll = args.contains('--all');
  var customPath = '';
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--path' && i + 1 < args.length) {
      customPath = args[i + 1];
    }
  }

  String dbPath;
  if (customPath.isNotEmpty) {
    dbPath = customPath;
  } else {
    final appData = Platform.environment['APPDATA'] ?? '';
    dbPath = p.join(
      appData,
      'Saidaliti',
      'Saidaliti Pharmacy POS',
      'database',
      'pharmacy_pos.db',
    );
  }

  final dbFile = File(dbPath);
  if (!dbFile.existsSync()) {
    print('⚠️ لم يتم العثور على قاعدة البيانات في: $dbPath');
    print('يرجى تحديد المسار يدوياً:');
    print(
      '  dart run tool/reset_admin.dart --path "C:\\path\\to\\pharmacy_pos.db"',
    );
    return;
  }

  print('📦 مسار قاعدة البيانات: $dbPath');
  final db = await databaseFactory.openDatabase(dbPath);

  try {
    final users = await db.query('users');
    print('👥 المستخدمون الحاليون في النظام (${users.length}):');
    for (final u in users) {
      final active = u['is_active'] == 1 ? 'نشط' : 'موقوف';
      print('   • [${u['id']}] ${u['name']} (${u['role']}) — $active');
    }

    if (users.isEmpty) {
      print('ℹ️ لا يوجد أي مستخدمين مسجلين في النظام حالياً.');
      return;
    }

    if (wipeAll) {
      final count = await db.delete('users');
      print('\n🗑️ تم حذف جميع المستخدمين ($count مستخدم).');
    } else {
      final count = await db.delete(
        'users',
        where: "role IN ('admin', 'manager')",
      );
      print('\n🗑️ تم حذف حسابات المدير ($count حساب).');
    }

    await db.insert('audit_log', {
      'action': 'manager_emergency_reset',
      'entity': 'user',
      'details': wipeAll
          ? 'إعادة تعيين شاملة لكافة المستخدمين عبر أداة المطور'
          : 'حذف حساب المدير عبر أداة المطور',
      'created_at': DateTime.now().toIso8601String(),
    });

    print('=============================================================');
    print('✅ اكتملت العملية بنجاح!');
    print('عند فتح البرنامج الآن، ستظهر شاشة:');
    print('«أنشئ حساب المدير — هذا الحساب يدير الأسعار والجرد والمشتريات»');
    print('ويمكن للمالك الجديد كتابة اسمه ورقمه السري والدخول فوراً.');
    print('بيانات الأدوية والفواتير والمخزون محفوظة بالكامل ولم تتأثر.');
    print('=============================================================');
  } finally {
    await db.close();
  }
}
