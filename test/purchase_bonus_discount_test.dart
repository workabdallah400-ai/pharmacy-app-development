import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:pharmacy_pos/core/database/db_schema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late DatabaseHelper db;
  late String tempDbPath;

  setUp(() async {
    sqfliteFfiInit();
    final tempDir = await Directory.systemTemp.createTemp('pharmacy_pbd_test_');
    tempDbPath = '${tempDir.path}/test.db';
    DatabaseHelper.seedDemoData = false;
    DatabaseHelper.seedCatalogData = false;
    db = DatabaseHelper.withPath(tempDbPath);
  });

  tearDown(() async {
    await db.close();
    final f = File(tempDbPath);
    if (await f.exists()) await f.delete();
    final dir = Directory(f.parent.path);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<int> insertTestProduct({
    String name = 'علاج تجريبي',
    int perUnit = 2,
    int sellPricePiasters = 12000,
  }) async {
    final catRows = await (await db.database).query(DbSchema.categories);
    final unitRows = await (await db.database).query(DbSchema.units);
    final catId = catRows.first['id'] as int;
    final unitId = unitRows.first['id'] as int;

    return db.createProduct({
      'name': name,
      'barcode': null,
      'category_id': catId,
      'unit_id': unitId,
      'sub_units_per_unit': perUnit,
      'sell_price_piasters': sellPricePiasters,
    });
  }

  group('فواتير المشتريات — حالات البونص والخصم الأربعة', () {
    test('الحالة الأولى: بونص فقط (علب مجانية دون خصم نقدي)', () async {
      final pId = await insertTestProduct(name: 'دواء بونص فقط', perUnit: 1);
      final supId = await db.insertSupplier('مورد بونص');

      // شراء 10 علب بسعر 100 ج.م + 2 علبة بونص مجاناً
      final invoiceId = await db.createPurchaseInvoice(
        invoiceNumber: 'INV-BONUS-1',
        supplierId: supId,
        invoiceDate: DateTime(2026, 1, 1),
        lines: [
          (
            productId: pId,
            batchNumber: 'BATCH-B1',
            expiryDate: DateTime(2027, 12, 31),
            quantity: 10,
            bonusQuantity: 2,
            costPiasters: 10000, // 100 ج.م للعلبة
            discountPercent: 0.0,
          ),
        ],
      );

      final inv = (await db.getPurchaseInvoices(supplierId: supId)).first;
      // الإجمالي المطلوب سداده = 10 علب × 100 ج.م = 1,000 ج.م (100000 قرش)
      expect(inv['total_piasters'], 100000);

      // البضاعة المستلمة في المخزون = 10 + 2 = 12 علبة
      final items = await db.getPurchaseInvoiceItems(invoiceId);
      final batchId = (items.single['batch_id'] as num).toInt();
      final batches = await (await db.database).query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
      );
      expect((batches.single['quantity'] as num).toInt(), 12);
      // سعر شراء العلبة للمخزون
      expect((batches.single['cost_piasters'] as num).toInt(), 10000);
    });

    test('الحالة الثانية: خصم فقط (خصم على الكمية دون بونص)', () async {
      final pId = await insertTestProduct(name: 'دواء خصم فقط', perUnit: 1);
      final supId = await db.insertSupplier('مورد خصم');

      // شراء 10 علب بسعر 100 ج.م مع خصم 20% وبلا بونص
      final invoiceId = await db.createPurchaseInvoice(
        invoiceNumber: 'INV-DISC-1',
        supplierId: supId,
        invoiceDate: DateTime(2026, 1, 1),
        lines: [
          (
            productId: pId,
            batchNumber: 'BATCH-D1',
            expiryDate: DateTime(2027, 12, 31),
            quantity: 10,
            bonusQuantity: 0,
            costPiasters: 10000, // 100 ج.م للعلبة
            discountPercent: 20.0, // 20% خصم
          ),
        ],
      );

      final inv = (await db.getPurchaseInvoices(supplierId: supId)).first;
      // 10 × 100 = 1000 ج.م − 20% (200 ج.م) = 800 ج.م (80000 قرش)
      expect(inv['total_piasters'], 80000);

      final items = await db.getPurchaseInvoiceItems(invoiceId);
      final batchId = (items.single['batch_id'] as num).toInt();
      final batches = await (await db.database).query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
      );
      // الكمية = 10 علب
      expect((batches.single['quantity'] as num).toInt(), 10);
      // التكلفة الفعلية = 80 ج.م (8000 قرش)
      expect((batches.single['cost_piasters'] as num).toInt(), 8000);
    });

    test('الحالة الثالثة: بونص وخصم معاً (علب بونص مجانية + خصم %)', () async {
      final pId = await insertTestProduct(name: 'دواء بونص وخصم', perUnit: 1);
      final supId = await db.insertSupplier('مورد بونص وخصم');

      // شراء 10 علب بسعر 100 ج.م + 2 بونص + خصم 20%
      final invoiceId = await db.createPurchaseInvoice(
        invoiceNumber: 'INV-BOTH-1',
        supplierId: supId,
        invoiceDate: DateTime(2026, 1, 1),
        lines: [
          (
            productId: pId,
            batchNumber: 'BATCH-BOD1',
            expiryDate: DateTime(2027, 12, 31),
            quantity: 10,
            bonusQuantity: 2,
            costPiasters: 10000,
            discountPercent: 20.0,
          ),
        ],
      );

      final inv = (await db.getPurchaseInvoices(supplierId: supId)).first;
      // الصافي المطلوب سداده = 800 ج.م (80000 قرش)
      expect(inv['total_piasters'], 80000);

      final items = await db.getPurchaseInvoiceItems(invoiceId);
      final batchId = (items.single['batch_id'] as num).toInt();
      final batches = await (await db.database).query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
      );
      // الكمية في المخزون = 10 + 2 = 12 علبة
      expect((batches.single['quantity'] as num).toInt(), 12);
      // سعر شراء العلبة بعد خصم 20%
      expect((batches.single['cost_piasters'] as num).toInt(), 8000);
    });

    test('الحالة الرابعة: بدون بونص ولا خصم (فاتورة عادية)', () async {
      final pId = await insertTestProduct(name: 'دواء عادي', perUnit: 1);
      final supId = await db.insertSupplier('مورد عادي');

      final invoiceId = await db.createPurchaseInvoice(
        invoiceNumber: 'INV-REG-1',
        supplierId: supId,
        invoiceDate: DateTime(2026, 1, 1),
        lines: [
          (
            productId: pId,
            batchNumber: 'BATCH-R1',
            expiryDate: DateTime(2027, 12, 31),
            quantity: 10,
            bonusQuantity: 0,
            costPiasters: 10000,
            discountPercent: 0.0,
          ),
        ],
      );

      final inv = (await db.getPurchaseInvoices(supplierId: supId)).first;
      expect(inv['total_piasters'], 100000);

      final items = await db.getPurchaseInvoiceItems(invoiceId);
      final batchId = (items.single['batch_id'] as num).toInt();
      final batches = await (await db.database).query(
        DbSchema.batches,
        where: 'id = ?',
        whereArgs: [batchId],
      );
      expect((batches.single['quantity'] as num).toInt(), 10);
      expect((batches.single['cost_piasters'] as num).toInt(), 10000);
    });

    test('خصم إضافي على إجمالي الفاتورة', () async {
      final pId = await insertTestProduct(name: 'دواء خصم فاتورة', perUnit: 1);
      final supId = await db.insertSupplier('مورد خصم إجمالي');

      // 10 علب × 100 ج.م = 1000 ج.م، مع خصم إضافي 150 ج.م على الفاتورة
      await db.createPurchaseInvoice(
        invoiceNumber: 'INV-TOTDISC-1',
        supplierId: supId,
        invoiceDate: DateTime(2026, 1, 1),
        discountPiasters: 15000, // 150 ج.م خصم الفاتورة
        lines: [
          (
            productId: pId,
            batchNumber: 'BATCH-TD1',
            expiryDate: DateTime(2027, 12, 31),
            quantity: 10,
            bonusQuantity: 0,
            costPiasters: 10000,
            discountPercent: 0.0,
          ),
        ],
      );

      final inv = (await db.getPurchaseInvoices(supplierId: supId)).first;
      expect(inv['subtotal_piasters'], 100000);
      expect(inv['discount_piasters'], 15000);
      expect(inv['total_piasters'], 85000); // 1000 - 150 = 850 ج.م
    });
  });

  group('إدارة الباركود — بدون باركود مسبق وإدخال يدوي', () {
    test('الأصناف تنشأ بدون باركود افتراضي (null)', () async {
      final pId = await insertTestProduct(name: 'دواء بلا باركود');
      final stock = await db.getProductStock(pId);
      expect(stock?['barcode'], isNull);
    });

    test('تحديث الباركود والبحث به', () async {
      final pId = await insertTestProduct(name: 'بنادول إضافي');
      await db.updateProduct(pId, {'barcode': '6224000998877'});

      final stock = await db.getProductStock(pId);
      expect(stock?['barcode'], '6224000998877');

      // فحص وجوده في البحث
      expect(await db.barcodeExists('6224000998877'), isTrue);
      expect(
        await db.barcodeExists('6224000998877', excludeProductId: pId),
        isFalse,
      );
    });

    test('فلتر الأصناف التي بلا باركود (noBarcode)', () async {
      final p1 = await insertTestProduct(name: 'صنف بلا كود');
      final p2 = await insertTestProduct(name: 'صنف له كود');
      await db.updateProduct(p2, {'barcode': '1234567890123'});

      final missing = await db.getInventory(filter: InventoryFilter.noBarcode);
      final missingIds = missing.map((m) => m['id']).toList();
      expect(missingIds, contains(p1));
      expect(missingIds, isNot(contains(p2)));
    });

    test('مسح جميع الباركودات clearAllBarcodes', () async {
      final p1 = await insertTestProduct(name: 'صنف 1');
      final p2 = await insertTestProduct(name: 'صنف 2');
      await db.updateProduct(p1, {'barcode': '1111111111111'});
      await db.updateProduct(p2, {'barcode': '2222222222222'});

      final cleared = await db.clearAllBarcodes();
      expect(cleared, greaterThanOrEqualTo(2));

      final p1Stock = await db.getProductStock(p1);
      final p2Stock = await db.getProductStock(p2);
      expect(p1Stock?['barcode'], isNull);
      expect(p2Stock?['barcode'], isNull);
    });
  });
}
