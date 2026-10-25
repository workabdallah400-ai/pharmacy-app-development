// أداة سطر أوامر: إضافة أصناف دليل الأدوية إلى قاعدة بيانات موجودة برصيد صفر.
//
// الاستخدام (من جذر المشروع، والبرنامج مغلق):
//   dart run tool/import_catalog.dart
//   dart run tool/import_catalog.dart --db "C:\path\to\pharmacy_pos.db"
//   dart run tool/import_catalog.dart --dry-run
//
// الأداة آمنة للتشغيل المتكرر: تتخطى أي صنف موجود بنفس الاسم (بعد التطبيع).
// على ويندوز قد تحتاج نسخ sqlite3.dll بجوار مجلد التشغيل (المتوفر في
// build\windows\x64\runner\Release\sqlite3.dll).

import 'dart:io';

import 'package:pharmacy_pos/features/inventory/domain/drug_catalog.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> main(List<String> args) async {
  var dbPath = _defaultDbPath();
  var dryRun = false;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--db') {
      if (i + 1 >= args.length) _fail('--db يحتاج مسار الملف');
      dbPath = args[++i];
    } else if (arg == '--dry-run') {
      dryRun = true;
    } else if (arg == '--help' || arg == '-h') {
      stdout.writeln(
        'الاستخدام: dart run tool/import_catalog.dart [--db PATH] [--dry-run]',
      );
      return;
    } else {
      _fail('خيار غير معروف: $arg');
    }
  }

  if (dbPath == null || !File(dbPath).existsSync()) {
    _fail('قاعدة البيانات غير موجودة: ${dbPath ?? "(غير معروف)"}');
  }
  final catalogFile = File('assets/data/drug_catalog.json');
  if (!catalogFile.existsSync()) {
    _fail('ملف الدليل غير موجود — شغّل من جذر المشروع');
  }

  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(dbPath);
  try {
    final categories = await db.query('categories');
    final units = await db.query('units');
    final names = await db.query('products', columns: ['name']);
    final catalog = DrugCatalogIndex.parse(catalogFile.readAsStringSync());

    final plan = planCatalogImport(
      entries: catalog.entries,
      existingProductNames: [
        for (final r in names) (r['name'] as String?) ?? '',
      ],
      categoryIdsByName: {
        for (final r in categories)
          (r['name'] as String): (r['id'] as num).toInt(),
      },
      unitIdsByName: {
        for (final r in units) (r['name'] as String): (r['id'] as num).toInt(),
      },
    );

    stdout.writeln('DB: $dbPath');
    stdout.writeln('catalog entries : ${catalog.entries.length}');
    stdout.writeln('already existing: ${plan.skippedExisting}');
    stdout.writeln('to insert       : ${plan.count}');
    if (dryRun || plan.isEmpty) {
      stdout.writeln(dryRun ? 'DRY RUN — nothing written.' : 'Nothing to do.');
      return;
    }

    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in plan.rows) {
        batch.insert('products', row);
      }
      await batch.commit(noResult: true);
    });

    final total = firstIntValue(
      await db.rawQuery('SELECT COUNT(*) AS n FROM products'),
    );
    stdout.writeln(
      'inserted ${plan.count} products (stock = 0). total = $total',
    );
  } finally {
    await db.close();
  }
}

int firstIntValue(List<Map<String, Object?>> rows) =>
    (rows.first['n'] as num?)?.toInt() ?? 0;

String? _defaultDbPath() {
  final appData = Platform.environment['APPDATA'];
  if (appData == null) return null;
  return [
    appData,
    'Saidaliti',
    'Saidaliti Pharmacy POS',
    'database',
    'pharmacy_pos.db',
  ].join(Platform.pathSeparator);
}

Never _fail(String message) {
  stderr.writeln('ERROR: $message');
  exit(1);
}
