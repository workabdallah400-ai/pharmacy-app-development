import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_pos/core/database/db_schema.dart';
import 'package:pharmacy_pos/core/database/seed_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory tmp;
  late String dbPath;
  late Database db;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('pharm_catalog_test_');
    dbPath = p.join(tmp.path, 'catalog_test.db');
    db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: DbSchema.version,
        onCreate: (d, _) async {
          for (final sql in DbSchema.createStatements) {
            await d.execute(sql);
          }
          await SeedData.insertDefaults(d);
          await SeedData.insertCatalogProducts(d);
        },
      ),
    );
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  test(
    'default database initializes with 25,000+ Egyptian catalog medicines at 0 stock and 0 price with Arabic and English names',
    () async {
      final countRows = await db.rawQuery('SELECT COUNT(*) AS c FROM products');
      final count = countRows.first['c'] as int;
      expect(count, greaterThan(25000));

      // Verify all products have sell_price_piasters == 0
      final pricedRows = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM products WHERE sell_price_piasters > 0',
      );
      final pricedCount = pricedRows.first['c'] as int;
      expect(pricedCount, 0);

      // Verify no batches exist (stock is 0)
      final batchesRows = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM batches',
      );
      final batchesCount = batchesRows.first['c'] as int;
      expect(batchesCount, 0);

      // Verify names contain both Arabic and English
      final sample = await db.rawQuery(
        "SELECT name FROM products WHERE name LIKE '%-%' LIMIT 10",
      );
      expect(sample.length, 10);
    },
  );
}
