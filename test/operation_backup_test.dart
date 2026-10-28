// اختبارات النسخ الاحتياطي التلقائي بعد كل عملية + إعدادات النسخ
//
// التشغيل: flutter test test/operation_backup_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late Directory tmp;
late DatabaseHelper db;

Future<void> waitFor(bool Function() condition) async {
  for (var i = 0; i < 80; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// ينتظر حتى يكتمل كتابة النسخة (قد يظهر الملف فارغًا لحظة إنشاء VACUUM INTO).
Future<int> waitForBytes(File file) async {
  for (var i = 0; i < 80; i++) {
    if (file.existsSync() && file.lengthSync() > 0) return file.lengthSync();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return file.existsSync() ? file.lengthSync() : 0;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    DatabaseHelper.seedDemoData = false;
    DatabaseHelper.seedCatalogData = false;
    DatabaseHelper.operationBackupDebounce = const Duration(milliseconds: 80);
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('pharmacy_op_backup_');
    db = DatabaseHelper.withPath(p.join(tmp.path, 'database', 'test.db'));
    await db.database;
  });

  tearDown(() async {
    await db.close();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('معطّل افتراضياً: لا تُنشأ نسخ بعد العمليات', () async {
    await db.recordAudit(action: 'test_noop', entity: 'test');
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final dir = Directory(p.join(tmp.path, 'backups', 'operations'));
    expect(await dir.exists(), isFalse);
  });

  test('عند التفعيل: تُحفظ نسخة بعد العملية داخل مجلد operations', () async {
    await db.setSetting(DatabaseHelper.operationBackupSetting, '1');
    expect(db.operationBackupEnabled, isTrue);

    await db.recordAudit(action: 'sale_create', entity: 'sale');

    final dir = Directory(p.join(tmp.path, 'backups', 'operations'));
    await waitFor(() => dir.existsSync() && dir.listSync().isNotEmpty);

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.db'))
        .toList();
    expect(files, isNotEmpty);
    expect(p.basename(files.first.path), startsWith('pharmacy_op_'));
    expect(await waitForBytes(files.first), greaterThan(0));
  });

  test('عدة عمليات متتابعة تُدمج في نسخة واحدة (مهلة هدوء)', () async {
    await db.setSetting(DatabaseHelper.operationBackupSetting, '1');

    for (var i = 0; i < 5; i++) {
      await db.recordAudit(action: 'bulk_$i', entity: 'test');
    }

    final dir = Directory(p.join(tmp.path, 'backups', 'operations'));
    await waitFor(() => dir.existsSync() && dir.listSync().isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final files = dir.listSync().whereType<File>().toList();
    expect(files.length, 1);
  });

  test('إيقاف التفعيل يمنع النسخ التالية', () async {
    await db.setSetting(DatabaseHelper.operationBackupSetting, '1');
    await db.setSetting(DatabaseHelper.operationBackupSetting, '0');
    expect(db.operationBackupEnabled, isFalse);

    await db.recordAudit(action: 'sale_create', entity: 'sale');
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final dir = Directory(p.join(tmp.path, 'backups', 'operations'));
    final files = dir.existsSync()
        ? dir.listSync().whereType<File>().toList()
        : <File>[];
    expect(files, isEmpty);
  });
}
