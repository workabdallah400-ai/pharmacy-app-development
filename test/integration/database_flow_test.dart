// اختبارات تكامل على SQLite حقيقي (ملف مؤقت) — تغطي المعاملات بين الوحدات:
// الكاشير ↔ المخزون ↔ المرتجعات ↔ الورديات ↔ الترحيل ↔ الاستعادة ↔ مزامنة Riverpod
//
// التشغيل: flutter test test/integration
// (Linux: sudo apt install libsqlite3-dev — Windows: ضع sqlite3.dll في PATH)

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_pos/core/audit/audit_session.dart';
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:pharmacy_pos/core/database/db_schema.dart';
import 'package:pharmacy_pos/core/database/sales_dao.dart';
import 'package:pharmacy_pos/core/database/seed_data.dart';
import 'package:pharmacy_pos/core/database/shifts_dao.dart';
import 'package:pharmacy_pos/core/database/users_dao.dart';
import 'package:pharmacy_pos/core/providers/core_providers.dart';
import 'package:pharmacy_pos/features/pos/application/cart_notifier.dart';
import 'package:pharmacy_pos/features/pos/domain/cart_hold.dart';
import 'package:pharmacy_pos/features/pos/domain/pos_product.dart';
import 'package:pharmacy_pos/features/inventory/application/inventory_actions.dart';
import 'package:pharmacy_pos/features/inventory/domain/pricing_models.dart';
import 'package:pharmacy_pos/features/inventory/domain/startup_alerts.dart';
import 'package:pharmacy_pos/features/users/application/users_actions.dart';
import 'package:pharmacy_pos/features/users/application/users_providers.dart';
import 'package:pharmacy_pos/features/users/domain/user_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late Directory tmp;
late String dbPath;
late DatabaseHelper db;

typedef Seeded = ({int productId, int expired, int near, int far});

/// صنف: العلبة = 2 شريط بسعر 66 ج.م — ثلاث تشغيلات: منتهية (4) ، قريبة (4) ، بعيدة (10)
Future<Seeded> seedProduct() async {
  final d = await db.database;
  final unitId =
      (await d.query('units', where: "name = 'علبة'")).first['id']! as int;
  final subId =
      (await d.query('units', where: "name = 'شريط'")).first['id']! as int;
  final pid = await db.createProduct({
    'name': 'بانادول اكسترا',
    'barcode': '6221000000010',
    'unit_id': unitId,
    'sub_unit_id': subId,
    'sub_units_per_unit': 2,
    'sell_price_piasters': 6600,
    'allow_sub_unit_sale': 1,
  });
  final now = DateTime.now();
  Future<int> batch(String no, int days, int qty) => db.receiveBatch(
    productId: pid,
    batchNumber: no,
    expiryDate: now.add(Duration(days: days)),
    quantity: qty,
    costPiasters: 5000,
  );
  return (
    productId: pid,
    expired: await batch('EXP-1', -10, 4),
    near: await batch('NEAR-1', 20, 4),
    far: await batch('FAR-1', 400, 10),
  );
}

Future<int> qtyOf(int batchId) async {
  final d = await db.database;
  final r = await d.query(
    'batches',
    columns: ['quantity'],
    where: 'id = ?',
    whereArgs: [batchId],
  );
  return r.first['quantity']! as int;
}

Future<int> count(String table) async {
  final d = await db.database;
  return (await d.rawQuery('SELECT COUNT(*) AS c FROM $table')).first['c']!
      as int;
}

Future<Set<String>> columnsOf(Database d, String table) async => {
  for (final r in await d.rawQuery('PRAGMA table_info($table)'))
    r['name']! as String,
};

CheckoutLine strips(int productId, int n) => CheckoutLine(
  productId: productId,
  productName: 'بانادول اكسترا',
  quantity: n,
  grossPiasters: n * 3300,
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    DatabaseHelper.seedDemoData = false;
    DatabaseHelper.seedCatalogData = false;
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('pharmacy_test_');
    dbPath = p.join(tmp.path, 'database', 'test.db');
    db = DatabaseHelper.withPath(dbPath);
  });

  tearDown(() async {
    AuditSession.signOut();
    await db.close();
    await tmp.delete(recursive: true);
  });

  // ===========================================================================
  group('المخطط والترحيل', () {
    test(
      'الإنشاء الجديد = أحدث إصدار بكل الأعمدة (نفس نتيجة الترحيل)',
      () async {
        final d = await db.database;
        expect(await d.getVersion(), DbSchema.version);
        expect(
          await columnsOf(d, 'sales'),
          containsAll([
            'shift_id',
            'returned_piasters',
            'items_discount_piasters',
          ]),
        );
        expect(
          await columnsOf(d, 'sale_items'),
          containsAll(['cost_piasters', 'discount_piasters']),
        );
        expect(await columnsOf(d, 'returns'), contains('shift_id'));
        expect(await count('shifts'), 0);
        expect(await count('categories'), SeedData.categories.length);
        final settings = await db.getSettings();
        expect(settings['require_open_shift'], '1');
        expect(settings['return_window_days'], '14');
      },
    );

    test(
      'ترحيل قاعدة v1 حقيقية إلى أحدث إصدار مع تعبئة البيانات ونسخة أمان',
      () async {
        // ---- بناء ملف v1 مجمّد (المخطط كما صدر في الإصدار الأول) ----
        await Directory(p.dirname(dbPath)).create(recursive: true);
        const v1Sales = '''
        CREATE TABLE sales (
          id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_number TEXT NOT NULL UNIQUE,
          subtotal_piasters INTEGER NOT NULL, discount_piasters INTEGER NOT NULL DEFAULT 0,
          total_piasters INTEGER NOT NULL, paid_piasters INTEGER NOT NULL,
          change_piasters INTEGER NOT NULL DEFAULT 0, payment_method TEXT NOT NULL DEFAULT 'cash',
          customer_name TEXT, notes TEXT, status TEXT NOT NULL DEFAULT 'completed',
          created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))''';
        const v1SaleItems = '''
        CREATE TABLE sale_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL REFERENCES sales(id),
          product_id INTEGER NOT NULL REFERENCES products(id), batch_id INTEGER NOT NULL REFERENCES batches(id),
          quantity INTEGER NOT NULL, unit_price_piasters INTEGER NOT NULL, line_total_piasters INTEGER NOT NULL)''';
        final laterTables = RegExp(
          r'returns|return_items|shifts|cash_movements|idx_sales_customer',
        );
        final v1Statements = [
          for (final s in DbSchema.createStatements)
            if (RegExp(r'CREATE TABLE sales\s*\(').hasMatch(s))
              v1Sales
            else if (RegExp(r'CREATE TABLE sale_items\s*\(').hasMatch(s))
              v1SaleItems
            else if (!laterTables.hasMatch(s))
              s,
        ];

        final legacy = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (d, _) async {
              for (final s in v1Statements) {
                await d.execute(s);
              }
              await d.insert('units', {'id': 1, 'name': 'علبة'});
              await d.insert('settings', {
                'key': 'pharmacy_name',
                'value': 'صيدلية قديمة',
              });
              await d.insert('products', {
                'id': 1,
                'name': 'صنف قديم',
                'unit_id': 1,
                'sub_units_per_unit': 2,
                'sell_price_piasters': 6600,
              });
              await d.insert('batches', {
                'id': 1,
                'product_id': 1,
                'batch_number': 'OLD',
                'expiry_date': '2099-12-31',
                'quantity': 6,
                'initial_quantity': 10,
                'cost_piasters': 5000,
              });
              await d.insert('sales', {
                'id': 1,
                'invoice_number': 'INV-20240101-0001',
                'subtotal_piasters': 13200,
                'total_piasters': 13200,
                'paid_piasters': 13200,
              });
              await d.insert('sale_items', {
                'sale_id': 1,
                'product_id': 1,
                'batch_id': 1,
                'quantity': 4,
                'unit_price_piasters': 3300,
                'line_total_piasters': 13200,
              });
            },
          ),
        );
        await legacy.close();

        // ---- الفتح بالبرنامج الحالي ← الترحيل ----
        final d = await db.database;
        expect(await d.getVersion(), DbSchema.version);
        final migratedCategories = await d.query(
          'categories',
          columns: ['name'],
        );
        expect(
          migratedCategories.map((r) => r['name']),
          containsAll([
            'قطرة العين والأذن',
            'أدوية المسالك البولية',
            'أدوية الغدة والهرمونات',
          ]),
        );
        expect(
          await columnsOf(d, 'sales'),
          containsAll([
            'shift_id',
            'returned_piasters',
            'items_discount_piasters',
          ]),
        );
        expect(
          (await d.query('sale_items')).first['cost_piasters'],
          4 * 5000 ~/ 2,
          reason: 'تعبئة لقطة التكلفة',
        );
        expect(
          (await db.getSettings())['pharmacy_name'],
          'صيدلية قديمة',
          reason: 'البيانات القديمة محفوظة',
        );
        expect(
          (await db.getSettings())['require_open_shift'],
          '1',
          reason: 'الإعدادات الجديدة أضيفت',
        );

        final backups = await db.listBackups();
        expect(
          backups.any(
            (b) =>
                p.basename(b.path).startsWith('pharmacy_before_migration_v1_'),
          ),
          isTrue,
        );

        // القاعدة المُرحّلة صالحة للعمل الكامل
        await db.processReturn(
          saleId: 1,
          lines: const [ReturnLineInput(saleItemId: 1, quantity: 4)],
        );
        expect(await qtyOf(1), 10);
      },
    );

    test('ترفض فتح قاعدة من إصدار أحدث بدل تلفها', () async {
      await Directory(p.dirname(dbPath)).create(recursive: true);
      final future = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: DbSchema.version + 1,
          onCreate: (d, _) async {},
        ),
      );
      await future.close();
      await expectLater(db.database, throwsA(isA<UnsupportedError>()));
    });
  });

  // ===========================================================================
  group('الكاشير و FEFO', () {
    test('يصرف من الأقرب انتهاءً ويتخطى المنتهي — مع لقطة التكلفة', () async {
      final s = await seedProduct();
      final result = await db.checkout(
        lines: [strips(s.productId, 6)],
        paidPiasters: 19800,
      );

      expect(await qtyOf(s.expired), 4, reason: 'المنتهية لا تُباع');
      expect(await qtyOf(s.near), 0, reason: 'الأقرب انتهاءً أولاً');
      expect(await qtyOf(s.far), 8);
      expect(result.allocations[s.productId]!.map((a) => a.batchNumber), [
        'NEAR-1',
        'FAR-1',
      ]);

      final d = await db.database;
      final costs = await d.query(
        'sale_items',
        columns: ['cost_piasters'],
        where: 'sale_id = ?',
        whereArgs: [result.saleId],
      );
      expect(
        costs.fold<int>(0, (s, r) => s + (r['cost_piasters']! as int)),
        6 * 5000 ~/ 2,
      );
    });

    test('نقص الرصيد يلغي الفاتورة بالكامل (Rollback)', () async {
      final s = await seedProduct();
      await expectLater(
        db.checkout(lines: [strips(s.productId, 15)], paidPiasters: 49500),
        throwsA(isA<InsufficientStockException>()),
      );
      expect(await count('sales'), 0);
      expect(await count('sale_items'), 0);
      expect([await qtyOf(s.near), await qtyOf(s.far)], [4, 10]);
    });

    test('صنف موقوف أثناء وجوده في السلة يُرفض داخل الـ Transaction', () async {
      final s = await seedProduct();
      await db.setProductActive(s.productId, active: false);
      await expectLater(
        db.checkout(lines: [strips(s.productId, 1)], paidPiasters: 3300),
        throwsA(isA<CheckoutException>()),
      );
    });

    test('ترقيم الفواتير بـ MAX لا يتكرر حتى مع وجود فجوات', () async {
      final s = await seedProduct();
      final d = await db.database;
      final prefix = 'INV-${DatabaseHelper.today.replaceAll('-', '')}-';
      await d.insert('sales', {
        'invoice_number': '${prefix}0007',
        'subtotal_piasters': 0,
        'total_piasters': 0,
        'paid_piasters': 0,
      });
      final r = await db.checkout(
        lines: [strips(s.productId, 1)],
        paidPiasters: 3300,
      );
      expect(r.invoiceNumber, '${prefix}0008');
    });
  });

  // ===========================================================================
  group('الورديات', () {
    test(
      'شرط الوردية يُفرض داخل الـ Transaction والفاتورة تُربط بها',
      () async {
        final s = await seedProduct();
        await expectLater(
          db.checkout(
            lines: [strips(s.productId, 1)],
            paidPiasters: 3300,
            requireOpenShift: true,
          ),
          throwsA(isA<CheckoutException>()),
        );
        final shiftId = await db.openShift(
          cashierName: 'د. أحمد',
          openingCashPiasters: 50000,
        );
        final r = await db.checkout(
          lines: [strips(s.productId, 1)],
          paidPiasters: 3300,
          requireOpenShift: true,
        );
        final d = await db.database;
        expect(
          (await d.query(
            'sales',
            where: 'id = ?',
            whereArgs: [r.saleId],
          )).first['shift_id'],
          shiftId,
        );
      },
    );

    test('وردية واحدة مفتوحة فقط', () async {
      await db.openShift(cashierName: 'أ', openingCashPiasters: 0);
      await expectLater(
        db.openShift(cashierName: 'ب', openingCashPiasters: 0),
        throwsA(isA<ShiftException>()),
      );
    });

    test(
      'الإجماليات بالـ shift_id: فاتورة قبل الفتح لا تُحسب + حساب الدرج والفرق',
      () async {
        final s = await seedProduct();
        await db.checkout(
          lines: [strips(s.productId, 1)],
          paidPiasters: 3300,
        ); // قبل الوردية

        final shiftId = await db.openShift(
          cashierName: 'د. منى',
          openingCashPiasters: 50000,
        );
        final sale = await db.checkout(
          lines: [strips(s.productId, 2)],
          paidPiasters: 10000,
        );
        await db.checkout(
          lines: [strips(s.productId, 1)],
          paidPiasters: 0,
          paymentMethod: PaymentMethod.card,
        );
        await db.addCashMovement(
          shiftId: shiftId,
          isIn: false,
          amountPiasters: 1000,
          reason: 'مصروفات',
        );
        final raw = await db.getSaleDetailsRaw(sale.saleId);
        await db.processReturn(
          saleId: sale.saleId,
          lines: [
            ReturnLineInput(
              saleItemId: raw!.lines.first['id']! as int,
              quantity: 1,
            ),
          ],
        );

        final t = await db.shiftTotals(shiftId);
        expect(t.invoices, 2);
        expect(t.cashSalesPiasters, 6600);
        expect(t.cardSalesPiasters, 3300);
        expect(t.cashRefundPiasters, 3300);
        expect(t.expectedCashPiasters, 50000 + 6600 - 3300 - 1000);

        final closed = await db.closeShift(
          shiftId: shiftId,
          countedCashPiasters: 52000,
        );
        final row = await db.getShiftRow(shiftId);
        expect(
          row!['difference_piasters'],
          52000 - closed.expectedCashPiasters,
        );
        expect(row['status'], 'closed');
      },
    );
  });

  // ===========================================================================
  group('المرتجعات', () {
    test(
      'إعادة الكمية لنفس التشغيلة + مجموع المرتجعات الجزئية = المدفوع بالضبط',
      () async {
        final s = await seedProduct();
        final sale = await db.checkout(
          lines: [strips(s.productId, 3)],
          paidPiasters: 10000,
          invoiceDiscountPiasters:
              100, // 9900 − 100 = 9800 (لا تقبل القسمة على 3)
        );
        expect(await qtyOf(s.near), 1);
        final lineId =
            (await db.getSaleDetailsRaw(sale.saleId))!.lines.first['id']!
                as int;

        final r1 = await db.processReturn(
          saleId: sale.saleId,
          lines: [ReturnLineInput(saleItemId: lineId, quantity: 1)],
        );
        final r2 = await db.processReturn(
          saleId: sale.saleId,
          lines: [ReturnLineInput(saleItemId: lineId, quantity: 2)],
        );

        expect(r1.refundPiasters + r2.refundPiasters, 9800);
        expect(r2.fullyReturned, isTrue);
        expect(await qtyOf(s.near), 4, reason: 'عادت لنفس التشغيلة');
        await expectLater(
          db.processReturn(
            saleId: sale.saleId,
            lines: [ReturnLineInput(saleItemId: lineId, quantity: 1)],
          ),
          throwsA(isA<ReturnException>()),
        );
      },
    );

    test('المرتجع التالف لا يغيّر الرصيد لكنه يُسجل في الحركات', () async {
      final s = await seedProduct();
      final sale = await db.checkout(
        lines: [strips(s.productId, 2)],
        paidPiasters: 6600,
      );
      final lineId =
          (await db.getSaleDetailsRaw(sale.saleId))!.lines.first['id']! as int;
      final before = await qtyOf(s.near);

      await db.processReturn(
        saleId: sale.saleId,
        lines: [
          ReturnLineInput(saleItemId: lineId, quantity: 1, restock: false),
        ],
      );
      expect(await qtyOf(s.near), before);
      final moves = await db.getMovements(s.productId);
      expect(moves.where((m) => m['type'] == 'return'), hasLength(1));
      expect(
        moves.where((m) => m['type'] == 'adjustment' && m['quantity'] == -1),
        hasLength(1),
      );
    });
  });

  // ===========================================================================
  group('النسخ الاحتياطي والاستعادة', () {
    test('ترفض ملفاً غير صالح وتبقى القاعدة الحالية سليمة', () async {
      await seedProduct();
      final bogus = File(p.join(tmp.path, 'bogus.db'))
        ..writeAsStringSync('ليس قاعدة بيانات');
      await expectLater(db.restoreFrom(bogus.path), throwsA(anything));
      expect(await count('products'), 1);
    });

    test('تستعيد النسخة وتعيد الحالة السابقة بالكامل', () async {
      final s = await seedProduct();
      final backup = await db.createBackup();
      await db.checkout(lines: [strips(s.productId, 2)], paidPiasters: 6600);
      expect(await count('sales'), 1);

      await db.restoreFrom(backup);
      expect(await count('sales'), 0);
      expect(await qtyOf(s.near), 4);
      expect(
        (await db.listBackups()).any(
          (b) => p.basename(b.path).startsWith('pharmacy_before_restore_'),
        ),
        isTrue,
      );
    });
  });

  // ===========================================================================
  group('مزامنة الحالة بين الوحدات (Riverpod)', () {
    test('إيقاف صنف من المخزون يحذفه من سلة الكاشير مع رسالة', () async {
      final s = await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final cart = container.read(cartProvider.notifier);
      final product = PosProduct.fromRow(
        (await db.getProductStock(s.productId))!,
      );
      expect(cart.addProduct(product), isNull);
      expect(container.read(cartProvider).items, hasLength(1));

      await db.setProductActive(s.productId, active: false);
      container
          .read(stockRevisionProvider.notifier)
          .bump(); // ما تفعله InventoryActions

      for (
        var i = 0;
        i < 50 && container.read(cartProvider).items.isNotEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(container.read(cartProvider).isEmpty, isTrue);
      expect(container.read(cartNoticeProvider), contains('بانادول'));
    });

    test('تغيير السعر يصل للسلة تلقائياً', () async {
      final s = await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final product = PosProduct.fromRow(
        (await db.getProductStock(s.productId))!,
      );
      container.read(cartProvider.notifier).addProduct(product);
      await db.updateProduct(s.productId, {'sell_price_piasters': 7000});
      container.read(stockRevisionProvider.notifier).bump();

      for (
        var i = 0;
        i < 50 && container.read(cartProvider).totalPiasters != 7000;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(container.read(cartProvider).totalPiasters, 7000);
    });
  });

  // ===========================================================================
  group('استيراد دليل الأدوية', () {
    test('إدراج دفعة برصيد صفر — تظهر في المخزون والكاشير بكمية صفر', () async {
      final d = await db.database;
      final unitId =
          (await d.query('units', where: "name = 'علبة'")).first['id']! as int;

      final added = await db.insertProductsBulk([
        {
          'name': 'صنف مستورد أ',
          'unit_id': unitId,
          'sub_units_per_unit': 1,
          'sell_price_piasters': 0,
          'is_active': 1,
        },
        {
          'name': 'صنف مستورد ب',
          'unit_id': unitId,
          'sub_units_per_unit': 1,
          'sell_price_piasters': 0,
          'is_active': 1,
        },
      ]);
      expect(added, 2);

      final inventory = await db.getInventory(search: 'صنف مستورد');
      expect(inventory, hasLength(2));
      expect(
        inventory.every((r) => (r['sellable_quantity'] as num).toInt() == 0),
        isTrue,
      );
      expect(
        inventory.every((r) => (r['sell_price_piasters'] as num).toInt() == 0),
        isTrue,
      );

      final pos = await db.searchProducts('صنف مستورد');
      expect(pos, hasLength(2));
      expect(
        pos.every((r) => (r['sellable_quantity'] as num).toInt() == 0),
        isTrue,
      );

      final names = await db.getAllProductNames();
      expect(names, containsAll(['صنف مستورد أ', 'صنف مستورد ب']));
    });

    test('صنف مستورد برصيد صفر لا يُضاف إلى سلة الكاشير', () async {
      final d = await db.database;
      final unitId =
          (await d.query('units', where: "name = 'علبة'")).first['id']! as int;
      await db.insertProductsBulk([
        {
          'name': 'صنف بلا رصيد',
          'unit_id': unitId,
          'sub_units_per_unit': 1,
          'sell_price_piasters': 0,
          'is_active': 1,
        },
      ]);
      final row = (await db.searchProducts('صنف بلا رصيد')).first;
      final product = PosProduct.fromRow(row);
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final error = container.read(cartProvider.notifier).addProduct(product);
      expect(error, isNotNull);
      expect(error, contains('غير متوفر'));
      expect(container.read(cartProvider).isEmpty, isTrue);
    });
  });

  // ===========================================================================
  group('التسعير السريع والباركود الداخلي', () {
    test('قراءة صفوف التسعير: آخر تكلفة + الرصيد + فلتر بلا سعر', () async {
      final s = await seedProduct();
      final rows = await db.getPricingRows();
      expect(rows, hasLength(1));

      final row = PricingRow.fromRow(rows.first);
      expect(row.id, s.productId);
      expect(row.costPiasters, 5000); // آخر تشغيلة مستلمة
      expect(row.stockQuantity, 14); // 4 قريبة + 10 بعيدة (المنتهية مستبعدة)
      expect(row.hasPrice, isTrue); // السعر 6600 من seedProduct

      // لا يوجد صنف بلا سعر في هذه القاعدة
      expect(await db.getPricingRows(onlyMissingPrice: true), isEmpty);
    });

    test('تحديث أسعار دفعة واحدة ينعكس على المخزون والكاشير', () async {
      final s = await seedProduct();
      await db.updateProductPricesBulk([
        (id: s.productId, sellPricePiasters: 9000, reorderLevel: 5),
      ]);
      final stock = (await db.getProductStock(s.productId))!;
      expect((stock['sell_price_piasters'] as num).toInt(), 9000);
      expect((stock['reorder_level'] as num).toInt(), 5);

      final pos = await db.searchProducts('بانادول');
      expect((pos.first['sell_price_piasters'] as num).toInt(), 9000);
    });

    test('توليد باركود داخلي للأصناف بلا باركود فقط (آمن للتكرار)', () async {
      final d = await db.database;
      final unitId =
          (await d.query('units', where: "name = 'علبة'")).first['id']! as int;
      final withBarcode = await db.createProduct({
        'name': 'صنف بباركود',
        'barcode': '6221000000099',
        'unit_id': unitId,
        'sub_units_per_unit': 1,
        'sell_price_piasters': 1000,
      });
      final without = await db.createProduct({
        'name': 'صنف بلا باركود',
        'unit_id': unitId,
        'sub_units_per_unit': 1,
        'sell_price_piasters': 0,
      });
      final other = await db.createProduct({
        'name': 'صنف آخر بلا باركود',
        'unit_id': unitId,
        'sub_units_per_unit': 1,
        'sell_price_piasters': 0,
      });

      expect(await db.assignInternalBarcodes(), 2);
      final a = (await db.getProductStock(without))!;
      final b = (await db.getProductStock(other))!;
      final c = (await db.getProductStock(withBarcode))!;
      expect(a['barcode'], '29${without.toString().padLeft(6, '0')}');
      expect(b['barcode'], '29${other.toString().padLeft(6, '0')}');
      expect(c['barcode'], '6221000000099');

      // التشغيل الثاني لا يغيّر شيئًا
      expect(await db.assignInternalBarcodes(), 0);

      // البحث بالباركود الداخلي يجد الصنف
      final found = await db.findByBarcode(a['barcode']! as String);
      expect(found, isNotNull);
      expect((found!['name'] as String), 'صنف بلا باركود');
    });

    test('توليد باركود لصنف واحد لا يمس الباقي', () async {
      final d = await db.database;
      final unitId =
          (await d.query('units', where: "name = 'علبة'")).first['id']! as int;
      final first = await db.createProduct({
        'name': 'أ',
        'unit_id': unitId,
        'sub_units_per_unit': 1,
        'sell_price_piasters': 0,
      });
      final second = await db.createProduct({
        'name': 'ب',
        'unit_id': unitId,
        'sub_units_per_unit': 1,
        'sell_price_piasters': 0,
      });
      expect(await db.assignInternalBarcodes(productId: first), 1);
      expect(((await db.getProductStock(first))!)['barcode'], isNotNull);
      expect(((await db.getProductStock(second))!)['barcode'], isNull);
    });
  });

  // ===========================================================================
  group('فواتير المشتريات وحساب الموردين', () {
    test(
      'فاتورة بعدة بنود: استلام تشغيلات + بونص + دفعة أولى + كشف الحساب',
      () async {
        final s = await seedProduct();
        final supplierId = await db.insertSupplier('شركة النيل للأدوية');
        final expiry = DateTime.now().add(const Duration(days: 500));

        final invoiceId = await db.createPurchaseInvoice(
          invoiceNumber: 'INV-9001',
          supplierId: supplierId,
          invoiceDate: DateTime.now(),
          paidPiasters: 10000,
          notes: 'توريد أسبوعي',
          lines: [
            (
              productId: s.productId,
              batchNumber: 'NEW-1',
              expiryDate: expiry,
              quantity: 10, // 5 علب × 2
              bonusQuantity: 2, // علبة بونص
              costPiasters: 5000,
              discountPercent: 0.0,
            ),
          ],
        );

        final invoice = (await db.getPurchaseInvoices()).first;
        expect((invoice['id'] as num).toInt(), invoiceId);
        expect((invoice['total_piasters'] as num).toInt(), 25000);
        expect((invoice['paid_piasters'] as num).toInt(), 10000);
        expect((invoice['items_count'] as num).toInt(), 1);
        expect(invoice['supplier_name'], 'شركة النيل للأدوية');

        final items = await db.getPurchaseInvoiceItems(invoiceId);
        expect(items, hasLength(1));
        expect((items.first['quantity'] as num).toInt(), 10);
        expect((items.first['bonus_quantity'] as num).toInt(), 2);

        // البونص يدخل المخزون بلا تكلفة
        final batchId = (items.first['batch_id'] as num).toInt();
        expect(await qtyOf(batchId), 12);
        expect(await db.lastCostForProduct(s.productId), 5000);

        // حركة استلام مسجلة
        final d = await db.database;
        final movement = await d.query(
          'stock_movements',
          where: 'batch_id = ?',
          whereArgs: [batchId],
        );
        expect(movement.single['type'], 'purchase');
        expect((movement.single['quantity'] as num).toInt(), 12);

        // دفعة تلقائية بقيمة المدفوع
        expect(await count('supplier_payments'), 1);
        final ledger = await db.getSupplierLedger(supplierId);
        expect(ledger['purchases'], 25000);
        expect(ledger['payments'], 10000);
        expect(ledger['returns'], 0);
        expect(ledger['balance'], 15000);

        final entries = await db.getSupplierLedgerEntries(supplierId);
        expect(entries, hasLength(2));
        expect(
          entries.map((e) => e['kind']),
          containsAll(['invoice', 'payment']),
        );
      },
    );

    test(
      'مرتجع للمورد: يخصم من التشغيلة ومن رصيد المورد بحركة supplier_return',
      () async {
        final s = await seedProduct();
        final supplierId = await db.insertSupplier('مورد المرتجعات');
        final invoiceId = await db.createPurchaseInvoice(
          invoiceNumber: 'INV-9002',
          supplierId: supplierId,
          invoiceDate: DateTime.now(),
          lines: [
            (
              productId: s.productId,
              batchNumber: 'RET-1',
              expiryDate: DateTime.now().add(const Duration(days: 200)),
              quantity: 20,
              bonusQuantity: 0,
              costPiasters: 5000,
              discountPercent: 0.0,
            ),
          ],
        );
        final item = (await db.getPurchaseInvoiceItems(invoiceId)).first;
        final batchId = (item['batch_id'] as num).toInt();

        await db.returnToSupplier(
          batchId: batchId,
          quantity: 6,
          amountPiasters: 15000,
          reason: 'منتهي الصلاحية',
        );

        expect(await qtyOf(batchId), 14);
        final d = await db.database;
        final movement = (await d.query(
          'stock_movements',
          where: "type = 'supplier_return'",
        )).single;
        expect((movement['quantity'] as num).toInt(), -6);
        expect(movement['batch_id'], batchId);

        final ledger = await db.getSupplierLedger(supplierId);
        expect(ledger['purchases'], 50000); // 20 × 5000 ÷ 2
        expect(ledger['returns'], 15000);
        expect(ledger['balance'], 35000);

        final entries = await db.getSupplierLedgerEntries(supplierId);
        expect(entries.map((e) => e['kind']), contains('return'));
      },
    );

    test('المرتجع لا يتجاوز المتاح في التشغيلة', () async {
      final s = await seedProduct();
      final supplierId = await db.insertSupplier('مورد حدود');
      final invoiceId = await db.createPurchaseInvoice(
        invoiceNumber: 'INV-9003',
        supplierId: supplierId,
        invoiceDate: DateTime.now(),
        lines: [
          (
            productId: s.productId,
            batchNumber: 'LIM-1',
            expiryDate: DateTime.now().add(const Duration(days: 100)),
            quantity: 4,
            bonusQuantity: 0,
            costPiasters: 5000,
            discountPercent: 0.0,
          ),
        ],
      );
      final batchId =
          ((await db.getPurchaseInvoiceItems(invoiceId)).first['batch_id']
                  as num)
              .toInt();
      await expectLater(
        db.returnToSupplier(
          batchId: batchId,
          quantity: 5,
          amountPiasters: 1000,
        ),
        throwsA(isA<StateError>()),
      );
      expect(await qtyOf(batchId), 4);
      expect(await count('supplier_returns'), 0);
    });

    test('الدفعة للمورد تُسجَّل بحركتها وتُنقص المستحق', () async {
      final supplierId = await db.insertSupplier('مورد الدفعات');
      final s = await seedProduct();
      await db.createPurchaseInvoice(
        invoiceNumber: 'INV-9004',
        supplierId: supplierId,
        invoiceDate: DateTime.now(),
        lines: [
          (
            productId: s.productId,
            batchNumber: 'PAY-1',
            expiryDate: DateTime.now().add(const Duration(days: 300)),
            quantity: 10,
            bonusQuantity: 0,
            costPiasters: 5000,
            discountPercent: 0.0,
          ),
        ],
      );
      await db.addSupplierPayment(
        supplierId: supplierId,
        amountPiasters: 12000,
        method: 'transfer',
        note: 'تحويل بنكي',
      );
      final ledger = await db.getSupplierLedger(supplierId);
      expect(ledger['balance'], 25000 - 12000);
      final d = await db.database;
      final payment = await d.query('supplier_payments');
      expect(payment.single['method'], 'transfer');
      expect((payment.single['amount_piasters'] as num).toInt(), 12000);
    });

    test('مورد له مشتريات لا يُحذف', () async {
      final supplierId = await db.insertSupplier('مورد محفوظ');
      final s = await seedProduct();
      expect(await db.deleteSupplier(supplierId), isTrue);
      final kept = await db.insertSupplier('مورد محفوظ');
      await db.createPurchaseInvoice(
        invoiceNumber: 'INV-9005',
        supplierId: kept,
        invoiceDate: DateTime.now(),
        lines: [
          (
            productId: s.productId,
            batchNumber: 'KEEP-1',
            expiryDate: DateTime.now().add(const Duration(days: 90)),
            quantity: 2,
            bonusQuantity: 0,
            costPiasters: 5000,
            discountPercent: 0.0,
          ),
        ],
      );
      expect(await db.deleteSupplier(kept), isFalse);
    });

    test('مخطط v7: الجداول موجودة وحركة supplier_return مسموحة', () async {
      final d = await db.database;
      expect(await d.getVersion(), DbSchema.version);
      expect(
        await columnsOf(d, 'purchase_invoices'),
        containsAll(['invoice_number', 'supplier_id', 'total_piasters']),
      );
      expect(
        await columnsOf(d, 'purchase_items'),
        containsAll(['batch_number', 'expiry_date', 'cost_piasters']),
      );
      expect(await columnsOf(d, 'supplier_payments'), contains('method'));
      expect(await columnsOf(d, 'supplier_returns'), contains('reason'));

      // قيد CHECK في stock_movements أُعيد بناؤه ليقبل «مرتجع مورد»
      final s = await seedProduct();
      await d.insert('stock_movements', {
        'product_id': s.productId,
        'batch_id': s.far,
        'type': 'supplier_return',
        'quantity': -1,
      });
      expect(
        (await d.query(
          'stock_movements',
          where: "type = 'supplier_return'",
        )).length,
        1,
      );
    });
  });

  // ===========================================================================
  group('العملاء والبيع الآجل', () {
    test('بيع آجل: الفاتورة على حساب العميل والرصيد يزيد', () async {
      final s = await seedProduct();
      final customerId = await db.insertCustomer(
        name: 'أحمد محمد',
        phone: '01000000000',
        creditLimitPiasters: 10000,
      );

      final sale = await db.checkout(
        lines: [strips(s.productId, 2)],
        paidPiasters: 0,
        customerId: customerId,
        onCredit: true,
        customerName: '',
      );

      expect(sale.creditPiasters, 6600);
      expect(sale.paidPiasters, 0);
      expect(sale.isCredit, isTrue);
      expect(sale.customerName, 'أحمد محمد');

      final d = await db.database;
      final row = (await d.query(
        'sales',
        where: 'id = ?',
        whereArgs: [sale.saleId],
      )).single;
      expect((row['credit_piasters'] as num).toInt(), 6600);
      expect((row['paid_piasters'] as num).toInt(), 0);
      expect((row['customer_id'] as num).toInt(), customerId);

      final ledger = await db.getCustomerLedger(customerId);
      expect(ledger['sales'], 6600);
      expect(ledger['balance'], 6600);

      final customer = (await db.getCustomers()).single;
      expect((customer['balance_piasters'] as num).toInt(), 6600);
    });

    test('حد الائتمان يمنع تجاوز المديونية', () async {
      final s = await seedProduct();
      final customerId = await db.insertCustomer(
        name: 'عميل محدود',
        creditLimitPiasters: 5000,
      );
      await expectLater(
        db.checkout(
          lines: [strips(s.productId, 2)], // 6600 > 5000
          paidPiasters: 0,
          customerId: customerId,
          onCredit: true,
        ),
        throwsA(isA<CheckoutException>()),
      );
      expect(await count('sales'), 0);
      expect(await count('customer_ledger'), 0);

      // بلا فحص الحد (إعداد متوقف) تُقبل الفاتورة
      await db.checkout(
        lines: [strips(s.productId, 2)],
        paidPiasters: 0,
        customerId: customerId,
        onCredit: true,
        enforceCreditLimit: false,
      );
      expect(await count('sales'), 1);
    });

    test('البيع الآجل بلا عميل مرفوض', () async {
      final s = await seedProduct();
      await expectLater(
        db.checkout(
          lines: [strips(s.productId, 2)],
          paidPiasters: 0,
          onCredit: true,
        ),
        throwsA(
          isA<CheckoutException>().having(
            (e) => e.message,
            'message',
            contains('عميل'),
          ),
        ),
      );
    });

    test('السداد يخفض المديونية ولا يحذف عميلًا له حركات', () async {
      final s = await seedProduct();
      final customerId = await db.insertCustomer(name: 'عميل السداد');
      await db.checkout(
        lines: [strips(s.productId, 2)],
        paidPiasters: 0,
        customerId: customerId,
        onCredit: true,
      );
      await db.addCustomerPayment(
        customerId: customerId,
        amountPiasters: 2000,
        note: 'دفعة أولى',
      );
      var ledger = await db.getCustomerLedger(customerId);
      expect(ledger['payments'], 2000);
      expect(ledger['balance'], 4600);

      await db.adjustCustomerBalance(
        customerId: customerId,
        amountPiasters: -600,
        reason: 'خصم اتفاق',
      );
      ledger = await db.getCustomerLedger(customerId);
      expect(ledger['balance'], 4000);

      expect(await db.deleteCustomer(customerId), isFalse);
      final entries = await db.getCustomerLedgerEntries(customerId);
      expect(
        entries.map((e) => e['kind']),
        containsAll(['sale', 'payment', 'adjustment']),
      );
    });

    test('مرتجع فاتورة آجلة يخصم من المديونية لا من درج النقدية', () async {
      final s = await seedProduct();
      final customerId = await db.insertCustomer(name: 'عميل المرتجع');
      final sale = await db.checkout(
        lines: [strips(s.productId, 2)],
        paidPiasters: 0,
        customerId: customerId,
        onCredit: true,
      );
      final d = await db.database;
      final item = (await d.query(
        'sale_items',
        where: 'sale_id = ?',
        whereArgs: [sale.saleId],
      )).first;
      final itemId = (item['id'] as num).toInt();

      await db.processReturn(
        saleId: sale.saleId,
        lines: [ReturnLineInput(saleItemId: itemId, quantity: 1)],
      );

      final ret = (await d.query('returns')).single;
      expect((ret['credit_refund_piasters'] as num).toInt(), 3300);
      final ledger = await db.getCustomerLedger(customerId);
      expect(ledger['returns'], 3300);
      expect(ledger['balance'], 3300);

      final totals = await db.salesPeriodTotals(
        from: DateTime.now().subtract(const Duration(days: 1)),
        to: DateTime.now().add(const Duration(days: 1)),
      );
      expect(totals.cashSalesPiasters, 0);
      expect(totals.cashRefundPiasters, 0);
      expect(totals.salesPiasters, 6600);
      expect(totals.refundPiasters, 3300);
    });

    test('مخطط v8: أعمدة الآجل موجودة والترقية لا تُفقد البيانات', () async {
      final d = await db.database;
      expect(await d.getVersion(), DbSchema.version);
      expect(
        await columnsOf(d, 'sales'),
        containsAll(['customer_id', 'credit_piasters']),
      );
      expect(await columnsOf(d, 'returns'), contains('credit_refund_piasters'));
      expect(
        await columnsOf(d, 'customer_ledger'),
        containsAll(['kind', 'amount_piasters', 'reference']),
      );
      expect((await db.getSettings())['enforce_credit_limit'], '1');
    });
  });

  // ===========================================================================
  group('الفواتير المعلّقة (تعليق السلة واستكمالها)', () {
    test('تعليق السلة ثم استكمالها يعيد البنود والأسعار الحالية', () async {
      final s = await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final product = PosProduct.fromRow(
        (await db.getProductStock(s.productId))!,
      );
      final cart = container.read(cartProvider.notifier);
      expect(cart.addProduct(product, bySubUnit: true, quantity: 3), isNull);
      final total = container.read(cartProvider).totalPiasters;
      expect(total, 9900); // 3 شرائط × 3300

      await cart.holdCart(label: 'فاتورة أحمد', customerName: 'أحمد');
      expect(container.read(cartProvider).isEmpty, isTrue);
      final rows = await db.getHeldCarts();
      expect(rows, hasLength(1));
      expect(rows.single['label'], 'فاتورة أحمد');
      expect((rows.single['item_count'] as num).toInt(), 1);
      expect((rows.single['total_piasters'] as num).toInt(), total);

      // تغيّر السعر قبل الاستكمال ← يُقرأ السعر الجديد من القاعدة
      await db.updateProduct(s.productId, {'sell_price_piasters': 7000});
      final held = HeldCart.fromRow(rows.single);
      final notices = await cart.resumeHeldCart(held);
      expect(notices, isEmpty);
      expect(container.read(cartProvider).items, hasLength(1));
      expect(container.read(cartProvider).items.single.quantity, 3);
      expect(container.read(cartProvider).items.single.bySubUnit, isTrue);
      expect(container.read(cartProvider).totalPiasters, 10500);
      expect(await db.getHeldCarts(), isEmpty); // حُذف بعد الاستكمال
    });

    test('الاستكمال يقلّص الكمية للرصيد المتاح ويُنبّه', () async {
      final s = await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final product = PosProduct.fromRow(
        (await db.getProductStock(s.productId))!,
      );
      final cart = container.read(cartProvider.notifier);
      expect(cart.addProduct(product, bySubUnit: true, quantity: 10), isNull);
      await cart.holdCart(label: 'كمية كبيرة');

      // الرصيد الصالح صار 3 شرائط فقط
      await db.adjustBatchQuantity(s.near, newQuantity: 1, reason: 'اختبار');
      await db.adjustBatchQuantity(s.far, newQuantity: 2, reason: 'اختبار');

      final held = HeldCart.fromRow((await db.getHeldCarts()).single);
      final notices = await cart.resumeHeldCart(held);
      expect(notices, hasLength(1));
      expect(notices.single, contains('الكمية'));
      expect(container.read(cartProvider).items.single.quantity, 3);
    });

    test('الأصناف الموقوفة أو المحذوفة تُسقط من السلة المعلّقة', () async {
      final s = await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final product = PosProduct.fromRow(
        (await db.getProductStock(s.productId))!,
      );
      final cart = container.read(cartProvider.notifier);
      expect(cart.addProduct(product, bySubUnit: true, quantity: 2), isNull);
      await cart.holdCart(label: 'موقوف');
      await db.setProductActive(s.productId, active: false);

      final held = HeldCart.fromRow((await db.getHeldCarts()).single);
      final notices = await cart.resumeHeldCart(held);
      expect(notices, isNotEmpty);
      expect(container.read(cartProvider).isEmpty, isTrue);
      expect(await db.getHeldCarts(), isEmpty);
    });

    test('تعليق سلة فارغة مرفوض ولا يُخزَّن شيء', () async {
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(cartProvider.notifier).holdCart(label: 'فارغة'),
        throwsA(isA<StateError>()),
      );
      expect(await db.getHeldCarts(), isEmpty);
    });

    test('مخطط v9: جدول held_carts موجود بأعمدته', () async {
      final d = await db.database;
      expect(await d.getVersion(), DbSchema.version);
      expect(
        await columnsOf(d, 'held_carts'),
        containsAll([
          'label',
          'customer_name',
          'items_json',
          'total_piasters',
          'item_count',
        ]),
      );
    });
  });

  // ===========================================================================
  group('الجرد الشامل', () {
    test(
      'الورقة تعرض التشغيلات برصيد مع البحث بالاسم والباركود والتشغيلة',
      () async {
        final s = await seedProduct();
        // الثلاث تشغيلات (منتهية/قريبة/بعيدة) كلها برصيد > 0
        expect(await db.getStocktakeSheet(), hasLength(3));
        expect(await db.getStocktakeSheet(search: 'بانادول'), hasLength(3));
        expect(
          await db.getStocktakeSheet(search: '6221000000010'),
          hasLength(3),
        );
        expect(await db.getStocktakeSheet(search: 'EXP-1'), hasLength(1));
        expect(await db.getStocktakeSheet(search: 'غير موجود'), isEmpty);

        // الموقوف لا يظهر في الجرد
        await db.setProductActive(s.productId, active: false);
        expect(await db.getStocktakeSheet(), isEmpty);
      },
    );

    test('حفظ الجرد يعدل الأرصدة ويكتب حركة adjustment لكل فرق', () async {
      final s = await seedProduct();
      final result = await db.applyStocktake(
        counts: {s.near: 10, s.far: 5, s.expired: 4},
        reason: 'جرد نهاية الشهر',
      );
      expect(result.changed, 2);
      expect(result.increases, 1);
      expect(result.decreases, 1);
      expect(result.netUnits, 1);

      expect(await qtyOf(s.near), 10);
      expect(await qtyOf(s.far), 5);
      expect(await qtyOf(s.expired), 4); // بلا تغيير

      final d = await db.database;
      final moves = await d.query(
        'stock_movements',
        where: "type = 'adjustment'",
      );
      expect(moves, hasLength(2));
      expect(moves.map((m) => (m['quantity'] as num).toInt()).toSet(), {6, -5});
      expect(
        moves.every((m) => '${m['reference']}'.contains('جرد نهاية الشهر')),
        isTrue,
      );
    });

    test('الجرد يرفض الكمية السالبة والتشغيلة المجهولة بلا أي تعديل', () async {
      final s = await seedProduct();
      await expectLater(
        db.applyStocktake(counts: {s.near: -1}),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        db.applyStocktake(counts: {999999: 5}),
        throwsA(isA<StateError>()),
      );
      expect(await qtyOf(s.near), 4);
      final d = await db.database;
      expect(
        await d.query('stock_movements', where: "type = 'adjustment'"),
        isEmpty,
      );
    });

    test('لا فروق ← لا حركات ولا تغييرات', () async {
      final s = await seedProduct();
      final result = await db.applyStocktake(counts: {s.near: 4, s.far: 10});
      expect(result.changed, 0);
      expect(result.increases, 0);
      expect(result.decreases, 0);
      expect((await db.applyStocktake(counts: const {})).changed, 0);
      final d = await db.database;
      expect(
        await d.query('stock_movements', where: "type = 'adjustment'"),
        isEmpty,
      );
    });
  });

  // ===========================================================================
  group('المستخدمون والصلاحيات وسجل التدقيق', () {
    test('مخطط v10: جداول المستخدمين والسجل وإعداد إلزام الدخول', () async {
      final d = await db.database;
      expect(await d.getVersion(), DbSchema.version);
      expect(
        await columnsOf(d, 'users'),
        containsAll([
          'name',
          'pin_hash',
          'pin_salt',
          'role',
          'is_active',
          'last_login_at',
        ]),
      );
      expect(
        await columnsOf(d, 'audit_log'),
        containsAll([
          'user_id',
          'user_name',
          'action',
          'entity',
          'entity_id',
          'details',
        ]),
      );
      expect((await db.getSettings())['require_login'], '0');
      expect(await db.countUsers(), 0);
    });

    test(
      'إنشاء مستخدم: بصمة بملح، التحقق، ورفض المكرر والرقم غير الصالح',
      () async {
        final id = await db.createUser(
          name: 'أحمد',
          pin: '1234',
          role: 'admin',
        );
        expect(id, greaterThan(0));
        final row = (await db.getUsers()).single;
        expect(row['pin_hash'], isNot(contains('1234')));
        expect(row['pin_salt'], hasLength(32));
        expect(await db.verifyUserPin(userId: id, pin: '1234'), isNotNull);
        expect(await db.verifyUserPin(userId: id, pin: '9999'), isNull);

        // نفس الرقم لمستخدم آخر ← ملح مختلف وبصمة مختلفة
        final other = await db.createUser(
          name: 'سارة',
          pin: '1234',
          role: 'cashier',
        );
        final rows = await db.getUsers();
        final h1 = rows.firstWhere((r) => r['id'] == id)['pin_hash'];
        final h2 = rows.firstWhere((r) => r['id'] == other)['pin_hash'];
        expect(h1, isNot(h2));

        await expectLater(
          db.createUser(name: 'أحمد', pin: '5678', role: 'cashier'),
          throwsA(isA<StateError>()),
        );
        await expectLater(
          db.createUser(name: 'قصير', pin: '12', role: 'cashier'),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          db.createUser(name: 'طويل', pin: '123456789', role: 'cashier'),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          db.createUser(name: 'دور', pin: '1234', role: 'owner'),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          db.createUser(name: '  ', pin: '1234', role: 'cashier'),
          throwsA(isA<ArgumentError>()),
        );
      },
    );

    test('حماية آخر مدير نظام نشط من الإيقاف وتغيير الدور والحذف', () async {
      final admin = await db.createUser(
        name: 'المدير',
        pin: '1234',
        role: 'admin',
      );
      await expectLater(
        db.updateUser(admin, name: 'المدير', role: 'cashier', isActive: true),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        db.updateUser(admin, name: 'المدير', role: 'admin', isActive: false),
        throwsA(isA<StateError>()),
      );
      await expectLater(db.deleteUser(admin), throwsA(isA<StateError>()));

      // وجود مدير ثانٍ يسمح بتعديل الأول
      final second = await db.createUser(
        name: 'مدير ثانٍ',
        pin: '5678',
        role: 'admin',
      );
      await db.updateUser(
        admin,
        name: 'المدير',
        role: 'manager',
        isActive: true,
      );
      expect(await db.deleteUser(admin), isTrue);
      // الثاني صار الأخير ← لا يُحذف
      await expectLater(db.deleteUser(second), throwsA(isA<StateError>()));
    });

    test('verifyUserPin يحدّث آخر دخول ويرفض المستخدم الموقوف', () async {
      final id = await db.createUser(name: 'منى', pin: '4321', role: 'cashier');
      expect((await db.getUsers()).single['last_login_at'], isNull);
      await db.verifyUserPin(userId: id, pin: '4321');
      expect((await db.getUsers()).single['last_login_at'], isNotNull);

      await db.updateUser(id, name: 'منى', role: 'cashier', isActive: false);
      expect(await db.verifyUserPin(userId: id, pin: '4321'), isNull);
    });

    test(
      'AuthNotifier: أول تشغيل مفتوح ثم تسجيل دخول إلزامي بعد إنشاء مستخدم',
      () async {
        final container = ProviderContainer(
          overrides: [databaseHelperProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        final auth = container.read(authProvider.notifier);

        // بلا مستخدمين: وضع مفتوح (شاشة إنشاء حساب المدير)
        await auth.load();
        expect(container.read(authProvider).loginRequired, isFalse);
        expect(container.read(authProvider).openMode, isTrue);
        expect(container.read(authProvider).needsSetup, isTrue);

        final id = await db.createUser(
          name: 'كاشير',
          pin: '1234',
          role: 'cashier',
        );
        // بمجرد وجود مستخدم نشط يصبح الدخول إلزاميًا — بلا أي إعداد إضافي
        await auth.load();
        expect(container.read(authProvider).loginRequired, isTrue);
        expect(container.read(authProvider).openMode, isFalse);
        expect(container.read(authProvider).needsSetup, isFalse);
        expect(container.read(authProvider).user, isNull);

        expect(await auth.signIn(userId: id, pin: '0000'), isA<String>());
        expect(await auth.signIn(userId: id, pin: '1234'), isNull);
        expect(container.read(authProvider).user?.id, id);
        expect(AuditSession.userId, id);
        expect(
          container.read(authProvider).can(AppPermission.reports),
          isFalse,
        );
        expect(container.read(authProvider).can(AppPermission.pos), isTrue);
        expect(
          container.read(authProvider).can(AppPermission.inventory),
          isTrue,
        );

        await auth.signOut();
        expect(container.read(authProvider).user, isNull);
        expect(AuditSession.userId, isNull);

        final log = await db.getAuditLog();
        expect(log.any((r) => r['action'] == 'login'), isTrue);
        expect(log.any((r) => r['action'] == 'logout'), isTrue);
      },
    );

    test('الموظف لا يغيّر الأسعار ولا يعمل جردًا — المدير يفعل', () async {
      final s = await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final auth = container.read(authProvider.notifier);
      final employeeId = await db.createUser(
        name: 'موظف',
        pin: '1234',
        role: 'cashier',
      );
      final managerId = await db.createUser(
        name: 'مدير',
        pin: '5678',
        role: 'manager',
      );
      await auth.load();
      expect(await auth.signIn(userId: employeeId, pin: '1234'), isNull);
      final actions = container.read(inventoryActionsProvider);

      final before = (await db.getProductStock(s.productId))!;
      await actions.saveProduct(
        ProductDraft(
          id: s.productId,
          name: before['name'] as String,
          barcode: (before['barcode'] as String?) ?? '',
          genericName: (before['generic_name'] as String?) ?? '',
          manufacturer: (before['manufacturer'] as String?) ?? '',
          categoryId: (before['category_id'] as num?)?.toInt(),
          unitId: before['unit_id'] as int,
          subUnitId: (before['sub_unit_id'] as num?)?.toInt(),
          perUnit: (before['sub_units_per_unit'] as num?)?.toInt() ?? 1,
          sellPricePiasters: 99999,
          allowSubUnitSale: true,
          isActive: true,
        ),
      );
      final afterEmployee = (await db.getProductStock(s.productId))!;
      expect(
        afterEmployee['sell_price_piasters'],
        before['sell_price_piasters'],
      );

      await expectLater(
        actions.savePrices([
          (id: s.productId, sellPricePiasters: 7000, reorderLevel: 0),
        ]),
        throwsA(isA<InventoryValidationException>()),
      );
      await expectLater(
        actions.applyStocktake(counts: {s.far: 1}),
        throwsA(isA<InventoryValidationException>()),
      );

      await auth.signOut();
      expect(await auth.signIn(userId: managerId, pin: '5678'), isNull);
      await actions.savePrices([
        (id: s.productId, sellPricePiasters: 7000, reorderLevel: 0),
      ]);
      expect(
        (await db.getProductStock(s.productId))!['sell_price_piasters'],
        7000,
      );
      final stocktake = await actions.applyStocktake(counts: {s.far: 1});
      expect(stocktake.changed, 1);
      AuditSession.signOut();
    });

    test('العمليات الحساسة تُسجَّل باسم المستخدم الحالي', () async {
      AuditSession.signIn(id: 77, name: 'كاشير تجريبي');
      final s = await seedProduct();

      final sale = await db.checkout(
        lines: [strips(s.productId, 1)],
        paidPiasters: 3300,
      );
      final item = (await db.getSaleItems(sale.saleId)).single;
      await db.processReturn(
        saleId: sale.saleId,
        lines: [
          ReturnLineInput(
            saleItemId: (item['id'] as num).toInt(),
            quantity: 1,
            restock: true,
          ),
        ],
      );
      await db.receiveBatch(
        productId: s.productId,
        batchNumber: 'AUD-1',
        expiryDate: DateTime.now().add(const Duration(days: 400)),
        quantity: 2,
        costPiasters: 2000,
      );
      await db.adjustBatchQuantity(s.near, newQuantity: 5, reason: 'اختبار');
      await db.applyStocktake(counts: {s.far: 8}, reason: 'جرد اختباري');

      final log = await db.getAuditLog();
      final actions = log.map((r) => r['action']).toSet();
      expect(
        actions,
        containsAll([
          'sale',
          'return',
          'batch_receive',
          'batch_adjust',
          'stocktake',
        ]),
      );
      expect(
        log.every((r) => r['user_name'] == 'كاشير تجريبي'),
        isTrue,
        reason: 'كل الحركات يجب أن تُنسب للمستخدم الحالي',
      );
    });

    test('سجل التدقيق: بحث نصي وحد أقصى', () async {
      await db.recordAudit(action: 'custom_action', details: 'تفاصيل خاصة');
      await db.recordAudit(action: 'other', details: 'شيء آخر');
      final found = await db.getAuditLog(search: 'خاصة');
      expect(found, hasLength(1));
      expect(found.single['action'], 'custom_action');
      expect(await db.getAuditLog(search: 'غير موجود'), isEmpty);
      expect(await db.getAuditLog(limit: 1), hasLength(1));
    });

    test('UsersActions يضيف ويعدّل ويحذف مع تسجيل كل عملية', () async {
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final actions = container.read(usersActionsProvider);
      AuditSession.signIn(id: 1, name: 'مدير تجريبي');

      final id = await actions.create(
        name: 'موظف',
        pin: '1234',
        role: 'cashier',
      );
      await actions.update(
        id,
        name: 'موظف محدث',
        role: 'manager',
        isActive: true,
        pin: '5678',
      );
      await actions.delete(id, name: 'موظف محدث');

      final log = await db.getAuditLog();
      final actionsFound = log.map((r) => r['action']).toSet();
      expect(
        actionsFound,
        containsAll(['user_create', 'user_update', 'user_delete']),
      );
      expect(await db.getUsers(), isEmpty);
    });
  });

  // ===========================================================================
  group('البحث الكامل FTS5', () {
    Future<int> unitId() async => (await db.getUnits()).first['id']! as int;

    test('يجد بالهمزات والبادئة وترتيب الكلمات والبريد والباركود', () async {
      final s = await seedProduct();
      await db.updateProduct(s.productId, {
        'generic_name': 'Paracetamol',
        'manufacturer': 'GlaxoSmithKline',
      });
      final unit = await unitId();
      final aspirin = await db.createProduct({
        'name': 'أسبرين ٨١ مجم',
        'barcode': '6221000001234',
        'unit_id': unit,
        'sell_price_piasters': 1500,
      });

      // الاسم التجاري: أشكال الألف والبادئة وترتيب مختلف للكلمات
      expect((await db.searchProducts('بانادول')).single['id'], s.productId);
      expect(
        (await db.searchProducts('بانادول اكسترا')).single['id'],
        s.productId,
      );
      expect(
        (await db.searchProducts('اكسترا بانادول')).single['id'],
        s.productId,
      );
      expect((await db.searchProducts('باناد')).single['id'], s.productId);

      // المواد الفعالة والشركات اللاتينية
      expect(
        (await db.searchProducts('paracetamol')).single['id'],
        s.productId,
      );
      expect((await db.searchProducts('glaxo')).single['id'], s.productId);

      // همزة مكتوبة أو غير مكتوبة + أرقام هندية
      expect((await db.searchProducts('اسبرين')).single['id'], aspirin);
      expect((await db.searchProducts('أسبرين')).single['id'], aspirin);
      expect((await db.searchProducts('٨١')).single['id'], aspirin);
      expect((await db.searchProducts('81')).single['id'], aspirin);

      // باركود كامل أو جزء من منتصفه (احتياطي LIKE)
      expect((await db.searchProducts('6221000001234')).single['id'], aspirin);
      expect((await db.searchProducts('0001234')).single['id'], aspirin);
    });

    test('يعمل في شاشة المخزون وشاشة التسعير', () async {
      final unit = await unitId();
      final id = await db.createProduct({
        'name': 'ديكلوفيناك بوتاسيوم',
        'barcode': '6221000007777',
        'unit_id': unit,
        'sell_price_piasters': 0,
      });

      expect((await db.getInventory(search: 'ديكلو')).single['id'], id);
      expect((await db.getInventory(search: 'أسبرين')), isEmpty);
      expect((await db.getPricingRows(search: 'ديكلو')).single['id'], id);
      expect(
        (await db.getPricingRows(
          search: 'بوتاسيوم',
          onlyMissingPrice: true,
        )).single['id'],
        id,
      );
    });

    test('تعديل الاسم يعيد فهرسة الصنف فورًا', () async {
      final s = await seedProduct();
      expect((await db.searchProducts('بانادول')), hasLength(1));

      await db.updateProduct(s.productId, {'name': 'باراسيتامول ٥٠٠'});
      expect(await db.searchProducts('بانادول'), isEmpty);
      expect(
        (await db.searchProducts('باراسيتامول')).single['id'],
        s.productId,
      );

      // تعديل حقل آخر لا يفقد الفهرسة
      await db.updateProduct(s.productId, {'reorder_level': 9});
      expect(
        (await db.searchProducts('باراسيتامول')).single['id'],
        s.productId,
      );
    });

    test('الأصناف المضافة دفعة واحدة تُفهرس فورًا', () async {
      final unit = await unitId();
      await db.insertProductsBulk([
        {
          'name': 'ميتفورمين ٥٠٠',
          'barcode': '6221000008888',
          'unit_id': unit,
          'sell_price_piasters': 900,
        },
        {'name': 'أملوديبين', 'unit_id': unit, 'sell_price_piasters': 700},
      ]);

      expect(
        (await db.searchProducts('ميتفورمين')).single['name'],
        'ميتفورمين ٥٠٠',
      );
      expect(
        (await db.searchProducts('املوديبين')).single['name'],
        'أملوديبين',
      );
      expect(
        (await db.getInventory(search: 'املو')).single['name'],
        'أملوديبين',
      );
    });

    test('فهرس FTS متزامن مع عدد الأصناف بعد الإضافة والتعديل', () async {
      final s = await seedProduct();
      final unit = await unitId();
      await db.createProduct({
        'name': 'صنف إضافي',
        'unit_id': unit,
        'sell_price_piasters': 500,
      });
      await db.updateProduct(s.productId, {'name': 'اسم جديد'});

      final d = await db.database;
      final indexed =
          (await d.rawQuery(
                'SELECT COUNT(*) AS c FROM products_fts',
              )).first['c']!
              as int;
      final products =
          (await d.rawQuery('SELECT COUNT(*) AS c FROM products')).first['c']!
              as int;
      expect(indexed, products);
      expect(products, 2);
    });

    test('استعلام بلا حروف أو أرقام لا يكسر البحث', () async {
      await seedProduct();
      expect(await db.searchProducts('!!!'), isEmpty);
      expect(await db.getInventory(search: '---'), isEmpty);
    });
  });

  // ===========================================================================
  group('استيراد Excel', () {
    test('معاينة ثم إضافة برصيد صفر مع تخطي الموجود', () async {
      await seedProduct();
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final actions = container.read(inventoryActionsProvider);

      final plan = await actions.previewExcelImport([
        const [
          'الاسم',
          'الباركود',
          'الوحدات الصغرى',
          'سعر البيع',
          'حد التنبيه',
        ],
        const ['دواء مستورد أ', '6299999999911', '3', '15.75', '8'],
        const ['دواء مستورد ب', '', '', '', ''],
        const ['بانادول اكسترا', '', '', '', ''],
      ]);
      expect(plan.fileError, isNull);
      expect(plan.validCount, 2);
      expect(plan.skippedExisting, 1);
      expect(plan.errorCount, 0);

      final result = await actions.importExcelRows(plan);
      expect(result.added, 2);
      expect(result.skipped, 1);

      final a = (await db.findByBarcode('6299999999911'))!;
      expect(a['name'], 'دواء مستورد أ');
      expect(a['sell_price_piasters'], 1575);
      expect(a['sub_units_per_unit'], 3);
      expect(a['reorder_level'], 8);
      expect(a['sellable_quantity'], 0);
      expect(a['barcode'], '6299999999911');

      final b = (await db.getInventory(search: 'دواء مستورد ب')).single;
      expect(b['barcode'], isNull);
      expect(b['sell_price_piasters'], 0);
      expect(b['sellable_quantity'], 0);

      // الأصناف المضافة صالحة للاستلام لاحقًا
      expect(await db.getAllBarcodes(), contains('6299999999911'));
      final log = await db.getAuditLog(search: 'products_bulk_import');
      expect(log, hasLength(1));
    });

    test('إعادة استيراد نفس الملف لا تضيف شيئًا', () async {
      final container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final actions = container.read(inventoryActionsProvider);
      final rows = [
        const ['الاسم', 'سعر البيع'],
        const ['صنف متكرر', '9'],
      ];

      final first = await actions.previewExcelImport(rows);
      expect((await actions.importExcelRows(first)).added, 1);

      final second = await actions.previewExcelImport(rows);
      expect(second.validCount, 0);
      expect(second.skippedExisting, 1);
      expect((await actions.importExcelRows(second)).added, 0);
    });
  });

  // ===========================================================================
  group('تنبيهات بدء التشغيل', () {
    test('يجمع المنتهي والقريب على الانتهاء والرصيد المنخفض', () async {
      final s = await seedProduct();
      var raw = await db.getStartupAlerts(nearExpiryDays: 90);
      expect(raw['expired'], hasLength(1));
      expect(raw['near_expiry'], hasLength(1));
      expect(raw['low_stock'], isEmpty);

      final expired = raw['expired']!.single;
      expect((expired['days_left'] as num).toInt(), lessThan(0));
      expect((expired['quantity'] as num).toInt(), 4);
      expect(expired['product_name'], 'بانادول اكسترا');
      expect(raw['near_expiry']!.single['batch_id'], s.near);

      // رصيد صالح 14 وحدة — يصبح منخفضًا عند رفع حد إعادة الطلب
      await db.updateProduct(s.productId, {'reorder_level': 20});
      raw = await db.getStartupAlerts(nearExpiryDays: 90);
      expect(raw['low_stock'], hasLength(1));
      final low = raw['low_stock']!.single;
      expect((low['sellable_quantity'] as num).toInt(), 14);
      expect((low['reorder_level'] as num).toInt(), 20);

      // النموذج يلخص النتيجة
      final alerts = StartupAlerts.fromMap(raw);
      expect(alerts.total, 3);
      expect(alerts.expiredValuePiasters, 10000); // 4 ÷ 2 × 5000
      expect(alerts.nearExpiryValuePiasters, 10000);
    });

    test('نافذة قرب الانتهاء تحترم عدد الأيام المطلوب', () async {
      await seedProduct(); // تشغيلة تنتهي بعد 20 يومًا
      expect(
        (await db.getStartupAlerts(nearExpiryDays: 10))['near_expiry'],
        isEmpty,
      );
      expect(
        (await db.getStartupAlerts(nearExpiryDays: 30))['near_expiry'],
        hasLength(1),
      );
      // حد صفر أو سالب = لا تنبيهات قريبة
      expect(
        (await db.getStartupAlerts(nearExpiryDays: 0))['near_expiry'],
        isEmpty,
      );
    });

    test('يستثني التشغيلات الفارغة والأصناف الموقوفة', () async {
      final s = await seedProduct();
      await db.writeOffBatch(s.expired);
      var raw = await db.getStartupAlerts();
      expect(raw['expired'], isEmpty);

      await db.setProductActive(s.productId, active: false);
      raw = await db.getStartupAlerts();
      expect(raw['expired'], isEmpty);
      expect(raw['near_expiry'], isEmpty);
      expect(raw['low_stock'], isEmpty);
      expect(StartupAlerts.fromMap(raw).isEmpty, isTrue);
    });

    test('التنبيه المنخفض لا يظهر لحد إعادة الطلب صفر ولا لنفاد تام', () async {
      final s = await seedProduct();
      expect((await db.getStartupAlerts())['low_stock'], isEmpty);

      await db.updateProduct(s.productId, {'reorder_level': 20});
      expect((await db.getStartupAlerts())['low_stock'], hasLength(1));

      // تصفير كل الرصيد ← خارج قائمة «منخفض» لأن الفلتر المخصص للنفاد
      await db.adjustBatchQuantity(s.near, newQuantity: 0, reason: 'اختبار');
      await db.adjustBatchQuantity(s.far, newQuantity: 0, reason: 'اختبار');
      expect((await db.getStartupAlerts())['low_stock'], isEmpty);
    });
  });
}
