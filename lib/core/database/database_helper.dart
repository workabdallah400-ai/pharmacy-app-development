// =============================================================================
//  DatabaseHelper — طبقة الوصول لقاعدة بيانات SQLite المحلية
//  تعمل بالكامل دون اتصال (Offline) عبر sqflite_common_ffi على
//  Windows / Linux / macOS
// =============================================================================

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../audit/audit_session.dart';
import '../utils/arabic_search.dart';
import '../utils/barcode_utils.dart';
import '../utils/money_math.dart';
import 'db_models.dart';
import 'db_schema.dart';
import 'seed_data.dart';

export 'db_models.dart';

/// فلاتر شاشة المخزون
enum InventoryFilter {
  all('الكل'),
  noBarcode('بلا باركود'),
  lowStock('رصيد منخفض'),
  nearExpiry('قارب على الانتهاء'),
  expired('يحتوي تشغيلات منتهية'),
  outOfStock('نفد من المخزون');

  const InventoryFilter(this.label);
  final String label;
}

class DatabaseHelper {
  DatabaseHelper._() : _pathOverride = null;

  /// للاختبارات فقط: قاعدة بيانات في مسار محدد (بدون path_provider)
  @visibleForTesting
  DatabaseHelper.withPath(String path) : _pathOverride = path;

  /// نسخة وحيدة (Singleton) على مستوى التطبيق
  static final DatabaseHelper instance = DatabaseHelper._();

  static const String _dbFileName = 'pharmacy_pos.db';

  /// إدراج أصناف تجريبية عند أول تشغيل:
  /// - افتراضياً في وضع التطوير فقط (kDebugMode) ← نسخة الإنتاج تبدأ فارغة
  /// - للتحكم يدوياً: flutter run --dart-define=SEED_DEMO=true|false
  static bool seedDemoData = const bool.fromEnvironment(
    'SEED_DEMO',
    defaultValue: false,
  );

  /// إدراج دليل الأدوية القياسي (311 صنف برصيد صفر وبلا سعر) لجميع الصيدليات.
  /// يمكن تعطيله في الاختبارات المعزولة عبر DatabaseHelper.seedCatalogData = false.
  static bool seedCatalogData = const bool.fromEnvironment(
    'SEED_CATALOG',
    defaultValue: true,
  );

  final String? _pathOverride;
  Database? _db;
  Future<Database>? _opening;

  /// هل فهرس البحث FTS5 جاهز؟ (يلجأ للبحث التقليدي LIKE عند تعذّره)
  bool _ftsReady = false;

  /// أثناء الاستعادة: أي طلب لقاعدة البيانات ينتظر حتى تنتهي
  /// (يمنع مزوداً من إعادة فتح الملف أثناء استبداله)
  Completer<void>? _maintenance;

  // ===========================================================================
  //  الاتصال والتهيئة
  // ===========================================================================

  /// الحصول على قاعدة البيانات (تُفتح مرة واحدة فقط حتى مع الطلبات المتزامنة)
  Future<Database> get database async {
    while (_maintenance != null) {
      await _maintenance!.future;
    }
    final db = _db;
    if (db != null && db.isOpen) return db;
    _opening ??= _open();
    try {
      _db = await _opening!;
      return _db!;
    } finally {
      _opening = null;
    }
  }

  /// مسار ملف قاعدة البيانات داخل مجلد بيانات التطبيق
  /// Windows: C:\Users\<user>\AppData\Roaming\<company>\pharmacy_pos\database
  Future<String> get databasePath async {
    final override = _pathOverride;
    if (override != null) {
      await Directory(p.dirname(override)).create(recursive: true);
      return override;
    }
    final supportDir = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(supportDir.path, 'database'));
    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
    }
    return p.join(dbDir.path, _dbFileName);
  }

  Future<Database> _open() async {
    // تهيئة محرك SQLite عبر FFI (ضروري لسطح المكتب)
    sqfliteFfiInit();

    final path = await databasePath;
    debugPrint('📦 قاعدة البيانات: $path');

    // قبل أي ترحيل: رفض النسخ الأحدث + نسخة أمان تلقائية
    await _guardAndBackupBeforeMigration(path);

    return databaseFactoryFfi
        .openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: DbSchema.version,
            onConfigure: _onConfigure,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
          ),
        )
        .then((db) async {
          await _ensureCatalogProducts(db);
          await _ensureSearchIndex(db);
          return db;
        });
  }

  /// إدراج دليل الأدوية الشامل (أكثر من 25 ألف صنف برصيد صفر وبلا سعر بالعربي والإنجليزي).
  Future<void> _ensureCatalogProducts(Database db) async {
    if (!seedCatalogData) return;
    try {
      final rows = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM ${DbSchema.products}',
      );
      final count = (rows.first['c'] as int?) ?? 0;
      if (count < 1000) {
        await SeedData.insertCatalogProducts(db);
      }
    } catch (e) {
      debugPrint('⚠️ تعذر إدراج دليل الأدوية الشامل: $e');
    }
  }

  // ===========================================================================
  //  فهرس البحث الكامل FTS5 (سريع ويتحمّل أخطاء الإملاء العربية)
  // ===========================================================================

  /// ينشئ جدول FTS5 إن أمكن، ثم يعيد بناء محتواه من الأصناف الحالية.
  ///
  /// إعادة البناء عند كل فتح للتطبيق تضمن بقاء الفهرس متزامنًا مع أي تعديل
  /// خارجي، وتكلفتها ضئيلة (مئات الأصناف). إن كانت نسخة SQLite بلا FTS5
  /// يتعطّل الفهرس ويعود البحث إلى LIKE تلقائيًا.
  Future<void> _ensureSearchIndex(Database db) async {
    try {
      await db.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS products_fts USING fts5(
          product_id UNINDEXED,
          body,
          tokenize = 'unicode61 remove_diacritics 2'
        )
      ''');
      await _rebuildSearchIndex(db);
      _ftsReady = true;
    } catch (e) {
      _ftsReady = false;
      debugPrint(
        '⚠️ تعذّر تهيئة فهرس البحث FTS5 — سيُستخدم البحث التقليدي: $e',
      );
    }
  }

  Future<void> _rebuildSearchIndex(Database db) async {
    final rows = await db.query(
      DbSchema.products,
      columns: ['id', 'name', 'generic_name', 'manufacturer', 'barcode'],
    );
    await db.transaction((txn) async {
      await txn.delete('products_fts');
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert('products_fts', {
          'product_id': row['id'],
          'body': buildProductSearchBody(
            name: (row['name'] as String?) ?? '',
            genericName: row['generic_name'] as String?,
            manufacturer: row['manufacturer'] as String?,
            barcode: row['barcode'] as String?,
          ),
        });
      }
      await batch.commit(noResult: true);
    });
  }

  /// يحدّث فهرس صنف واحد (يُستدعى داخل معاملة إضافة/تعديل الصنف).
  Future<void> _indexProduct(DatabaseExecutor txn, int productId) async {
    if (!_ftsReady) return;
    await txn.delete(
      'products_fts',
      where: 'product_id = ?',
      whereArgs: [productId],
    );
    final rows = await txn.query(
      DbSchema.products,
      columns: ['name', 'generic_name', 'manufacturer', 'barcode'],
      where: 'id = ?',
      whereArgs: [productId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final row = rows.first;
    await txn.insert('products_fts', {
      'product_id': productId,
      'body': buildProductSearchBody(
        name: (row['name'] as String?) ?? '',
        genericName: row['generic_name'] as String?,
        manufacturer: row['manufacturer'] as String?,
        barcode: row['barcode'] as String?,
      ),
    });
  }

  /// شرط بحث FTS على معرف المنتج مع احتياطي للباركود الجزئي، أو null لـ LIKE.
  (String, List<Object?>)? _searchCondition({
    required String idColumn,
    required String barcodeColumn,
    required String query,
  }) {
    if (!_ftsReady) return null;
    final match = buildFtsQuery(query);
    if (match == null) return null;
    return (
      '($idColumn IN (SELECT product_id FROM products_fts '
          'WHERE products_fts MATCH ?) OR $barcodeColumn LIKE ?)',
      [match, '%${query.trim()}%'],
    );
  }

  /// يفحص إصدار الملف قبل فتحه بالإصدار الحالي:
  /// - إصدار أحدث من البرنامج ← رسالة واضحة بدل تلف صامت (onDowngrade)
  /// - إصدار أقدم ← نسخة احتياطية كاملة قبل الترحيل (VACUUM INTO يشمل محتوى WAL)
  Future<void> _guardAndBackupBeforeMigration(String path) async {
    if (!await File(path).exists()) return;
    final probe = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      final version = await probe.getVersion();
      if (version > DbSchema.version) {
        throw UnsupportedError(
          'قاعدة البيانات من إصدار أحدث من البرنامج ($version > ${DbSchema.version}). '
          'يرجى تحديث البرنامج — لم يتم تعديل أي بيانات.',
        );
      }
      if (version > 0 && version < DbSchema.version) {
        final dir = await backupsDirectory;
        final target = p.join(
          dir,
          'pharmacy_before_migration_v${version}_${_stamp(DateTime.now())}.db',
        );
        await probe.execute('VACUUM INTO ?', [target]);
        debugPrint('🛟 نسخة أمان قبل الترحيل من v$version: $target');
      }
    } finally {
      await probe.close();
    }
  }

  Future<void> _onConfigure(Database db) async {
    // تفعيل المفاتيح الأجنبية + وضع WAL لأداء أفضل وأمان ضد انقطاع الكهرباء
    await db.execute('PRAGMA foreign_keys = ON');
    await db.rawQuery('PRAGMA journal_mode = WAL');
    await db.execute('PRAGMA synchronous = NORMAL');
    await db.execute('PRAGMA temp_store = MEMORY');
    await db.execute('PRAGMA busy_timeout = 5000');
  }

  /// إنشاء جديد = المخطط الأساسي + البيانات الافتراضية + كل الترحيلات (بشكل آمن للتكرار)
  /// ← يضمن أن قاعدة جديدة وقاعدة مُرحّلة لهما نفس المخطط بالضبط.
  ///
  /// ⚠️ sqflite تستدعي onCreate/onUpgrade **داخل Transaction خاصة بها** (مع ضبط user_version)
  /// ← لا نفتح db.transaction متداخلة هنا (قد تفشل بـ "cannot start a transaction within
  /// a transaction")، وأي خطأ يُلغي كل شيء ويبقى الإصدار القديم كما هو.
  Future<void> _onCreate(Database db, int version) async {
    for (final sql in DbSchema.createStatements) {
      await db.execute(sql);
    }
    await SeedData.insertDefaults(db);
    if (seedCatalogData) {
      await SeedData.insertCatalogProducts(db);
    }
    if (seedDemoData) {
      await SeedData.insertDemoProducts(db);
    }
    for (var v = 2; v <= version; v++) {
      for (final sql in DbSchema.migrations[v] ?? const <String>[]) {
        await _runMigrationStatement(db, sql);
      }
    }
  }

  /// تشغيل الترحيلات بالتسلسل من الإصدار القديم إلى الجديد
  /// (داخل Transaction الفتح الخاصة بـ sqflite — أي خطأ ← Rollback كامل + نسخة الأمان موجودة)
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      for (final sql in DbSchema.migrations[v] ?? const <String>[]) {
        await _runMigrationStatement(db, sql);
      }
    }
  }

  static final RegExp _addColumnRe = RegExp(
    r'^\s*ALTER\s+TABLE\s+(\w+)\s+ADD\s+COLUMN\s+(\w+)',
    caseSensitive: false,
  );

  /// تنفيذ آمن للتكرار: ADD COLUMN يُتخطى إن كان العمود موجوداً
  /// (CREATE ... IF NOT EXISTS و INSERT OR IGNORE آمنة بطبيعتها)
  Future<void> _runMigrationStatement(DatabaseExecutor txn, String sql) async {
    final m = _addColumnRe.firstMatch(sql);
    if (m != null) {
      final cols = await txn.rawQuery('PRAGMA table_info(${m.group(1)})');
      if (cols.any((c) => c['name'] == m.group(2))) return;
    }
    await txn.execute(sql);
  }

  Future<void> close() async {
    _opBackupTimer?.cancel();
    _opBackupTimer = null;
    final db = _db;
    _db = null;
    if (db == null || !db.isOpen) return;
    try {
      // تحسين خطط الاستعلام + دمج ملف WAL قبل الإغلاق (ملف واحد نظيف للنسخ اليدوي)
      await db.execute('PRAGMA optimize');
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // الإغلاق يجب ألا يفشل بسبب التحسين
    }
    await db.close();
  }

  /// نسخة احتياطية كاملة ومضغوطة لملف خارجي (يتطلب SQLite 3.27+)
  Future<void> backupTo(String destinationPath) async {
    final db = await database;
    final file = File(destinationPath);
    if (await file.exists()) await file.delete();
    await db.execute('VACUUM INTO ?', [destinationPath]);
  }

  /// مجلد النسخ الاحتياطية — بجوار مجلد قاعدة البيانات: `<support>/backups`
  /// (مشتق من مسار القاعدة ← لا يحتاج path_provider ويعمل في الاختبارات)
  Future<String> get backupsDirectory async {
    final dbPath = await databasePath;
    final dir = Directory(p.join(p.dirname(p.dirname(dbPath)), 'backups'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  static Future<void> _deleteDbFiles(String path) async {
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final f = File('$path$suffix');
      if (await f.exists()) await f.delete();
    }
  }

  static String _stamp(DateTime n) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}${two(n.second)}';
  }

  /// نسخة احتياطية داخل مجلد النسخ: `pharmacy_<prefix>_20250115_213000.db`
  Future<String> createBackup({String prefix = 'manual'}) async {
    final dir = await backupsDirectory;
    final path = p.join(dir, 'pharmacy_${prefix}_${_stamp(DateTime.now())}.db');
    await backupTo(path);
    await _mirrorToExternal(path);
    return path;
  }

  /// ينسخ النسخة إلى مجلد خارجي يختاره المستخدم (OneDrive / Dropbox / فلاشة)
  /// إن كانت الميزة مفعّلة، ويحتفظ بآخر [keepExternal] نسخة هناك.
  Future<void> _mirrorToExternal(
    String backupPath, {
    int keepExternal = 30,
  }) async {
    try {
      final settings = await getSettings();
      if ((settings['external_backup_enabled'] ?? '0') != '1') return;
      final target = (settings['external_backup_dir'] ?? '').trim();
      if (target.isEmpty) return;
      final dir = Directory(target);
      if (!await dir.exists()) {
        debugPrint('⚠️ مجلد النسخ الخارجي غير موجود: $target');
        return;
      }
      final copied = File(p.join(dir.path, p.basename(backupPath)));
      await File(backupPath).copy(copied.path);
      final files = <File>[];
      await for (final e in dir.list()) {
        if (e is File &&
            p.basename(e.path).startsWith('pharmacy_') &&
            e.path.toLowerCase().endsWith('.db')) {
          files.add(e);
        }
      }
      final stats = await Future.wait(files.map((f) => f.stat()));
      final ordered = <({File file, DateTime modified})>[
        for (var i = 0; i < files.length; i++)
          (file: files[i], modified: stats[i].modified),
      ]..sort((a, b) => b.modified.compareTo(a.modified));
      for (final old in ordered.skip(keepExternal)) {
        try {
          await old.file.delete();
        } catch (_) {
          // ملف مقفول — نتجاهله
        }
      }
    } catch (e) {
      debugPrint('⚠️ تعذر النسخ إلى المجلد الخارجي: $e');
    }
  }

  /// قائمة النسخ المحفوظة (الأحدث أولاً)
  Future<List<({String path, DateTime modified, int size})>>
  listBackups() async {
    final dir = Directory(await backupsDirectory);
    final files = <({String path, DateTime modified, int size})>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.toLowerCase().endsWith('.db')) {
        final stat = await e.stat();
        files.add((path: e.path, modified: stat.modified, size: stat.size));
      }
    }
    files.sort((a, b) => b.modified.compareTo(a.modified));
    return files;
  }

  /// نسخة احتياطية تلقائية مرة واحدة يومياً عند التشغيل (مع الاحتفاظ بآخر [keep] نسخ)
  Future<String?> autoBackupIfDue({int keep = 7}) async {
    try {
      final settings = await getSettings();
      if ((settings['auto_backup'] ?? '1') != '1') return null;
      if (settings['last_auto_backup'] == today) return null;
      final path = await createBackup(prefix: 'auto');
      await setSetting('last_auto_backup', today);
      final autos = (await listBackups())
          .where((f) => p.basename(f.path).startsWith('pharmacy_auto_'))
          .toList();
      for (final old in autos.skip(keep)) {
        await File(old.path).delete();
      }
      return path;
    } catch (e) {
      debugPrint('⚠️ فشل النسخ الاحتياطي التلقائي: $e');
      return null;
    }
  }

  /// استعادة قاعدة البيانات من ملف نسخة احتياطية:
  /// 1) التحقق أن الملف قاعدة بيانات صيدليتي صالحة
  /// 2) حفظ نسخة أمان من البيانات الحالية
  /// 3) إغلاق القاعدة واستبدال الملف ثم إعادة الفتح (مع الترحيل لأحدث إصدار)
  ///
  /// ضمانات الأمان:
  /// - الفحص يتم على نسخة مؤقتة (ملف المستخدم الأصلي لا يُلمس أبداً)
  /// - رفض الملفات التالفة (quick_check) أو من إصدار أحدث من البرنامج
  /// - الاستبدال تحت قفل صيانة: أي مزود يطلب القاعدة ينتظر بدل أن يعيد فتح ملف يُستبدل
  /// - إن فشل الفتح بعد الاستبدال ← رجوع تلقائي لنسخة الأمان
  Future<void> restoreFrom(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw ArgumentError('ملف النسخة الاحتياطية غير موجود');
    }
    final target = await databasePath;
    if (p.equals(
      p.normalize(source.absolute.path),
      p.normalize(File(target).absolute.path),
    )) {
      throw ArgumentError(
        'لا يمكن الاستعادة من ملف قاعدة البيانات الحالية نفسه',
      );
    }

    // ---------------- 1) فحص نسخة مؤقتة ----------------
    sqfliteFfiInit();
    final staging = '$target.restore_tmp';
    await _deleteDbFiles(staging);
    await source.copy(staging);

    final probe = await databaseFactoryFfi.openDatabase(
      staging,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      final check = await probe.rawQuery('PRAGMA quick_check');
      if (check.isEmpty || check.first.values.first != 'ok') {
        throw ArgumentError('ملف النسخة الاحتياطية تالف ولا يمكن استعادته');
      }
      final rows = await probe.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name IN ('products', 'batches', 'sales', 'settings')",
      );
      final version = await probe.getVersion();
      if (rows.length < 4 || version < 1) {
        throw ArgumentError('الملف المختار ليس نسخة احتياطية صالحة من صيدليتي');
      }
      if (version > DbSchema.version) {
        throw ArgumentError(
          'النسخة من إصدار أحدث من البرنامج — يرجى تحديث البرنامج أولاً',
        );
      }
      // ملف واحد مستقل (بدون WAL) قبل نقله
      await probe.rawQuery('PRAGMA journal_mode = DELETE');
    } catch (_) {
      await probe.close();
      await _deleteDbFiles(staging);
      rethrow;
    }
    await probe.close();

    // ---------------- 2) نسخة أمان من البيانات الحالية ----------------
    final safety = await createBackup(prefix: 'before_restore');

    // ---------------- 3) الاستبدال تحت قفل الصيانة ----------------
    final lock = Completer<void>();
    _maintenance = lock;
    try {
      await close();
      await _deleteDbFiles(target);
      await File(staging).rename(target);
      _db = await _open(); // يُرحّل النسخ القديمة تلقائياً لأحدث إصدار
    } catch (e) {
      debugPrint('⚠️ فشل الفتح بعد الاستعادة — الرجوع لنسخة الأمان: $e');
      try {
        await close();
        await _deleteDbFiles(target);
        await File(safety).copy(target);
        _db = await _open();
      } catch (rollbackError) {
        debugPrint(
          '❌ فشل الرجوع لنسخة الأمان: $rollbackError — النسخة محفوظة في: $safety',
        );
      }
      rethrow;
    } finally {
      _maintenance = null;
      lock.complete();
    }
  }

  /// أعداد السجلات الرئيسية (شاشة حول البرنامج)
  Future<Map<String, int>> databaseCounts() async {
    final db = await database;
    Future<int> count(String table) async {
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      return (rows.first['c'] as num?)?.toInt() ?? 0;
    }

    return {
      'products': await count(DbSchema.products),
      'batches': await count(DbSchema.batches),
      'sales': await count(DbSchema.sales),
      'returns': await count(DbSchema.returns),
      'shifts': await count(DbSchema.shifts),
    };
  }

  // ===========================================================================
  //  أدوات مساعدة
  // ===========================================================================

  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String get today => isoDate(DateTime.now());

  // ===========================================================================
  //  الإعدادات
  // ===========================================================================

  Future<Map<String, String>> getSettings() async {
    final db = await database;
    final rows = await db.query(DbSchema.settings);
    return {
      for (final r in rows) r['key'] as String: (r['value'] as String?) ?? '',
    };
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(DbSchema.settings, {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (key == operationBackupSetting) {
      setOperationBackupEnabled(value == '1');
    }
  }

  // ===========================================================================
  //  النسخ الاحتياطي بعد كل عملية
  // ===========================================================================

  /// مفتاح الإعداد: نسخة احتياطية تلقائية بعد كل عملية.
  static const String operationBackupSetting = 'backup_after_each_operation';

  static const int _opBackupKeep = 30;

  /// مهلة الهدوء قبل تنفيذ النسخة (قابلة للتعديل في الاختبارات).
  static Duration operationBackupDebounce = const Duration(seconds: 3);

  Timer? _opBackupTimer;
  bool _opBackupEnabled = false;
  bool _opBackupRunning = false;

  bool get operationBackupEnabled => _opBackupEnabled;

  /// تشغيل/إيقاف النسخ بعد كل عملية (يُقرأ من الإعدادات عند بدء التشغيل).
  void setOperationBackupEnabled(bool enabled) {
    _opBackupEnabled = enabled;
    if (!enabled) {
      _opBackupTimer?.cancel();
      _opBackupTimer = null;
    }
  }

  /// يُستدعى بعد كل عملية كتابة: يجدول نسخة احتياطية بعد فترة هدوء قصيرة
  /// حتى لا ننسخ عشرات المرات أثناء عملية واحدة (مثل استيراد أصناف).
  void scheduleOperationBackup() {
    if (!_opBackupEnabled || _opBackupRunning) return;
    _opBackupTimer?.cancel();
    _opBackupTimer = Timer(operationBackupDebounce, () {
      unawaited(_runOperationBackup());
    });
  }

  /// مجلد النسخ اللحظية: `<backups>/operations`
  Future<String> get operationBackupsDirectory async {
    final dir = Directory(p.join(await backupsDirectory, 'operations'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  Future<void> _runOperationBackup() async {
    if (_opBackupRunning || !_opBackupEnabled) return;
    _opBackupRunning = true;
    try {
      final dir = await operationBackupsDirectory;
      final path = p.join(dir, 'pharmacy_op_${_stamp(DateTime.now())}.db');
      await backupTo(path);

      // الاحتفاظ بآخر [_opBackupKeep] نسخة فقط
      final files = <File>[];
      await for (final e in Directory(dir).list()) {
        if (e is File && e.path.toLowerCase().endsWith('.db')) files.add(e);
      }
      final stats = await Future.wait(files.map((f) => f.stat()));
      final ordered = <({File file, DateTime modified})>[
        for (var i = 0; i < files.length; i++)
          (file: files[i], modified: stats[i].modified),
      ]..sort((a, b) => b.modified.compareTo(a.modified));
      for (final old in ordered.skip(_opBackupKeep)) {
        try {
          await old.file.delete();
        } catch (_) {
          // نسخة مشغولة — نتركها للدورة القادمة
        }
      }
    } catch (e) {
      debugPrint('⚠️ فشل النسخ الاحتياطي بعد العملية: $e');
    } finally {
      _opBackupRunning = false;
    }
  }

  // ===========================================================================
  //  سجل التدقيق
  // ===========================================================================

  /// يكتب حركة في سجل التدقيق باسم المستخدم الحالي (أو «النظام»).
  ///
  /// عند الاستدعاء داخل Transaction يجب تمرير [executor] لتفادي فتح اتصال
  /// ثانٍ أثناء قفل الكتابة.
  Future<int> recordAudit({
    required String action,
    String? entity,
    int? entityId,
    String? details,
    DatabaseExecutor? executor,
  }) async {
    final ex = executor ?? await database;
    final id = await ex.insert(DbSchema.auditLog, {
      'user_id': AuditSession.userId,
      'user_name': AuditSession.userName,
      'action': action,
      'entity': entity,
      'entity_id': entityId,
      'details': details,
    });
    // نسخة احتياطية تلقائية بعد كل عملية (إن كانت مفعّلة)
    scheduleOperationBackup();
    return id;
  }

  /// سجل التدقيق — الأحدث أولًا، مع بحث نصي اختياري.
  Future<List<Map<String, Object?>>> getAuditLog({
    String search = '',
    int limit = 500,
  }) async {
    final db = await database;
    final q = search.trim();
    if (q.isEmpty) {
      return db.query(
        DbSchema.auditLog,
        orderBy: 'created_at DESC, id DESC',
        limit: limit,
      );
    }
    final like = '%$q%';
    return db.query(
      DbSchema.auditLog,
      where:
          'action LIKE ? OR user_name LIKE ? OR entity LIKE ? OR details LIKE ?',
      whereArgs: [like, like, like, like],
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
  }

  // ===========================================================================
  //  الجداول المرجعية
  // ===========================================================================

  Future<List<Map<String, Object?>>> getCategories() async {
    final db = await database;
    return db.query(DbSchema.categories, orderBy: 'sort_order, name');
  }

  Future<List<Map<String, Object?>>> getUnits() async {
    final db = await database;
    return db.query(DbSchema.units, orderBy: 'id');
  }

  Future<List<Map<String, Object?>>> getSuppliers() async {
    final db = await database;
    return db.query(DbSchema.suppliers, orderBy: 'name');
  }

  /// الموردون مع إحصائيات التوريد (عدد التشغيلات + قيمة المشتريات + آخر توريد).
  Future<List<Map<String, Object?>>> getSuppliersWithStats({
    String search = '',
  }) async {
    final db = await database;
    final q = search.trim();
    return db.rawQuery(
      '''
      SELECT s.*,
             COUNT(b.id) AS batch_count,
             MAX(b.received_at) AS last_delivery,
             COALESCE(SUM(
               b.quantity * 1.0 * b.cost_piasters / MAX(p.sub_units_per_unit, 1)
             ), 0) AS purchase_value
        FROM ${DbSchema.suppliers} s
        LEFT JOIN ${DbSchema.batches} b ON b.supplier_id = s.id
        LEFT JOIN ${DbSchema.products} p ON p.id = b.product_id
       WHERE (? = '' OR s.name LIKE ? OR s.phone LIKE ?)
       GROUP BY s.id
       ORDER BY s.name
      ''',
      [q, '%$q%', '%$q%'],
    );
  }

  /// آخر التوريدات من مورد معيّن (للعرض في بطاقة المورد).
  Future<List<Map<String, Object?>>> getSupplierDeliveries(
    int supplierId, {
    int limit = 50,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT b.id, b.batch_number, b.quantity, b.cost_piasters,
             b.received_at, b.expiry_date,
             p.name AS product_name, p.sub_units_per_unit
        FROM ${DbSchema.batches} b
        JOIN ${DbSchema.products} p ON p.id = b.product_id
       WHERE b.supplier_id = ?
       ORDER BY b.received_at DESC, b.id DESC
       LIMIT ?
      ''',
      [supplierId, limit],
    );
  }

  Future<bool> supplierNameExists(String name, {int? excludeId}) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.suppliers,
      columns: ['id'],
      where: excludeId == null ? 'name = ?' : 'name = ? AND id <> ?',
      whereArgs: excludeId == null ? [name.trim()] : [name.trim(), excludeId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> updateSupplier(
    int id, {
    required String name,
    String? phone,
    String? address,
  }) async {
    final db = await database;
    await db.update(
      DbSchema.suppliers,
      {
        'name': name.trim(),
        'phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
        'address': (address?.trim().isEmpty ?? true) ? null : address!.trim(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// يحذف موردًا **غير مستخدم** فقط — المورد الذي له تشغيلات أو مشتريات يبقى للسجل.
  Future<bool> deleteSupplier(int id) async {
    final db = await database;
    for (final table in const [
      DbSchema.batches,
      DbSchema.purchaseInvoices,
      DbSchema.supplierPayments,
      DbSchema.supplierReturns,
    ]) {
      final used = await db.query(
        table,
        columns: ['id'],
        where: 'supplier_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (used.isNotEmpty) return false;
    }
    await db.delete(DbSchema.suppliers, where: 'id = ?', whereArgs: [id]);
    return true;
  }

  // ===========================================================================
  //  المشتريات والموردون (v7)
  // ===========================================================================

  /// إنشاء فاتورة مشتريات كاملة في Transaction واحدة:
  /// رأس الفاتورة + بند لكل صنف + دمج/إنشاء تشغيلة + حركة «purchase» + دفعة أولى.
  ///
  /// الكميات [quantity]/[bonusQuantity] **بالوحدة الصغرى**، و[costPiasters]
  /// لسعر شراء الوحدة الكبرى (كما في بقية النظام).
  /// [discountPercent] نسبة الخصم % للبند (0 إلى 100).
  /// [discountPiasters] خصم إضافي إجمالي على الفاتورة بالقرش.
  Future<int> createPurchaseInvoice({
    required String invoiceNumber,
    int? supplierId,
    required DateTime invoiceDate,
    required List<
      ({
        int productId,
        String batchNumber,
        DateTime expiryDate,
        int quantity,
        int bonusQuantity,
        int costPiasters,
        double? discountPercent,
      })
    >
    lines,
    int discountPiasters = 0,
    int paidPiasters = 0,
    String? notes,
  }) async {
    if (lines.isEmpty) {
      throw ArgumentError('الفاتورة بلا بنود');
    }
    final number = invoiceNumber.trim();
    if (number.isEmpty) throw ArgumentError('رقم فاتورة المورد مطلوب');
    if (paidPiasters < 0) throw ArgumentError('المدفوع لا يكون سالباً');
    if (discountPiasters < 0) throw ArgumentError('الخصم لا يكون سالباً');

    final db = await database;
    return db.transaction((txn) async {
      var subtotal = 0;
      final invoiceId = await txn.insert(DbSchema.purchaseInvoices, {
        'invoice_number': number,
        'supplier_id': supplierId,
        'invoice_date': isoDate(invoiceDate),
        'subtotal_piasters': 0,
        'discount_piasters': discountPiasters,
        'total_piasters': 0,
        'paid_piasters': 0,
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
      });

      for (final line in lines) {
        if (line.quantity <= 0) {
          throw ArgumentError('كمية البند يجب أن تكون أكبر من صفر');
        }
        final prod = await txn.query(
          DbSchema.products,
          columns: ['sub_units_per_unit', 'name'],
          where: 'id = ?',
          whereArgs: [line.productId],
          limit: 1,
        );
        if (prod.isEmpty) throw StateError('الصنف غير موجود');
        final perUnit =
            ((prod.first['sub_units_per_unit'] as num?)?.toInt() ?? 1).clamp(
              1,
              100000,
            );

        final totalQty = line.quantity + line.bonusQuantity;
        final discountPct = (line.discountPercent ?? 0.0).clamp(0.0, 100.0);

        final grossLineTotal = (line.costPiasters * line.quantity / perUnit)
            .round();
        final lineDiscount = (grossLineTotal * (discountPct / 100.0)).round();
        final netLineTotal = grossLineTotal - lineDiscount;

        // سعر شراء الوحدة الكبرى في التشغيلة بعد خصم الصنف
        final netUnitCostPiasters =
            (line.costPiasters * (1.0 - (discountPct / 100.0))).round();

        final batchId = await _upsertBatchTxn(
          txn,
          productId: line.productId,
          batchNumber: line.batchNumber,
          expiryDate: line.expiryDate,
          quantity: totalQty,
          costPiasters: netUnitCostPiasters,
          supplierId: supplierId,
          reference: 'فاتورة مشتريات $number',
        );
        await txn.insert(DbSchema.purchaseItems, {
          'purchase_invoice_id': invoiceId,
          'product_id': line.productId,
          'batch_id': batchId,
          'batch_number': line.batchNumber.trim(),
          'expiry_date': isoDate(line.expiryDate),
          'quantity': line.quantity,
          'bonus_quantity': line.bonusQuantity,
          'discount_percent': discountPct,
          'cost_piasters': line.costPiasters,
        });
        subtotal += netLineTotal;
      }

      final invoiceDiscount = discountPiasters.clamp(0, subtotal);
      final finalTotal = (subtotal - invoiceDiscount).clamp(0, 1 << 50);
      final paid = paidPiasters.clamp(0, finalTotal);
      await txn.update(
        DbSchema.purchaseInvoices,
        {
          'subtotal_piasters': subtotal,
          'discount_piasters': invoiceDiscount,
          'total_piasters': finalTotal,
          'paid_piasters': paid,
        },
        where: 'id = ?',
        whereArgs: [invoiceId],
      );
      if (paid > 0 && supplierId != null) {
        await txn.insert(DbSchema.supplierPayments, {
          'supplier_id': supplierId,
          'amount_piasters': paid,
          'method': 'cash',
          'note': 'دفعة مع فاتورة $number',
        });
      }
      await recordAudit(
        action: 'purchase_invoice',
        entity: 'purchase_invoice',
        entityId: invoiceId,
        details:
            '$number — ${(finalTotal / 100).toStringAsFixed(2)} ج.م '
            '(${lines.length} بند)',
        executor: txn,
      );
      return invoiceId;
    });
  }

  /// سعر شراء آخر تشغيلة مستلمة لصنف (0 إن لم يُستلم قبل ذلك).
  Future<int> lastCostForProduct(int productId) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.batches,
      columns: ['cost_piasters'],
      where: 'product_id = ?',
      whereArgs: [productId],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return (rows.first['cost_piasters'] as num?)?.toInt() ?? 0;
  }

  /// فواتير المشتريات (أحدث أولًا) مع إجماليات المورد.
  Future<List<Map<String, Object?>>> getPurchaseInvoices({
    int? supplierId,
    int limit = 100,
  }) async {
    final db = await database;
    final where = supplierId == null ? '' : 'WHERE pi.supplier_id = ?';
    return db.rawQuery(
      '''
      SELECT pi.*, s.name AS supplier_name,
             (SELECT COUNT(*) FROM ${DbSchema.purchaseItems} x
              WHERE x.purchase_invoice_id = pi.id) AS items_count
      FROM ${DbSchema.purchaseInvoices} pi
      LEFT JOIN ${DbSchema.suppliers} s ON s.id = pi.supplier_id
      $where
      ORDER BY pi.invoice_date DESC, pi.id DESC
      LIMIT ?
      ''',
      [?supplierId, limit],
    );
  }

  Future<List<Map<String, Object?>>> getPurchaseInvoiceItems(
    int invoiceId,
  ) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT it.*, p.name AS product_name, p.sub_units_per_unit, u.name AS unit_name
      FROM ${DbSchema.purchaseItems} it
      JOIN ${DbSchema.products} p ON p.id = it.product_id
      LEFT JOIN ${DbSchema.units} u ON u.id = p.unit_id
      WHERE it.purchase_invoice_id = ?
      ORDER BY it.id
      ''',
      [invoiceId],
    );
  }

  /// إجماليات حساب المورد: مشتريات − مدفوعات − مرتجعات = الرصيد المستحق.
  Future<Map<String, int>> getSupplierLedger(int supplierId) async {
    final db = await database;
    Future<int> sum(String table, String column, {String? extra}) async {
      final r = await db.rawQuery(
        'SELECT COALESCE(SUM($column), 0) AS v FROM $table WHERE supplier_id = ?'
        '${extra ?? ''}',
        [supplierId],
      );
      return (r.first['v'] as num?)?.toInt() ?? 0;
    }

    final purchases = await sum(DbSchema.purchaseInvoices, 'total_piasters');
    final payments = await sum(DbSchema.supplierPayments, 'amount_piasters');
    final returnsAmount = await sum(
      DbSchema.supplierReturns,
      'amount_piasters',
    );
    return {
      'purchases': purchases,
      'payments': payments,
      'returns': returnsAmount,
      'balance': purchases - payments - returnsAmount,
    };
  }

  /// حركات حساب المورد مجمّعة (فاتورة/دفعة/مرتجع) — الأحدث أولًا.
  Future<List<Map<String, Object?>>> getSupplierLedgerEntries(
    int supplierId, {
    int limit = 200,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT * FROM (
        SELECT 'invoice' AS kind, id, invoice_number AS reference,
               invoice_date AS occurred_at, total_piasters AS debit_piasters,
               0 AS credit_piasters
        FROM ${DbSchema.purchaseInvoices} WHERE supplier_id = ?
        UNION ALL
        SELECT 'payment', id, COALESCE(note, 'دفعة'),
               paid_at, 0, amount_piasters
        FROM ${DbSchema.supplierPayments} WHERE supplier_id = ?
        UNION ALL
        SELECT 'return', id, COALESCE(reason, 'مرتجع مورد'),
               created_at, 0, amount_piasters
        FROM ${DbSchema.supplierReturns} WHERE supplier_id = ?
      )
      ORDER BY occurred_at DESC, id DESC
      LIMIT ?
      ''',
      [supplierId, supplierId, supplierId, limit],
    );
  }

  /// تسجيل دفعة للمورد (لا تزيد عن الرصيد المستحق إلا بقرار صريح).
  Future<int> addSupplierPayment({
    required int supplierId,
    required int amountPiasters,
    String method = 'cash',
    String? note,
  }) async {
    if (amountPiasters <= 0) {
      throw ArgumentError('مبلغ الدفعة يجب أن يكون أكبر من صفر');
    }
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert(DbSchema.supplierPayments, {
        'supplier_id': supplierId,
        'amount_piasters': amountPiasters,
        'method': method,
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
      });
      await recordAudit(
        action: 'supplier_payment',
        entity: 'supplier',
        entityId: supplierId,
        details: '${(amountPiasters / 100).toStringAsFixed(2)} ج.م',
        executor: txn,
      );
      return id;
    });
  }

  /// إرجاع كمية من تشغيلة إلى المورد: تُخصم من المخزون وتُسجل كرصيد دائن.
  Future<int> returnToSupplier({
    required int batchId,
    required int quantity,
    required int amountPiasters,
    String? reason,
  }) async {
    if (quantity <= 0) throw ArgumentError('الكمية يجب أن تكون أكبر من صفر');
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('التشغيلة غير موجودة');
      final batch = rows.first;
      final available = (batch['quantity'] as num?)?.toInt() ?? 0;
      if (quantity > available) {
        throw StateError('الكمية المتاحة في التشغيلة $available فقط');
      }
      await txn.update(
        DbSchema.batches,
        {'quantity': available - quantity},
        where: 'id = ?',
        whereArgs: [batchId],
      );
      final id = await txn.insert(DbSchema.supplierReturns, {
        'supplier_id': batch['supplier_id'],
        'product_id': batch['product_id'],
        'batch_id': batchId,
        'quantity': quantity,
        'amount_piasters': amountPiasters,
        'reason': (reason?.trim().isEmpty ?? true) ? null : reason!.trim(),
      });
      await txn.insert(DbSchema.stockMovements, {
        'product_id': batch['product_id'],
        'batch_id': batchId,
        'type': 'supplier_return',
        'quantity': -quantity,
        'reference': (reason?.trim().isEmpty ?? true)
            ? 'مرتجع للمورد'
            : 'مرتجع للمورد: ${reason!.trim()}',
      });
      await recordAudit(
        action: 'supplier_return',
        entity: 'batch',
        entityId: batchId,
        details:
            '$quantity وحدة — ${(amountPiasters / 100).toStringAsFixed(2)} ج.م',
        executor: txn,
      );
      return id;
    });
  }

  // ===========================================================================
  //  العملاء والبيع الآجل (v8)
  // ===========================================================================

  /// قائمة العملاء مع الرصيد الحالي وآخر حركة.
  Future<List<Map<String, Object?>>> getCustomers({
    String search = '',
    bool includeInactive = false,
    bool onlyDebtors = false,
    int limit = 500,
  }) async {
    final db = await database;
    final where = <String>['1 = 1'];
    final args = <Object?>[];
    if (!includeInactive) where.add('c.is_active = 1');
    final q = search.trim();
    if (q.isNotEmpty) {
      where.add('(c.name LIKE ? OR c.phone LIKE ?)');
      args.addAll(['%$q%', '%$q%']);
    }
    final having = onlyDebtors ? 'HAVING balance_piasters > 0' : '';
    return db.rawQuery(
      '''
      SELECT c.*,
             COALESCE((SELECT SUM(l.amount_piasters)
                       FROM ${DbSchema.customerLedger} l
                       WHERE l.customer_id = c.id), 0) AS balance_piasters,
             (SELECT MAX(l.created_at) FROM ${DbSchema.customerLedger} l
              WHERE l.customer_id = c.id) AS last_activity
      FROM ${DbSchema.customers} c
      WHERE ${where.join(' AND ')}
      $having
      ORDER BY (balance_piasters > 0) DESC, c.name COLLATE NOCASE
      LIMIT ?
      ''',
      [...args, limit],
    );
  }

  Future<Map<String, Object?>?> getCustomer(int id) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT c.*,
             COALESCE((SELECT SUM(l.amount_piasters)
                       FROM ${DbSchema.customerLedger} l
                       WHERE l.customer_id = c.id), 0) AS balance_piasters,
             (SELECT MAX(l.created_at) FROM ${DbSchema.customerLedger} l
              WHERE l.customer_id = c.id) AS last_activity
      FROM ${DbSchema.customers} c
      WHERE c.id = ?
      LIMIT 1
      ''',
      [id],
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// إضافة عميل جديد — يرفض الاسم المكرر برسالة واضحة.
  Future<int> insertCustomer({
    required String name,
    String? phone,
    String? address,
    int creditLimitPiasters = 0,
    String? notes,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('اسم العميل مطلوب');
    if (creditLimitPiasters < 0) {
      throw ArgumentError('حد الائتمان لا يكون سالبًا');
    }
    final db = await database;
    final exists = await db.query(
      DbSchema.customers,
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [clean],
      limit: 1,
    );
    if (exists.isNotEmpty) {
      throw StateError('يوجد عميل بنفس الاسم بالفعل');
    }
    final id = await db.insert(DbSchema.customers, {
      'name': clean,
      'phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
      'address': (address?.trim().isEmpty ?? true) ? null : address!.trim(),
      'credit_limit_piasters': creditLimitPiasters,
      'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
    });
    await recordAudit(
      action: 'customer_create',
      entity: 'customer',
      entityId: id,
      details: clean,
    );
    return id;
  }

  Future<void> updateCustomer(
    int id, {
    required String name,
    String? phone,
    String? address,
    int creditLimitPiasters = 0,
    String? notes,
    bool isActive = true,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('اسم العميل مطلوب');
    final db = await database;
    final clash = await db.query(
      DbSchema.customers,
      columns: ['id'],
      where: 'name = ? AND id <> ?',
      whereArgs: [clean, id],
      limit: 1,
    );
    if (clash.isNotEmpty) {
      throw StateError('يوجد عميل آخر بنفس الاسم');
    }
    await db.update(
      DbSchema.customers,
      {
        'name': clean,
        'phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
        'address': (address?.trim().isEmpty ?? true) ? null : address!.trim(),
        'credit_limit_piasters': creditLimitPiasters,
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
        'is_active': isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await recordAudit(
      action: 'customer_update',
      entity: 'customer',
      entityId: id,
      details: clean,
    );
  }

  /// حذف عميل بلا أي حركات مالية فقط — من له حساب يبقى للسجل.
  Future<bool> deleteCustomer(int id) async {
    final db = await database;
    final used = await db.query(
      DbSchema.customerLedger,
      columns: ['id'],
      where: 'customer_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) return false;
    final sales = await db.query(
      DbSchema.sales,
      columns: ['id'],
      where: 'customer_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (sales.isNotEmpty) return false;
    await db.delete(DbSchema.customers, where: 'id = ?', whereArgs: [id]);
    await recordAudit(
      action: 'customer_delete',
      entity: 'customer',
      entityId: id,
    );
    return true;
  }

  /// إجماليات حساب العميل.
  Future<Map<String, int>> getCustomerLedger(int customerId) async {
    final db = await database;
    final row = (await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'sale' THEN amount_piasters END), 0) AS sales,
        COALESCE(-SUM(CASE WHEN kind = 'payment' THEN amount_piasters END), 0) AS payments,
        COALESCE(-SUM(CASE WHEN kind = 'return' THEN amount_piasters END), 0) AS returns_amount,
        COALESCE(SUM(amount_piasters), 0) AS balance
      FROM ${DbSchema.customerLedger}
      WHERE customer_id = ?
      ''',
      [customerId],
    )).first;
    int asInt(String k) => (row[k] as num?)?.toInt() ?? 0;
    return {
      'sales': asInt('sales'),
      'payments': asInt('payments'),
      'returns': asInt('returns_amount'),
      'balance': asInt('balance'),
    };
  }

  /// سجل حركات العميل — الأحدث أولًا.
  Future<List<Map<String, Object?>>> getCustomerLedgerEntries(
    int customerId, {
    int limit = 300,
  }) async {
    final db = await database;
    return db.query(
      DbSchema.customerLedger,
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
  }

  /// تسجيل سداد من العميل (يخفض مديونيته).
  Future<int> addCustomerPayment({
    required int customerId,
    required int amountPiasters,
    String? note,
  }) async {
    if (amountPiasters <= 0) {
      throw ArgumentError('مبلغ السداد يجب أن يكون أكبر من صفر');
    }
    final db = await database;
    return db.transaction((txn) async {
      final cust = await txn.query(
        DbSchema.customers,
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [customerId],
        limit: 1,
      );
      if (cust.isEmpty) throw StateError('العميل غير موجود');
      final id = await txn.insert(DbSchema.customerLedger, {
        'customer_id': customerId,
        'kind': 'payment',
        'amount_piasters': -amountPiasters,
        'reference': 'سداد',
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
      });
      await recordAudit(
        action: 'customer_payment',
        entity: 'customer',
        entityId: customerId,
        details: '${(amountPiasters / 100).toStringAsFixed(2)} ج.م',
        executor: txn,
      );
      return id;
    });
  }

  /// تسوية يدوية للرصيد ([amountPiasters] موجب = زيادة مديونية، سالب = خصم).
  Future<int> adjustCustomerBalance({
    required int customerId,
    required int amountPiasters,
    required String reason,
  }) async {
    if (amountPiasters == 0) {
      throw ArgumentError('قيمة التسوية لا تكون صفرًا');
    }
    final clean = reason.trim();
    if (clean.isEmpty) throw ArgumentError('سبب التسوية مطلوب');
    final db = await database;
    final id = await db.insert(DbSchema.customerLedger, {
      'customer_id': customerId,
      'kind': 'adjustment',
      'amount_piasters': amountPiasters,
      'reference': 'تسوية',
      'note': clean,
    });
    await recordAudit(
      action: 'customer_adjust',
      entity: 'customer',
      entityId: customerId,
      details:
          '${amountPiasters > 0 ? '+' : ''}'
          '${(amountPiasters / 100).toStringAsFixed(2)} ج.م — $clean',
    );
    return id;
  }

  // ===========================================================================
  //  الفواتير المعلّقة (v9)
  // ===========================================================================

  /// تعليق سلة الكاشير لاستكمالها لاحقًا (تُحفظ كـ JSON).
  Future<int> holdCart({
    required String label,
    required String itemsJson,
    int totalPiasters = 0,
    int itemCount = 0,
    String? customerName,
  }) async {
    final clean = label.trim();
    if (clean.isEmpty) throw ArgumentError('اسم التعليق مطلوب');
    if (itemsJson.trim().isEmpty) {
      throw ArgumentError('السلة فارغة — لا يوجد ما يُعلَّق');
    }
    final db = await database;
    return db.insert(DbSchema.heldCarts, {
      'label': clean,
      'customer_name': (customerName?.trim().isEmpty ?? true)
          ? null
          : customerName!.trim(),
      'items_json': itemsJson,
      'total_piasters': totalPiasters < 0 ? 0 : totalPiasters,
      'item_count': itemCount < 0 ? 0 : itemCount,
    });
  }

  Future<List<Map<String, Object?>>> getHeldCarts() async {
    final db = await database;
    return db.query(DbSchema.heldCarts, orderBy: 'created_at DESC, id DESC');
  }

  Future<Map<String, Object?>?> getHeldCart(int id) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.heldCarts,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> deleteHeldCart(int id) async {
    final db = await database;
    await db.delete(DbSchema.heldCarts, where: 'id = ?', whereArgs: [id]);
  }

  // ===========================================================================
  //  الأصناف
  // ===========================================================================

  /// بحث سريع لشاشة الكاشير: بالاسم التجاري أو المادة الفعالة أو الباركود
  Future<List<Map<String, Object?>>> searchProducts(
    String query, {
    int? categoryId,
    int limit = 60,
  }) async {
    final db = await database;
    final q = query.trim();
    final like = '%$q%';
    final args = <Object?>[];
    final where = StringBuffer('is_active = 1');

    if (q.isNotEmpty) {
      final fts = _searchCondition(
        idColumn: 'id',
        barcodeColumn: 'barcode',
        query: q,
      );
      if (fts != null) {
        where.write(' AND ${fts.$1}');
        args.addAll(fts.$2);
      } else {
        where.write(' AND (name LIKE ? OR generic_name LIKE ? OR barcode = ?)');
        args.addAll([like, like, q]);
      }
    }
    if (categoryId != null) {
      where.write(' AND category_id = ?');
      args.add(categoryId);
    }

    return db.rawQuery(
      '''
      SELECT * FROM ${DbSchema.vProductStock}
      WHERE $where
      ORDER BY
        CASE WHEN barcode = ? THEN 0 WHEN name LIKE ? THEN 1 ELSE 2 END,
        sellable_quantity = 0,
        name
      LIMIT ?
      ''',
      [...args, q, '$q%', limit],
    );
  }

  /// جلب صنف بالباركود (قارئ الباركود في الكاشير)
  Future<Map<String, Object?>?> findByBarcode(String barcode) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.vProductStock,
      where: 'barcode = ? AND is_active = 1',
      whereArgs: [barcode.trim()],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// بيانات شاشة المخزون مع الفلاتر
  Future<List<Map<String, Object?>>> getInventory({
    InventoryFilter filter = InventoryFilter.all,
    String search = '',
    int? categoryId,
    int nearExpiryDays = 90,
    bool includeInactive = false,
  }) async {
    final db = await database;
    final where = <String>['1 = 1'];
    final args = <Object?>[];

    if (!includeInactive) where.add('is_active = 1');

    if (search.trim().isNotEmpty) {
      final fts = _searchCondition(
        idColumn: 'id',
        barcodeColumn: 'barcode',
        query: search,
      );
      if (fts != null) {
        where.add(fts.$1);
        args.addAll(fts.$2);
      } else {
        final like = '%${search.trim()}%';
        where.add(
          '(name LIKE ? OR generic_name LIKE ? OR barcode LIKE ? OR manufacturer LIKE ?)',
        );
        args.addAll([like, like, like, like]);
      }
    }
    if (categoryId != null) {
      where.add('category_id = ?');
      args.add(categoryId);
    }

    switch (filter) {
      case InventoryFilter.all:
        break;
      case InventoryFilter.noBarcode:
        where.add("(barcode IS NULL OR TRIM(barcode) = '')");
      case InventoryFilter.lowStock:
        where.add(
          'sellable_quantity > 0 AND sellable_quantity <= reorder_level',
        );
      case InventoryFilter.nearExpiry:
        where.add('nearest_expiry IS NOT NULL AND nearest_expiry <= ?');
        args.add(isoDate(DateTime.now().add(Duration(days: nearExpiryDays))));
      case InventoryFilter.expired:
        where.add('expired_quantity > 0');
      case InventoryFilter.outOfStock:
        where.add('sellable_quantity = 0');
    }

    return db.query(
      DbSchema.vProductStock,
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'name',
    );
  }

  /// صنف واحد من العرض المجمّع (لتحديث لوحة التفاصيل)
  Future<Map<String, Object?>?> getProductStock(int id) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.vProductStock,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// هل الباركود مستخدم لصنف آخر؟
  Future<bool> barcodeExists(String barcode, {int? excludeProductId}) async {
    final code = barcode.trim();
    if (code.isEmpty) return false;
    final db = await database;
    final rows = await db.query(
      DbSchema.products,
      columns: ['id'],
      where: excludeProductId == null
          ? 'barcode = ?'
          : 'barcode = ? AND id != ?',
      whereArgs: excludeProductId == null ? [code] : [code, excludeProductId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> insertProduct(Map<String, Object?> values) async {
    final db = await database;
    return db.insert(DbSchema.products, _cleanProduct(values));
  }

  /// إنشاء صنف جديد مع رصيد افتتاحي اختياري — في Transaction واحدة
  Future<int> createProduct(
    Map<String, Object?> values, {
    OpeningBatch? openingBatch,
  }) async {
    final db = await database;
    return db.transaction((txn) async {
      final productId = await txn.insert(
        DbSchema.products,
        _cleanProduct(values),
      );
      if (openingBatch != null && openingBatch.quantity > 0) {
        await _upsertBatchTxn(
          txn,
          productId: productId,
          batchNumber: openingBatch.batchNumber,
          expiryDate: openingBatch.expiryDate,
          quantity: openingBatch.quantity,
          costPiasters: openingBatch.costPiasters,
          supplierId: openingBatch.supplierId,
          reference: 'رصيد افتتاحي',
        );
      }
      await recordAudit(
        action: 'product_create',
        entity: 'product',
        entityId: productId,
        details: (values['name'] as String?)?.trim(),
        executor: txn,
      );
      await _indexProduct(txn, productId);
      return productId;
    });
  }

  Future<int> updateProduct(int id, Map<String, Object?> values) async {
    final db = await database;
    final changed = await db.update(
      DbSchema.products,
      _cleanProduct(values),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) {
      await _indexProduct(db, id);
      await recordAudit(
        action: 'product_update',
        entity: 'product',
        entityId: id,
        details: (values['name'] as String?)?.trim(),
      );
    }
    return changed;
  }

  /// أسماء كل الأصناف — تُستخدم لمنع التكرار عند استيراد دليل الأدوية.
  Future<List<String>> getAllProductNames() async {
    final db = await database;
    final rows = await db.query(DbSchema.products, columns: ['name']);
    return [
      for (final r in rows)
        if ((r['name'] as String?)?.trim().isNotEmpty ?? false)
          (r['name'] as String).trim(),
    ];
  }

  /// كل الباركودات المسجلة — لفحص التكرار قبل استيراد دفعة Excel.
  Future<List<String>> getAllBarcodes() async {
    final db = await database;
    final rows = await db.query(
      DbSchema.products,
      columns: ['barcode'],
      where: 'barcode IS NOT NULL',
    );
    return [
      for (final r in rows)
        if ((r['barcode'] as String?)?.trim().isNotEmpty ?? false)
          (r['barcode'] as String).trim(),
    ];
  }

  /// إدراج دفعة أصناف في Transaction واحدة — بلا تشغيلات (الرصيد يبدأ صفرًا).
  ///
  /// لا يعالج التكرار؛ استبعد الموجود مسبقًا قبل الاستدعاء. يعيد عدد المُدرج.
  Future<int> insertProductsBulk(List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return 0;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert(DbSchema.products, _cleanProduct(row));
      }
      await batch.commit(noResult: true);
    });
    if (_ftsReady) await _rebuildSearchIndex(db);
    await recordAudit(
      action: 'products_bulk_import',
      entity: 'product',
      details: '${rows.length} صنف',
    );
    return rows.length;
  }

  /// الباركود الفارغ يُخزن NULL (لأن العمود UNIQUE) + تحديث updated_at
  Map<String, Object?> _cleanProduct(Map<String, Object?> values) {
    final out = Map<String, Object?>.from(values);
    if (out.containsKey('barcode')) {
      final code = (out['barcode'] as String?)?.trim() ?? '';
      out['barcode'] = code.isEmpty ? null : code;
    }
    for (final key in const ['generic_name', 'manufacturer']) {
      if (out.containsKey(key)) {
        final v = (out[key] as String?)?.trim() ?? '';
        out[key] = v.isEmpty ? null : v;
      }
    }
    out['updated_at'] = DateTime.now()
        .toIso8601String()
        .replaceFirst('T', ' ')
        .substring(0, 19);
    return out;
  }

  Future<void> setProductActive(int id, {required bool active}) async {
    final db = await database;
    final changed = await db.update(
      DbSchema.products,
      _cleanProduct({'is_active': active ? 1 : 0}),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed > 0) {
      await recordAudit(
        action: active ? 'product_activate' : 'product_deactivate',
        entity: 'product',
        entityId: id,
      );
    }
  }

  // ===========================================================================
  //  التسعير السريع والباركود الداخلي
  // ===========================================================================

  /// صفوف شاشة التسعير: السعر الحالي + تكلفة آخر تشغيلة + الرصيد القابل للبيع.
  Future<List<Map<String, Object?>>> getPricingRows({
    String search = '',
    int? categoryId,
    bool onlyMissingPrice = false,
    bool onlyMissingBarcode = false,
    bool onlyMissingCost = false,
    bool onlyMissingStock = false,
    bool includeInactive = false,
    int limit = 500,
  }) async {
    final db = await database;
    final where = <String>['1 = 1'];
    final args = <Object?>[];

    if (!includeInactive) where.add('p.is_active = 1');
    if (onlyMissingPrice) where.add('p.sell_price_piasters <= 0');
    if (onlyMissingBarcode) {
      where.add("(p.barcode IS NULL OR TRIM(p.barcode) = '')");
    }
    if (onlyMissingCost) {
      where.add(
        'COALESCE((SELECT b.cost_piasters FROM ${DbSchema.batches} b '
        'WHERE b.product_id = p.id ORDER BY b.id DESC LIMIT 1), 0) <= 0',
      );
    }
    if (onlyMissingStock) {
      where.add('COALESCE(v.sellable_quantity, 0) <= 0');
    }
    if (categoryId != null) {
      where.add('p.category_id = ?');
      args.add(categoryId);
    }
    final q = search.trim();
    if (q.isNotEmpty) {
      final fts = _searchCondition(
        idColumn: 'p.id',
        barcodeColumn: 'p.barcode',
        query: q,
      );
      if (fts != null) {
        where.add(fts.$1);
        args.addAll(fts.$2);
      } else {
        where.add(
          '(p.name LIKE ? OR p.generic_name LIKE ? OR p.barcode LIKE ? OR '
          'p.manufacturer LIKE ?)',
        );
        final like = '%$q%';
        args.addAll([like, like, like, like]);
      }
    }

    return db.rawQuery(
      '''
      SELECT p.id, p.name, p.barcode, p.generic_name, p.sell_price_piasters,
             p.reorder_level, p.is_active, p.sub_units_per_unit, p.sub_unit_price_piasters,
             u.name AS unit_name, su.name AS sub_unit_name,
             c.name AS category_name,
             COALESCE(v.sellable_quantity, 0)   AS sellable_quantity,
             COALESCE(
               (SELECT b.cost_piasters FROM ${DbSchema.batches} b
                WHERE b.product_id = p.id
                ORDER BY b.id DESC LIMIT 1), 0) AS last_cost
      FROM ${DbSchema.products} p
      LEFT JOIN ${DbSchema.categories} c ON c.id = p.category_id
      LEFT JOIN ${DbSchema.units} u ON u.id = p.unit_id
      LEFT JOIN ${DbSchema.units} su ON su.id = p.sub_unit_id
      LEFT JOIN ${DbSchema.vProductStock} v ON v.id = p.id
      WHERE ${where.join(' AND ')}
      ORDER BY (p.sell_price_piasters <= 0) DESC, p.name COLLATE NOCASE
      LIMIT ?
      ''',
      [...args, limit],
    );
  }

  /// تحديث أسعار البيع وحدود التنبيه لعدة أصناف في Transaction واحدة.
  Future<int> updateProductPricesBulk(
    List<({int id, int sellPricePiasters, int reorderLevel})> rows,
  ) async {
    if (rows.isEmpty) return 0;
    final db = await database;
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceFirst('T', ' ')
        .substring(0, 19);
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final r in rows) {
        batch.rawUpdate(
          'UPDATE ${DbSchema.products} SET sell_price_piasters = ?, '
          'reorder_level = ?, updated_at = ? WHERE id = ?',
          [r.sellPricePiasters, r.reorderLevel, stamp, r.id],
        );
      }
      await batch.commit(noResult: true);
    });
    await recordAudit(
      action: 'pricing_bulk_update',
      entity: 'product',
      details: '${rows.length} صنف',
    );
    return rows.length;
  }

  /// تحديث التسعير السريع الشامل: سعر البيع، وسعر الشراء (التكلفة)، والكمية (الرصيد)، والباركود
  /// لعدة أصناف في Transaction واحدة موثقة.
  Future<int> updateQuickPricingBulk(
    List<
      ({
        int id,
        int sellPricePiasters,
        int? costPiasters,
        int? quantity,
        int? stripsPerBox,
        int reorderLevel,
        String? barcode,
        bool updateBarcode,
      })
    >
    rows,
  ) async {
    if (rows.isEmpty) return 0;
    final db = await database;
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceFirst('T', ' ')
        .substring(0, 19);

    await db.transaction((txn) async {
      for (final r in rows) {
        final strips = r.stripsPerBox;
        // 1) تحديث سعر البيع وحد الطلب على الصنف (والباركود وعدد الشرائط إن تم تعديلها)
        if (r.updateBarcode) {
          final cleanBarcode = (r.barcode?.trim().isEmpty ?? true)
              ? null
              : r.barcode!.trim();
          if (strips != null && strips > 0) {
            await txn.rawUpdate(
              'UPDATE ${DbSchema.products} SET sell_price_piasters = ?, '
              'reorder_level = ?, sub_units_per_unit = ?, '
              'sub_unit_id = COALESCE(sub_unit_id, (SELECT id FROM ${DbSchema.units} WHERE name = "شريط" LIMIT 1)), '
              'allow_sub_unit_sale = 1, barcode = ?, updated_at = ? WHERE id = ?',
              [
                r.sellPricePiasters,
                r.reorderLevel,
                strips,
                cleanBarcode,
                stamp,
                r.id,
              ],
            );
          } else {
            await txn.rawUpdate(
              'UPDATE ${DbSchema.products} SET sell_price_piasters = ?, '
              'reorder_level = ?, barcode = ?, updated_at = ? WHERE id = ?',
              [r.sellPricePiasters, r.reorderLevel, cleanBarcode, stamp, r.id],
            );
          }
          await _indexProduct(txn, r.id);
          await recordAudit(
            action: 'product_barcode_update',
            entity: 'product',
            entityId: r.id,
            details: cleanBarcode ?? '(حذف الباركود)',
            executor: txn,
          );
        } else {
          if (strips != null && strips > 0) {
            await txn.rawUpdate(
              'UPDATE ${DbSchema.products} SET sell_price_piasters = ?, '
              'reorder_level = ?, sub_units_per_unit = ?, '
              'sub_unit_id = COALESCE(sub_unit_id, (SELECT id FROM ${DbSchema.units} WHERE name = "شريط" LIMIT 1)), '
              'allow_sub_unit_sale = 1, updated_at = ? WHERE id = ?',
              [r.sellPricePiasters, r.reorderLevel, strips, stamp, r.id],
            );
          } else {
            await txn.rawUpdate(
              'UPDATE ${DbSchema.products} SET sell_price_piasters = ?, '
              'reorder_level = ?, updated_at = ? WHERE id = ?',
              [r.sellPricePiasters, r.reorderLevel, stamp, r.id],
            );
          }
        }

        // 2) تحديث التكلفة والكمية إن وُجدت
        if (r.costPiasters != null || r.quantity != null) {
          final batches = await txn.rawQuery(
            'SELECT id, quantity, cost_piasters FROM ${DbSchema.batches} '
            'WHERE product_id = ? ORDER BY id DESC',
            [r.id],
          );

          if (batches.isNotEmpty) {
            final latest = batches.first;
            final latestId = latest['id'] as int;

            // تحديث سعر الشراء (التكلفة)
            if (r.costPiasters != null) {
              await txn.rawUpdate(
                'UPDATE ${DbSchema.batches} SET cost_piasters = ? WHERE id = ?',
                [r.costPiasters, latestId],
              );
            }

            // تحديث الكمية (الرصيد)
            if (r.quantity != null) {
              final currentTotal = batches.fold<int>(
                0,
                (sum, b) => sum + ((b['quantity'] as num?)?.toInt() ?? 0),
              );
              final diff = r.quantity! - currentTotal;
              if (diff != 0) {
                final currentLatestQty =
                    (latest['quantity'] as num?)?.toInt() ?? 0;
                final newLatestQty = (currentLatestQty + diff).clamp(0, 999999);
                await txn.rawUpdate(
                  'UPDATE ${DbSchema.batches} SET quantity = ? WHERE id = ?',
                  [newLatestQty, latestId],
                );
                await txn.rawInsert(
                  'INSERT INTO ${DbSchema.stockMovements} '
                  '(product_id, batch_id, type, quantity, reference, created_at) '
                  'VALUES (?, ?, "adjustment", ?, "تسعير سريع وتعديل رصيد", ?)',
                  [r.id, latestId, diff, stamp],
                );
              }
            }
          } else {
            // صنف بدون أي تشغيلة مسجلة (رصيد 0)
            final qty = r.quantity ?? 0;
            final cost = r.costPiasters ?? 0;
            if (qty > 0 || cost > 0) {
              final defaultExpiry = DateTime.now()
                  .add(const Duration(days: 730))
                  .toIso8601String()
                  .substring(0, 10);
              final batchId = await txn.rawInsert(
                'INSERT INTO ${DbSchema.batches} '
                '(product_id, batch_number, expiry_date, quantity, initial_quantity, cost_piasters, created_at) '
                'VALUES (?, "OP-01", ?, ?, ?, ?, ?)',
                [r.id, defaultExpiry, qty, qty, cost, stamp],
              );
              if (qty > 0) {
                await txn.rawInsert(
                  'INSERT INTO ${DbSchema.stockMovements} '
                  '(product_id, batch_id, type, quantity, reference, created_at) '
                  'VALUES (?, ?, "purchase", ?, "رصيد افتتاحي (تسعير سريع)", ?)',
                  [r.id, batchId, qty, stamp],
                );
              }
            }
          }
        }
      }
    });

    await recordAudit(
      action: 'quick_pricing_bulk',
      entity: 'product',
      details: 'تحديث تسعير وتكلفة ورصيد لـ ${rows.length} صنف',
    );
    return rows.length;
  }

  /// توليد باركود داخلي (`29xxxxxx`) للأصناف التي لا باركود لها.
  ///
  /// [productId] لتوليد كود لصنف واحد فقط. يعيد عدد الأصناف التي أُضيف لها كود.
  Future<int> assignInternalBarcodes({int? productId}) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.products,
      columns: ['id', 'barcode'],
      where: productId == null ? null : 'id = ?',
      whereArgs: productId == null ? null : [productId],
    );
    var assigned = 0;
    await db.transaction((txn) async {
      for (final row in rows) {
        final current = ((row['barcode'] as String?) ?? '').trim();
        if (current.isNotEmpty) continue;
        final id = (row['id'] as num).toInt();
        final code = internalBarcodeFor(id);
        if (code == null) continue;
        try {
          await txn.update(
            DbSchema.products,
            {'barcode': code},
            where: 'id = ?',
            whereArgs: [id],
          );
          assigned++;
        } on DatabaseException catch (e) {
          // كود نادر يتعارض مع باركود شركة مسجل مسبقًا ← نتخطاه بلا فشل الدفعة
          if (!e.isUniqueConstraintError()) rethrow;
        }
      }
    });
    if (assigned > 0) {
      await recordAudit(
        action: 'barcode_generate',
        entity: 'product',
        entityId: productId,
        details: '$assigned صنف',
      );
    }
    return assigned;
  }

  /// مسح جميع الباركودات المسجلة لتبدأ الصيدلية قاعدة بياناتها خالية من أي كود
  /// ويقوم الصيدلي بإدخال باركود كل صنف بنفسه.
  Future<int> clearAllBarcodes() async {
    final db = await database;
    final count = await db.rawUpdate(
      "UPDATE ${DbSchema.products} SET barcode = NULL WHERE barcode IS NOT NULL AND barcode != ''",
    );
    if (_ftsReady) await _rebuildSearchIndex(db);
    await recordAudit(
      action: 'barcode_clear_all',
      entity: 'product',
      details: '$count صنف',
    );
    return count;
  }

  // ===========================================================================
  //  التشغيلات (Batches) و FEFO
  // ===========================================================================

  /// تشغيلات صنف مرتبة FEFO (الأقرب انتهاءً أولاً)
  Future<List<Map<String, Object?>>> getBatchesForProduct(
    int productId, {
    bool includeEmpty = false,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT b.*, s.name AS supplier_name,
             (b.expiry_date < date('now','localtime')) AS is_expired
      FROM ${DbSchema.batches} b
      LEFT JOIN ${DbSchema.suppliers} s ON s.id = b.supplier_id
      WHERE b.product_id = ? ${includeEmpty ? '' : 'AND b.quantity > 0'}
      ORDER BY b.expiry_date ASC, b.id ASC
      ''',
      [productId],
    );
  }

  /// استلام بضاعة: إضافة تشغيلة جديدة أو زيادة رصيد تشغيلة موجودة
  /// [quantity] بالوحدة الصغرى
  Future<int> receiveBatch({
    required int productId,
    required String batchNumber,
    required DateTime expiryDate,
    required int quantity,
    required int costPiasters,
    int? supplierId,
    String? reference,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError('الكمية المستلمة يجب أن تكون أكبر من صفر');
    }
    final db = await database;
    return db.transaction((txn) async {
      final batchId = await _upsertBatchTxn(
        txn,
        productId: productId,
        batchNumber: batchNumber,
        expiryDate: expiryDate,
        quantity: quantity,
        costPiasters: costPiasters,
        supplierId: supplierId,
        reference: reference,
      );
      await recordAudit(
        action: 'batch_receive',
        entity: 'product',
        entityId: productId,
        details:
            '$quantity وحدة — تشغيلة ${batchNumber.trim()} — '
            '${(costPiasters / 100).toStringAsFixed(2)} ج.م/وحدة كبرى',
        executor: txn,
      );
      return batchId;
    });
  }

  /// إضافة/دمج تشغيلة + تسجيل حركة الوارد (داخل Transaction قائمة)
  Future<int> _upsertBatchTxn(
    Transaction txn, {
    required int productId,
    required String batchNumber,
    required DateTime expiryDate,
    required int quantity,
    required int costPiasters,
    int? supplierId,
    String? reference,
  }) async {
    {
      await txn.rawInsert(
        '''
        INSERT INTO ${DbSchema.batches}
          (product_id, supplier_id, batch_number, expiry_date,
           quantity, initial_quantity, cost_piasters)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT (product_id, batch_number) DO UPDATE SET
          quantity         = quantity + excluded.quantity,
          initial_quantity = initial_quantity + excluded.quantity,
          cost_piasters    = excluded.cost_piasters,
          expiry_date      = excluded.expiry_date
        ''',
        [
          productId,
          supplierId,
          batchNumber.trim(),
          isoDate(expiryDate),
          quantity,
          quantity,
          costPiasters,
        ],
      );

      final row = await txn.query(
        DbSchema.batches,
        columns: ['id'],
        where: 'product_id = ? AND batch_number = ?',
        whereArgs: [productId, batchNumber.trim()],
        limit: 1,
      );
      final batchId = row.first['id'] as int;

      await txn.insert(DbSchema.stockMovements, {
        'product_id': productId,
        'batch_id': batchId,
        'type': 'purchase',
        'quantity': quantity,
        'reference': reference ?? 'استلام تشغيلة $batchNumber',
      });
      return batchId;
    }
  }

  /// البحث عن تشغيلة برقمها (للتنبيه عند الاستلام على تشغيلة موجودة)
  Future<Map<String, Object?>?> findBatch(
    int productId,
    String batchNumber,
  ) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.batches,
      where: 'product_id = ? AND batch_number = ?',
      whereArgs: [productId, batchNumber.trim()],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// جرد / تسوية رصيد تشغيلة إلى [newQuantity] (بالوحدة الصغرى)
  /// يُسجَّل الفرق كحركة "adjustment" (موجب = زيادة، سالب = عجز)
  Future<int> adjustBatchQuantity(
    int batchId, {
    required int newQuantity,
    required String reason,
  }) async {
    if (newQuantity < 0) {
      throw ArgumentError('الرصيد لا يمكن أن يكون سالباً');
    }
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('التشغيلة غير موجودة');
      final current = rows.first['quantity'] as int;
      final diff = newQuantity - current;
      if (diff == 0) return 0;

      await txn.update(
        DbSchema.batches,
        {'quantity': newQuantity},
        where: 'id = ?',
        whereArgs: [batchId],
      );
      await txn.insert(DbSchema.stockMovements, {
        'product_id': rows.first['product_id'],
        'batch_id': batchId,
        'type': 'adjustment',
        'quantity': diff,
        'reference': reason.trim().isEmpty ? 'تسوية جرد' : reason.trim(),
      });
      await recordAudit(
        action: 'batch_adjust',
        entity: 'batch',
        entityId: batchId,
        details:
            '${diff > 0 ? '+' : ''}$diff وحدة — '
            '${reason.trim().isEmpty ? 'تسوية جرد' : reason.trim()}',
        executor: txn,
      );
      return diff;
    });
  }

  /// صفوف «الجرد الشامل»: كل تشغيلة نشطة برصيد > 0 مع بيانات صنفها.
  /// البحث بالاسم أو المادة الفعالة أو الباركود أو رقم التشغيلة.
  Future<List<Map<String, Object?>>> getStocktakeSheet({
    String search = '',
  }) async {
    final db = await database;
    final q = search.trim();
    final args = <Object?>[];
    final where = StringBuffer('p.is_active = 1 AND b.quantity > 0');
    if (q.isNotEmpty) {
      where.write(
        ' AND (p.name LIKE ? OR p.generic_name LIKE ? OR p.barcode LIKE ? '
        'OR b.batch_number LIKE ?)',
      );
      final like = '%$q%';
      args.addAll([like, like, like, like]);
    }
    return db.rawQuery('''
      SELECT b.id AS batch_id, b.product_id, b.batch_number, b.expiry_date,
             b.quantity, b.cost_piasters,
             p.name AS product_name, p.generic_name, p.barcode,
             p.sub_units_per_unit AS per_unit,
             u.name AS unit_name, su.name AS sub_unit_name
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      JOIN ${DbSchema.units} u ON u.id = p.unit_id
      LEFT JOIN ${DbSchema.units} su ON su.id = p.sub_unit_id
      WHERE $where
      ORDER BY p.name COLLATE NOCASE, b.expiry_date, b.id
      ''', args);
  }

  /// حفظ الجرد الشامل في Transaction واحدة: يحدّث أرصدة التشغيلات الفعلية
  /// ويسجّل حركة adjustment لكل فرق. التشغيلات غير المذكورة في [counts] تبقى
  /// كما هي (أي «لم تُجرَد»).
  Future<({int changed, int increases, int decreases, int netUnits})>
  applyStocktake({
    required Map<int, int> counts,
    String reason = 'جرد دوري',
  }) async {
    for (final e in counts.entries) {
      if (e.key <= 0) throw ArgumentError('رقم تشغيلة غير صالح');
      if (e.value < 0) {
        throw ArgumentError('الكمية المجرودة لا تكون سالبة');
      }
    }
    if (counts.isEmpty) {
      return (changed: 0, increases: 0, decreases: 0, netUnits: 0);
    }
    final clean = reason.trim().isEmpty ? 'جرد دوري' : reason.trim();
    final db = await database;
    return db.transaction((txn) async {
      var changed = 0;
      var increases = 0;
      var decreases = 0;
      var net = 0;
      for (final entry in counts.entries) {
        final rows = await txn.query(
          DbSchema.batches,
          columns: ['product_id', 'quantity'],
          where: 'id = ?',
          whereArgs: [entry.key],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('التشغيلة رقم ${entry.key} غير موجودة');
        }
        final current = (rows.first['quantity'] as num).toInt();
        final diff = entry.value - current;
        if (diff == 0) continue;
        await txn.update(
          DbSchema.batches,
          {'quantity': entry.value},
          where: 'id = ?',
          whereArgs: [entry.key],
        );
        await txn.insert(DbSchema.stockMovements, {
          'product_id': rows.first['product_id'],
          'batch_id': entry.key,
          'type': 'adjustment',
          'quantity': diff,
          'reference': 'جرد شامل: $clean',
        });
        changed++;
        if (diff > 0) {
          increases++;
        } else {
          decreases++;
        }
        net += diff;
      }
      await recordAudit(
        action: 'stocktake',
        entity: 'batch',
        details:
            '$clean — $changed تشغيلة '
            '($increases زيادة / $decreases عجز، صافي $net وحدة)',
        executor: txn,
      );
      return (
        changed: changed,
        increases: increases,
        decreases: decreases,
        netUnits: net,
      );
    });
  }

  /// تعديل بيانات تشغيلة (رقم، صلاحية، تكلفة، مورد) دون المساس بالرصيد
  Future<void> updateBatchInfo(
    int batchId, {
    required String batchNumber,
    required DateTime expiryDate,
    required int costPiasters,
    int? supplierId,
  }) async {
    final db = await database;
    await db.update(
      DbSchema.batches,
      {
        'batch_number': batchNumber.trim(),
        'expiry_date': isoDate(expiryDate),
        'cost_piasters': costPiasters,
        'supplier_id': supplierId,
      },
      where: 'id = ?',
      whereArgs: [batchId],
    );
    await recordAudit(
      action: 'batch_edit',
      entity: 'batch',
      entityId: batchId,
      details:
          'تشغيلة ${batchNumber.trim()} — '
          '${(costPiasters / 100).toStringAsFixed(2)} ج.م',
    );
  }

  /// سجل حركات المخزون لصنف (الأحدث أولاً)
  Future<List<Map<String, Object?>>> getMovements(
    int productId, {
    int limit = 100,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT m.*, b.batch_number
      FROM ${DbSchema.stockMovements} m
      LEFT JOIN ${DbSchema.batches} b ON b.id = m.batch_id
      WHERE m.product_id = ?
      ORDER BY m.id DESC
      LIMIT ?
      ''',
      [productId, limit],
    );
  }

  /// ⭐ منطق FEFO (First-Expired, First-Out)
  /// يحدد الكمية المطلوب صرفها من كل تشغيلة صالحة، بدءاً بالأقرب انتهاءً.
  /// التشغيلات المنتهية لا تُصرف أبداً.
  /// يمكن تمريره داخل Transaction لضمان التناسق.
  Future<List<FefoAllocation>> allocateFefo(
    DatabaseExecutor executor, {
    required int productId,
    required int quantity,
    String productName = '',
  }) async {
    final rows = await executor.query(
      DbSchema.batches,
      columns: ['id', 'batch_number', 'expiry_date', 'quantity'],
      where: 'product_id = ? AND quantity > 0 AND expiry_date >= ?',
      whereArgs: [productId, today],
      orderBy: 'expiry_date ASC, id ASC',
    );

    var remaining = quantity;
    final allocations = <FefoAllocation>[];

    for (final r in rows) {
      if (remaining <= 0) break;
      final available = r['quantity'] as int;
      final take = math.min(remaining, available);
      allocations.add(
        FefoAllocation(
          batchId: r['id'] as int,
          batchNumber: r['batch_number'] as String,
          expiryDate: r['expiry_date'] as String,
          quantity: take,
        ),
      );
      remaining -= take;
    }

    if (remaining > 0) {
      throw InsufficientStockException(
        productId: productId,
        productName: productName,
        requested: quantity,
        available: quantity - remaining,
      );
    }
    return allocations;
  }

  /// التشغيلات التي ستنتهي خلال [withinDays] يوماً (تقرير قرب الانتهاء)
  Future<List<Map<String, Object?>>> getExpiringBatches({
    int withinDays = 90,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT b.*, p.name AS product_name, p.sub_units_per_unit,
             CAST(julianday(b.expiry_date) - julianday(date('now','localtime')) AS INTEGER)
               AS days_left
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      WHERE b.quantity > 0 AND b.expiry_date <= ?
      ORDER BY b.expiry_date ASC
      ''',
      [isoDate(DateTime.now().add(Duration(days: withinDays)))],
    );
  }

  /// إعدام تشغيلة منتهية (تصفير الرصيد مع تسجيل الحركة)
  Future<void> writeOffBatch(int batchId, {String? reason}) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final qty = rows.first['quantity'] as int;
      if (qty == 0) return;
      await txn.update(
        DbSchema.batches,
        {'quantity': 0},
        where: 'id = ?',
        whereArgs: [batchId],
      );
      await txn.insert(DbSchema.stockMovements, {
        'product_id': rows.first['product_id'],
        'batch_id': batchId,
        'type': 'expired',
        'quantity': -qty,
        'reference': reason ?? 'إعدام تشغيلة منتهية الصلاحية',
      });
      await recordAudit(
        action: 'batch_writeoff',
        entity: 'batch',
        entityId: batchId,
        details: '$qty وحدة — ${reason ?? 'إعدام تشغيلة منتهية'}',
        executor: txn,
      );
    });
  }

  // ===========================================================================
  //  الكتالوج: التصنيفات والموردين وإحصائيات المخزون
  // ===========================================================================

  /// التصنيفات مع عدد الأصناف النشطة في كل تصنيف
  Future<List<Map<String, Object?>>> getCategoriesWithCounts() async {
    final db = await database;
    return db.rawQuery('''
      SELECT c.*, COUNT(p.id) AS products_count
      FROM ${DbSchema.categories} c
      LEFT JOIN ${DbSchema.products} p ON p.category_id = c.id AND p.is_active = 1
      GROUP BY c.id
      ORDER BY c.sort_order, c.name
    ''');
  }

  Future<bool> categoryNameExists(String name, {int? excludeId}) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.categories,
      columns: ['id'],
      where: excludeId == null ? 'name = ?' : 'name = ? AND id != ?',
      whereArgs: excludeId == null ? [name.trim()] : [name.trim(), excludeId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> insertCategory(String name, {required int colorIndex}) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM ${DbSchema.categories}',
    );
    return db.insert(DbSchema.categories, {
      'name': name.trim(),
      'color': colorIndex,
      'sort_order': (rows.first['next'] as int?) ?? 0,
    });
  }

  Future<void> updateCategory(
    int id, {
    required String name,
    required int colorIndex,
  }) async {
    final db = await database;
    await db.update(
      DbSchema.categories,
      {'name': name.trim(), 'color': colorIndex},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// حذف تصنيف — الأصناف المرتبطة تصبح "بدون تصنيف" (ON DELETE SET NULL)
  Future<void> deleteCategory(int id) async {
    final db = await database;
    await db.delete(DbSchema.categories, where: 'id = ?', whereArgs: [id]);
  }

  /// تحريك تصنيف لأعلى/لأسفل في الترتيب
  Future<void> reorderCategories(List<int> orderedIds) async {
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (var i = 0; i < orderedIds.length; i++) {
        batch.update(
          DbSchema.categories,
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [orderedIds[i]],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<int> insertSupplier(
    String name, {
    String? phone,
    String? address,
  }) async {
    final db = await database;
    return db
        .insert(DbSchema.suppliers, {
          'name': name.trim(),
          'phone': (phone?.trim().isEmpty ?? true) ? null : phone!.trim(),
          'address': (address?.trim().isEmpty ?? true) ? null : address!.trim(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore)
        .then((id) async {
          if (id != 0) return id;
          // موجود مسبقاً بنفس الاسم — نرجع معرّفه
          final rows = await db.query(
            DbSchema.suppliers,
            columns: ['id'],
            where: 'name = ?',
            whereArgs: [name.trim()],
            limit: 1,
          );
          return rows.first['id'] as int;
        });
  }

  /// إحصائيات لوحة المخزون (كل القيم المالية بالقرش)
  Future<InventoryStats> inventoryStats({int nearExpiryDays = 90}) async {
    final db = await database;
    final limit = isoDate(DateTime.now().add(Duration(days: nearExpiryDays)));

    final batchRows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN b.expiry_date >= date('now','localtime')
          THEN b.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit END), 0) AS cost_value,
        COALESCE(SUM(CASE WHEN b.expiry_date >= date('now','localtime')
          THEN b.quantity * 1.0 * p.sell_price_piasters / p.sub_units_per_unit END), 0) AS retail_value,
        COUNT(CASE WHEN b.expiry_date >= date('now','localtime') AND b.expiry_date <= ? THEN 1 END)
          AS near_expiry_batches,
        COUNT(CASE WHEN b.expiry_date < date('now','localtime') THEN 1 END) AS expired_batches,
        COALESCE(SUM(CASE WHEN b.expiry_date < date('now','localtime')
          THEN b.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit END), 0) AS expired_value
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      WHERE b.quantity > 0 AND p.is_active = 1
      ''',
      [limit],
    );

    final productRows = await db.rawQuery('''
      SELECT
        COUNT(*) AS active_products,
        COUNT(CASE WHEN sellable_quantity = 0 THEN 1 END) AS out_of_stock,
        COUNT(CASE WHEN sellable_quantity > 0 AND sellable_quantity <= reorder_level THEN 1 END)
          AS low_stock
      FROM ${DbSchema.vProductStock}
      WHERE is_active = 1
    ''');

    final b = batchRows.first;
    final p = productRows.first;
    int n(Object? v) => (v as num?)?.round() ?? 0;

    return InventoryStats(
      activeProducts: n(p['active_products']),
      outOfStock: n(p['out_of_stock']),
      lowStock: n(p['low_stock']),
      nearExpiryBatches: n(b['near_expiry_batches']),
      expiredBatches: n(b['expired_batches']),
      costValuePiasters: n(b['cost_value']),
      retailValuePiasters: n(b['retail_value']),
      expiredValuePiasters: n(b['expired_value']),
    );
  }

  /// تنبيهات بدء التشغيل: تشغيلات منتهية، وقاربت على الانتهاء، وأصناف
  /// رصيدها عند حد إعادة الطلب أو أقل. النتائج محدودة بـ [limit] لكل فئة.
  Future<Map<String, List<Map<String, Object?>>>> getStartupAlerts({
    int nearExpiryDays = 90,
    int limit = 100,
  }) async {
    final db = await database;
    final nearLimit = isoDate(
      DateTime.now().add(Duration(days: nearExpiryDays)),
    );

    final expired = await db.rawQuery(
      '''
      SELECT b.id AS batch_id, b.product_id, b.batch_number, b.expiry_date,
             b.quantity, b.cost_piasters,
             p.name AS product_name,
             p.sub_units_per_unit AS per_unit,
             u.name AS unit_name,
             CAST(julianday(b.expiry_date) - julianday(date('now','localtime'))
                  AS INTEGER) AS days_left
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      LEFT JOIN ${DbSchema.units} u ON u.id = p.unit_id
      WHERE b.quantity > 0 AND p.is_active = 1
        AND b.expiry_date < date('now','localtime')
      ORDER BY b.expiry_date, p.name COLLATE NOCASE
      LIMIT ?
      ''',
      [limit],
    );

    final nearExpiry = await db.rawQuery(
      '''
      SELECT b.id AS batch_id, b.product_id, b.batch_number, b.expiry_date,
             b.quantity, b.cost_piasters,
             p.name AS product_name,
             p.sub_units_per_unit AS per_unit,
             u.name AS unit_name,
             CAST(julianday(b.expiry_date) - julianday(date('now','localtime'))
                  AS INTEGER) AS days_left
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      LEFT JOIN ${DbSchema.units} u ON u.id = p.unit_id
      WHERE b.quantity > 0 AND p.is_active = 1
        AND b.expiry_date >= date('now','localtime')
        AND b.expiry_date <= ?
      ORDER BY b.expiry_date, p.name COLLATE NOCASE
      LIMIT ?
      ''',
      [nearLimit, limit],
    );

    final lowStock = await db.rawQuery(
      '''
      SELECT id AS product_id, name AS product_name,
             sellable_quantity, reorder_level,
             unit_name, sub_unit_name, sub_units_per_unit AS per_unit,
             nearest_expiry
      FROM ${DbSchema.vProductStock}
      WHERE is_active = 1 AND sellable_quantity > 0
        AND sellable_quantity <= reorder_level
      ORDER BY (sellable_quantity * 1.0 /
                CASE WHEN reorder_level > 0 THEN reorder_level ELSE 1 END) ASC,
               name COLLATE NOCASE
      LIMIT ?
      ''',
      [limit],
    );

    return {
      'expired': expired,
      'near_expiry': nearExpiry,
      'low_stock': lowStock,
    };
  }

  // ===========================================================================
  //  المبيعات (الكاشير)
  // ===========================================================================

  /// ⭐ إتمام عملية البيع — كل الخطوات داخل Transaction واحدة:
  /// 1) التحقق من السلة والمبلغ المدفوع
  /// 2) إنشاء الفاتورة برقم تسلسلي يومي
  /// 3) تخصيص الكميات من التشغيلات بمنطق FEFO
  /// 4) خصم الأرصدة + تسجيل البنود + تسجيل حركات المخزون
  /// أي خطأ يلغي العملية بالكامل (Rollback) ولا يتأثر المخزون.
  ///
  /// الحسابات (كلها بالقرش):
  ///   subtotal        = Σ إجمالي البنود قبل الخصم
  ///   itemsDiscount   = Σ خصومات الأصناف
  ///   invoiceDiscount = خصم الفاتورة (يُطبق بعد خصم الأصناف)
  ///   total           = subtotal − itemsDiscount − invoiceDiscount
  /// تُعاد الحسابات هنا دائماً ولا نعتمد على أرقام الواجهة.
  Future<SaleResult> checkout({
    required List<CheckoutLine> lines,
    required int paidPiasters,
    int invoiceDiscountPiasters = 0,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? customerName,
    String? notes,
    bool requireOpenShift = false,
    int? customerId,
    bool onCredit = false,
    bool enforceCreditLimit = true,
  }) async {
    // ---------------- 1) التحقق ----------------
    if (lines.isEmpty) {
      throw const CheckoutException('السلة فارغة — أضف صنفاً واحداً على الأقل');
    }
    if (onCredit && customerId == null) {
      throw const CheckoutException(
        'البيع الآجل يتطلب اختيار عميل مسجل — أضف العميل أولاً',
      );
    }
    for (final l in lines) {
      if (l.quantity <= 0) {
        throw CheckoutException('كمية غير صالحة للصنف "${l.productName}"');
      }
      if (l.grossPiasters < 0 ||
          l.discountPiasters < 0 ||
          l.discountPiasters > l.grossPiasters) {
        throw CheckoutException('قيمة خصم غير صالحة للصنف "${l.productName}"');
      }
    }

    final subtotal = lines.fold<int>(0, (s, l) => s + l.grossPiasters);
    final itemsDiscount = lines.fold<int>(0, (s, l) => s + l.discountPiasters);
    final afterItems = subtotal - itemsDiscount;
    final invoiceDiscount = math.min(
      math.max(invoiceDiscountPiasters, 0),
      afterItems,
    );
    final total = afterItems - invoiceDiscount;

    if (!onCredit &&
        paymentMethod == PaymentMethod.cash &&
        paidPiasters < total) {
      throw const CheckoutException('المبلغ المدفوع أقل من إجمالي الفاتورة');
    }
    final paid = onCredit
        ? 0
        : (paymentMethod == PaymentMethod.cash ? paidPiasters : total);
    final change = paid - total;
    final creditPiasters = onCredit ? total : 0;
    final cleanCustomer = (customerName?.trim().isEmpty ?? true)
        ? null
        : customerName!.trim();

    final db = await database;
    return db.transaction((txn) async {
      // ---------------- 2) الوردية + حالة الأصناف (داخل الـ Transaction) ----------------
      // التحقق هنا وليس في الواجهة فقط: الواجهة قد تكون قديمة (وردية أُغلقت، صنف أُوقف)
      final shiftId = await openShiftId(txn);
      if (requireOpenShift && shiftId == null) {
        throw const CheckoutException(
          'لا توجد وردية مفتوحة — افتح وردية ثم أعد المحاولة',
        );
      }
      final perUnitByProduct = <int, int>{};
      for (final productId in {for (final l in lines) l.productId}) {
        final rows = await txn.query(
          DbSchema.products,
          columns: ['name', 'is_active', 'sub_units_per_unit'],
          where: 'id = ?',
          whereArgs: [productId],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const CheckoutException('صنف غير موجود في قاعدة البيانات');
        }
        if ((rows.first['is_active'] as int? ?? 0) != 1) {
          throw CheckoutException(
            'الصنف "${rows.first['name']}" موقوف — احذفه من السلة',
          );
        }
        perUnitByProduct[productId] = math.max(
          1,
          (rows.first['sub_units_per_unit'] as int?) ?? 1,
        );
      }

      // ---------------- 3) رأس الفاتورة ----------------
      final invoiceNumber = await _nextInvoiceNumber(txn);

      // البيع الآجل: عميل مسجل + فحص حد الائتمان داخل نفس الـ Transaction
      String? creditCustomerName;
      if (onCredit && customerId != null) {
        final custRows = await txn.query(
          DbSchema.customers,
          where: 'id = ?',
          whereArgs: [customerId],
          limit: 1,
        );
        if (custRows.isEmpty) {
          throw const CheckoutException('العميل غير موجود');
        }
        final cust = custRows.first;
        creditCustomerName = (cust['name'] as String?)?.trim();
        if ((cust['is_active'] as int? ?? 0) != 1) {
          throw CheckoutException('العميل "$creditCustomerName" موقوف');
        }
        final limit = (cust['credit_limit_piasters'] as num?)?.toInt() ?? 0;
        if (enforceCreditLimit && limit > 0) {
          final balRow = (await txn.rawQuery(
            'SELECT COALESCE(SUM(amount_piasters), 0) AS v '
            'FROM ${DbSchema.customerLedger} WHERE customer_id = ?',
            [customerId],
          )).first;
          final balance = (balRow['v'] as num?)?.toInt() ?? 0;
          if (balance + total > limit) {
            throw CheckoutException(
              'الحد الائتماني للعميل "$creditCustomerName" لا يكفي — '
              'المديونية الحالية ${balance ~/ 100} ج.م والحد ${limit ~/ 100} ج.م',
            );
          }
        }
      }

      final saleId = await txn.insert(DbSchema.sales, {
        'shift_id': shiftId,
        'invoice_number': invoiceNumber,
        'subtotal_piasters': subtotal,
        'items_discount_piasters': itemsDiscount,
        'discount_piasters': invoiceDiscount,
        'total_piasters': total,
        'paid_piasters': paid,
        'change_piasters': change,
        'payment_method': paymentMethod.code,
        'customer_id': customerId,
        'customer_name': cleanCustomer ?? creditCustomerName,
        'credit_piasters': creditPiasters,
        'notes': notes,
      });

      if (onCredit && customerId != null) {
        await txn.insert(DbSchema.customerLedger, {
          'customer_id': customerId,
          'kind': 'sale',
          'amount_piasters': total,
          'reference': invoiceNumber,
          'note': 'فاتورة آجلة',
        });
      }

      final allAllocations = <int, List<FefoAllocation>>{};

      for (final line in lines) {
        // ---------------- 3) تخصيص FEFO ----------------
        // داخل نفس الـ Transaction: إن تكرر الصنف في سطرين (علبة + شريط)
        // فالسطر الثاني يرى الأرصدة بعد خصم الأول.
        final allocations = await allocateFefo(
          txn,
          productId: line.productId,
          quantity: line.quantity,
          productName: line.productName,
        );

        // توزيع إجمالي البند وخصمه على التشغيلات بالتناسب مع الكمية
        final weights = [for (final a in allocations) a.quantity];
        final grossParts = splitProportionally(line.grossPiasters, weights);
        final discountParts = splitProportionally(
          line.discountPiasters,
          weights,
        );

        // ---------------- 4) الخصم من الأرصدة والتسجيل ----------------
        for (var i = 0; i < allocations.length; i++) {
          final a = allocations[i];
          final updated = await txn.rawUpdate(
            'UPDATE ${DbSchema.batches} SET quantity = quantity - ? '
            'WHERE id = ? AND quantity >= ?',
            [a.quantity, a.batchId, a.quantity],
          );
          if (updated != 1) {
            // حماية إضافية في حال تعديل الرصيد من نافذة أخرى
            throw InsufficientStockException(
              productId: line.productId,
              productName: line.productName,
              requested: line.quantity,
              available: 0,
            );
          }
          // لقطة التكلفة وقت البيع (تكلفة التشغيلة للوحدة الكبرى ÷ عدد الصغرى × الكمية)
          final costRow = await txn.query(
            DbSchema.batches,
            columns: ['cost_piasters'],
            where: 'id = ?',
            whereArgs: [a.batchId],
            limit: 1,
          );
          final unitCost = (costRow.first['cost_piasters'] as int?) ?? 0;
          await txn.insert(DbSchema.saleItems, {
            'sale_id': saleId,
            'product_id': line.productId,
            'batch_id': a.batchId,
            'quantity': a.quantity,
            'unit_price_piasters': line.unitPricePiasters,
            'discount_piasters': discountParts[i],
            'line_total_piasters': grossParts[i] - discountParts[i],
            'cost_piasters':
                (a.quantity * unitCost / perUnitByProduct[line.productId]!)
                    .round(),
          });
          await txn.insert(DbSchema.stockMovements, {
            'product_id': line.productId,
            'batch_id': a.batchId,
            'type': 'sale',
            'quantity': -a.quantity,
            'reference': invoiceNumber,
          });
        }
        (allAllocations[line.productId] ??= []).addAll(allocations);
      }

      await recordAudit(
        action: onCredit ? 'credit_sale' : 'sale',
        entity: 'sale',
        entityId: saleId,
        details:
            '$invoiceNumber — ${(total / 100).toStringAsFixed(2)} ج.م'
            '${onCredit ? ' (آجل)' : ''}',
        executor: txn,
      );

      return SaleResult(
        saleId: saleId,
        invoiceNumber: invoiceNumber,
        createdAt: DateTime.now(),
        paymentMethod: paymentMethod,
        subtotalPiasters: subtotal,
        itemsDiscountPiasters: itemsDiscount,
        invoiceDiscountPiasters: invoiceDiscount,
        totalPiasters: total,
        paidPiasters: paid,
        changePiasters: change,
        creditPiasters: creditPiasters,
        customerName: cleanCustomer ?? creditCustomerName,
        allocations: allAllocations,
      );
    });
  }

  /// توزيع مبلغ صحيح (بالقرش) على أجزاء بالتناسب مع الأوزان
  /// مع ضمان أن مجموع الأجزاء = المبلغ بالضبط (الفرق يُضاف للجزء الأخير).
  static List<int> splitProportionally(int amount, List<int> weights) =>
      MoneyMath.splitProportionally(amount, weights);

  /// رقم فاتورة تسلسلي يومي بالشكل: INV-20250115-0007
  Future<String> _nextInvoiceNumber(DatabaseExecutor ex) => nextDailyNumber(
    ex,
    table: DbSchema.sales,
    column: 'invoice_number',
    code: 'INV',
    width: 4,
  );

  /// الرقم التسلسلي اليومي التالي لمستند (فاتورة/مرتجع/وردية).
  /// يعتمد على أكبر رقم مستخدم (MAX) وليس العدد (COUNT) ← لا تكرار حتى لو وُجدت فجوات.
  static Future<String> nextDailyNumber(
    DatabaseExecutor ex, {
    required String table,
    required String column,
    required String code,
    required int width,
  }) async {
    final prefix = '$code-${today.replaceAll('-', '')}-';
    final rows = await ex.rawQuery(
      'SELECT MAX(CAST(substr($column, ?) AS INTEGER)) AS m FROM $table WHERE $column LIKE ?',
      [prefix.length + 1, '$prefix%'],
    );
    final next = ((rows.first['m'] as num?)?.toInt() ?? 0) + 1;
    return '$prefix${next.toString().padLeft(width, '0')}';
  }

  /// معرّف الوردية المفتوحة حالياً (null = لا توجد)
  static Future<int?> openShiftId(DatabaseExecutor ex) async {
    final rows = await ex.query(
      DbSchema.shifts,
      columns: ['id'],
      where: "status = 'open'",
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['id'] as int?;
  }

  /// هل للصنف تشغيلات أو مبيعات؟ (يمنع تغيير معامل الوحدات بعد وجود أرصدة)
  Future<bool> productHasHistory(int productId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT EXISTS(SELECT 1 FROM ${DbSchema.batches} WHERE product_id = ?)
          OR EXISTS(SELECT 1 FROM ${DbSchema.saleItems} WHERE product_id = ?) AS h
      ''',
      [productId, productId],
    );
    return ((rows.first['h'] as num?) ?? 0) != 0;
  }

  /// بيانات حديثة لمجموعة أصناف (لمزامنة سلة الكاشير بعد أي تغيير في المخزون)
  Future<List<Map<String, Object?>>> getProductsStock(Iterable<int> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return const [];
    final db = await database;
    return db.query(
      DbSchema.vProductStock,
      where: 'id IN (${List.filled(list.length, '?').join(',')})',
      whereArgs: list,
    );
  }

  /// فواتير يوم معين (افتراضياً اليوم)
  Future<List<Map<String, Object?>>> getSales({DateTime? day}) async {
    final db = await database;
    return db.query(
      DbSchema.sales,
      where: 'date(created_at) = ?',
      whereArgs: [isoDate(day ?? DateTime.now())],
      orderBy: 'id DESC',
    );
  }

  /// بنود فاتورة مع أسماء الأصناف وأرقام التشغيلات
  Future<List<Map<String, Object?>>> getSaleItems(int saleId) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT si.*, p.name AS product_name, b.batch_number, b.expiry_date
      FROM ${DbSchema.saleItems} si
      JOIN ${DbSchema.products} p ON p.id = si.product_id
      JOIN ${DbSchema.batches}  b ON b.id = si.batch_id
      WHERE si.sale_id = ?
      ORDER BY si.id
      ''',
      [saleId],
    );
  }

  /// ملخص مبيعات اليوم (للوحة الكاشير)
  Future<({int invoices, int totalPiasters})> todaySummary() async {
    final db = await database;
    // الإجمالي صافٍ: مبيعات اليوم − مرتجعات اليوم (المرتجع يُحسب في يوم حدوثه)
    final rows = await db.rawQuery('''
      SELECT
        (SELECT COUNT(*) FROM ${DbSchema.sales}
          WHERE date(created_at) = date('now','localtime')) AS invoices,
        (SELECT COALESCE(SUM(total_piasters), 0) FROM ${DbSchema.sales}
          WHERE date(created_at) = date('now','localtime'))
        - (SELECT COALESCE(SUM(refund_piasters), 0) FROM ${DbSchema.returns}
          WHERE date(created_at) = date('now','localtime')) AS total
      ''');
    return (
      invoices: (rows.first['invoices'] as int?) ?? 0,
      totalPiasters: (rows.first['total'] as int?) ?? 0,
    );
  }
}
