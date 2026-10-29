import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../features/inventory/domain/drug_catalog.dart';
import 'db_schema.dart';

/// البيانات الافتراضية التي تُدرج عند إنشاء قاعدة البيانات لأول مرة
abstract final class SeedData {
  // ---------------- التصنيفات الدوائية ----------------
  static const List<String> categories = [
    'مسكنات وخافض حرارة',
    'مضادات حيوية',
    'أدوية القلب والضغط',
    'أدوية السكر',
    'فيتامينات ومكملات غذائية',
    'أدوية البرد والكحة',
    'أدوية الجهاز الهضمي',
    'أدوية جلدية',
    'أدوية الأطفال',
    'مستلزمات طبية',
    'مستحضرات تجميل وعناية',
    'قطرة العين والأذن',
    'أدوية المسالك البولية',
    'أدوية الغدة والهرمونات',
    'أدوية المخ والأعصاب',
    'أدوية الأورام والمناعة',
    'أدوية أخرى',
  ];

  // ---------------- وحدات القياس ----------------
  static const List<String> units = [
    'علبة',
    'شريط',
    'قرص',
    'كبسولة',
    'أمبول',
    'فيال',
    'زجاجة',
    'أنبوب',
    'كيس',
    'قطعة',
    'عبوة',
  ];

  // ---------------- موردين افتراضيين ----------------
  static const List<Map<String, String>> suppliers = [
    {'name': 'الشركة المصرية لتجارة الأدوية', 'phone': '0225740000'},
    {'name': 'ابن سينا فارما', 'phone': '0224140000'},
    {'name': 'المتحدة للصيادلة (UCP)', 'phone': '0226700000'},
  ];

  // ---------------- الإعدادات ----------------
  static const Map<String, String> settings = {
    'pharmacy_name': 'صيدليتي',
    'pharmacy_address': 'القاهرة — جمهورية مصر العربية',
    'pharmacy_phone': '',
    'currency_symbol': 'ج.م',
    'near_expiry_days': '90', // تنبيه قبل انتهاء الصلاحية بـ 90 يوماً
    'return_window_days': '14', // مهلة الاسترجاع بالأيام
    'tax_number': '', // رقم التسجيل الضريبي (يظهر على الإيصال)
    'commercial_register': '', // رقم السجل التجاري
    'require_open_shift': '1', // البيع يتطلب وردية مفتوحة
    'receipt_format': 'roll80', // roll80 | roll57 | a5 | a4
    'auto_print_after_sale': '0', // فتح معاينة الطباعة تلقائياً بعد البيع
    'auto_backup': '1', // نسخة احتياطية تلقائية يومية
    'startup_alerts': '1', // تنبيهات بدء التشغيل (منتهي/قارب/رصيد منخفض)
    'last_auto_backup': '',
    'last_cashier_name': '',
    'use_arabic_digits': '0', // 0 = أرقام 123 ، 1 = أرقام ١٢٣
    'theme_mode': 'dark', // dark | light
    'backup_after_each_operation': '0', // نسخة احتياطية بعد كل عملية
    'contact_marquee_enabled': '1', // الشريط المتحرك للدعم والتواصل
    'contact_marquee_text':
        'للدعم الفني وتطوير وتراخيص النظام | م/ عبد الله جميل — هاتف / واتساب: 01201395243',
    'contact_marquee_phone': '01201395243',
    'invoice_footer': 'شكراً لزيارتكم — نتمنى لكم دوام الصحة',
  };

  /// إدراج البيانات الأساسية (تصنيفات، وحدات، موردين، إعدادات)
  static Future<void> insertDefaults(DatabaseExecutor txn) async {
    final batch = txn.batch();
    for (var i = 0; i < categories.length; i++) {
      batch.insert(DbSchema.categories, {
        'name': categories[i],
        'sort_order': i,
        'color': i, // فهرس في AppColors.categoryPalette
      });
    }
    for (final u in units) {
      batch.insert(DbSchema.units, {'name': u});
    }
    for (final s in suppliers) {
      batch.insert(DbSchema.suppliers, s);
    }
    settings.forEach((key, value) {
      batch.insert(DbSchema.settings, {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    });
    await batch.commit(noResult: true);
  }

  /// إدراج دليل الأدوية القياسي (311 صنف) في المخزون برصيد صفر وبدون أسعار
  /// لتبدأ به كل الصيدليات تلقائياً.
  static Future<int> insertCatalogProducts(DatabaseExecutor txn) async {
    String? rawJson;
    try {
      final file = File('assets/data/drug_catalog.json');
      if (file.existsSync()) {
        rawJson = await file.readAsString();
      }
    } catch (_) {}

    if (rawJson == null) {
      try {
        final exeDir = File(Platform.resolvedExecutable).parent;
        final bundledFile = File(
          '${exeDir.path}/data/flutter_assets/assets/data/drug_catalog.json',
        );
        if (bundledFile.existsSync()) {
          rawJson = await bundledFile.readAsString();
        }
      } catch (_) {}
    }

    if (rawJson == null) {
      try {
        final bd = await rootBundle.load('assets/data/drug_catalog.json');
        rawJson = utf8.decode(
          bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes),
        );
      } catch (_) {}
    }

    if (rawJson == null || rawJson.isEmpty) return 0;

    final catalog = DrugCatalogIndex.parse(rawJson);

    final catRows = await txn.query(
      DbSchema.categories,
      columns: ['id', 'name'],
    );
    final catMap = {
      for (final r in catRows) r['name'] as String: r['id'] as int,
    };

    // التأكد من وجود أي تصنيف جديد ورد في الدليل
    for (final c in catalog.categories) {
      if (!catMap.containsKey(c)) {
        final id = await txn.insert(DbSchema.categories, {
          'name': c,
          'sort_order': catMap.length,
          'color': catMap.length % 14,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        catMap[c] = id;
      }
    }

    final unitRows = await txn.query(DbSchema.units, columns: ['id', 'name']);
    final unitMap = {
      for (final r in unitRows) r['name'] as String: r['id'] as int,
    };

    final existingRows = await txn.query(DbSchema.products, columns: ['name']);
    final existingNames = [for (final r in existingRows) r['name'] as String];

    final plan = planCatalogImport(
      entries: catalog.entries,
      existingProductNames: existingNames,
      categoryIdsByName: catMap,
      unitIdsByName: unitMap,
    );

    if (plan.isEmpty) return 0;

    const chunkSize = 2000;
    for (var i = 0; i < plan.rows.length; i += chunkSize) {
      final end = (i + chunkSize < plan.rows.length)
          ? i + chunkSize
          : plan.rows.length;
      final batch = txn.batch();
      for (var j = i; j < end; j++) {
        batch.insert(DbSchema.products, plan.rows[j]);
      }
      await batch.commit(noResult: true);
    }
    return plan.count;
  }

  /// إدراج أصناف تجريبية مع تشغيلات بتواريخ صلاحية متفاوتة لاختبار FEFO
  static Future<void> insertDemoProducts(DatabaseExecutor txn) async {
    Future<Map<String, int>> idMap(String table) async {
      final rows = await txn.query(table, columns: ['id', 'name']);
      return {for (final r in rows) r['name'] as String: r['id'] as int};
    }

    final cat = await idMap(DbSchema.categories);
    final unit = await idMap(DbSchema.units);
    final supplierRows = await txn.query(DbSchema.suppliers, columns: ['id']);
    final supplierId = supplierRows.first['id'] as int;
    final now = DateTime.now();

    String inDays(int days) {
      final d = now.add(Duration(days: days));
      return '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
    }

    for (final p in _demoProducts) {
      final perUnit = p.perUnit;
      final productId = await txn.insert(DbSchema.products, {
        'barcode': p.barcode,
        'name': p.name,
        'generic_name': p.generic,
        'manufacturer': p.manufacturer,
        'category_id': cat[p.category],
        'unit_id': unit[p.unit],
        'sub_unit_id': p.subUnit == null ? null : unit[p.subUnit],
        'sub_units_per_unit': perUnit,
        'sell_price_piasters': p.pricePiasters,
        'allow_sub_unit_sale': p.subUnit != null ? 1 : 0,
        'reorder_level': p.reorderUnits * perUnit,
        'requires_prescription': p.rx ? 1 : 0,
      });

      for (final b in p.batches) {
        final qty = b.units * perUnit;
        final batchId = await txn.insert(DbSchema.batches, {
          'product_id': productId,
          'supplier_id': supplierId,
          'batch_number': b.number,
          'expiry_date': inDays(b.expiresInDays),
          'quantity': qty,
          'initial_quantity': qty,
          'cost_piasters': (p.pricePiasters * 0.8).round(), // هامش 20% تقريباً
        });
        await txn.insert(DbSchema.stockMovements, {
          'product_id': productId,
          'batch_id': batchId,
          'type': 'purchase',
          'quantity': qty,
          'reference': 'رصيد افتتاحي',
        });
      }
    }
  }

  static const List<_DemoProduct> _demoProducts = [
    _DemoProduct(
      null,
      'بانادول اكسترا 24 قرص',
      'باراسيتامول + كافيين',
      'جلاكسو سميث كلاين',
      'مسكنات وخافض حرارة',
      'علبة',
      'شريط',
      2,
      6600,
      10,
      false,
      [
        _DemoBatch('PX-2401', -12, 4), // منتهية — لن تُباع
        _DemoBatch('PX-2402', 25, 6), // الأقرب انتهاءً — تُصرف أولاً
        _DemoBatch('PX-2405', 420, 30),
      ],
    ),
    _DemoProduct(
      null,
      'كتافلام 50 مجم 20 قرص',
      'ديكلوفيناك بوتاسيوم',
      'نوفارتس',
      'مسكنات وخافض حرارة',
      'علبة',
      'شريط',
      2,
      5800,
      8,
      false,
      [_DemoBatch('CT-1188', 60, 5), _DemoBatch('CT-1210', 300, 20)],
    ),
    _DemoProduct(
      null,
      'أوجمنتين 1 جم 14 قرص',
      'أموكسيسيلين + حمض الكلافولانيك',
      'جلاكسو سميث كلاين',
      'مضادات حيوية',
      'علبة',
      'شريط',
      2,
      13500,
      6,
      true,
      [_DemoBatch('AG-7731', 45, 3), _DemoBatch('AG-7790', 510, 15)],
    ),
    _DemoProduct(
      null,
      'كونكور 5 مجم 30 قرص',
      'بيسوبرولول',
      'ميرك',
      'أدوية القلب والضغط',
      'علبة',
      'شريط',
      3,
      8400,
      5,
      true,
      [_DemoBatch('CN-5002', 200, 12)],
    ),
    _DemoProduct(
      null,
      'جلوكوفاج 500 مجم 50 قرص',
      'ميتفورمين',
      'ميرك',
      'أدوية السكر',
      'علبة',
      'شريط',
      5,
      4200,
      10,
      true,
      [_DemoBatch('GL-3011', 15, 2), _DemoBatch('GL-3050', 365, 25)],
    ),
    _DemoProduct(
      null,
      'سي ريتارد 500 مجم 20 كبسولة',
      'فيتامين سي',
      'أمون للأدوية',
      'فيتامينات ومكملات غذائية',
      'علبة',
      'شريط',
      2,
      3600,
      10,
      false,
      [_DemoBatch('CR-0907', 280, 18)],
    ),
    _DemoProduct(
      null,
      'بروسبان شراب 100 مل',
      'خلاصة أوراق اللبلاب',
      'إنجلهارد',
      'أدوية البرد والكحة',
      'زجاجة',
      null,
      1,
      7500,
      4,
      false,
      [_DemoBatch('PR-4420', 80, 3), _DemoBatch('PR-4471', 400, 10)],
    ),
    _DemoProduct(
      null,
      'أنتينال 24 كبسولة',
      'نيفوروكسازيد',
      'أمون للأدوية',
      'أدوية الجهاز الهضمي',
      'علبة',
      'شريط',
      2,
      3900,
      6,
      false,
      [_DemoBatch('AN-1102', 150, 14)],
    ),
    _DemoProduct(
      null,
      'ميبو مرهم 15 جم',
      'زيت السمسم + بيتا سيتوستيرول',
      'جلفار',
      'أدوية جلدية',
      'أنبوب',
      null,
      1,
      4500,
      3,
      false,
      [_DemoBatch('MB-2290', 330, 8)],
    ),
    _DemoProduct(
      null,
      'سرنجة 5 مل',
      null,
      'ميديكال يونيون',
      'مستلزمات طبية',
      'قطعة',
      null,
      1,
      300,
      50,
      false,
      [_DemoBatch('SY-0001', 900, 200)],
    ),
  ];
}

class _DemoProduct {
  const _DemoProduct(
    this.barcode,
    this.name,
    this.generic,
    this.manufacturer,
    this.category,
    this.unit,
    this.subUnit,
    this.perUnit,
    this.pricePiasters,
    this.reorderUnits,
    this.rx,
    this.batches,
  );

  final String? barcode;
  final String name;
  final String? generic;
  final String manufacturer;
  final String category;
  final String unit;
  final String? subUnit;
  final int perUnit;
  final int pricePiasters;
  final int reorderUnits;
  final bool rx;
  final List<_DemoBatch> batches;
}

class _DemoBatch {
  const _DemoBatch(this.number, this.expiresInDays, this.units);
  final String number;
  final int expiresInDays;
  final int units;
}
