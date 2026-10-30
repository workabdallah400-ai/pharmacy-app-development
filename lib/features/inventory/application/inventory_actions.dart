import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/providers/core_providers.dart';
import '../../users/application/users_providers.dart';
import '../../users/domain/user_models.dart';
import '../domain/drug_catalog.dart';
import '../domain/excel_import.dart';
import '../domain/pricing_models.dart';
import '../domain/purchase_models.dart';

/// نتيجة استيراد أصناف من دليل الأدوية إلى المخزون (برصيد صفر).
class CatalogImportResult {
  const CatalogImportResult({required this.added, required this.skipped});

  final int added;
  final int skipped;
}

/// بيانات نموذج الصنف (إضافة / تعديل) — كل المبالغ بالقرش
class ProductDraft {
  const ProductDraft({
    required this.name,
    required this.unitId,
    required this.perUnit,
    required this.sellPricePiasters,
    this.id,
    this.barcode = '',
    this.genericName = '',
    this.manufacturer = '',
    this.categoryId,
    this.subUnitId,
    this.subUnitPricePiasters,
    this.imagePath,
    this.allowSubUnitSale = false,
    this.reorderLevel = 0,
    this.requiresPrescription = false,
    this.isActive = true,
  });

  final int? id;
  final String name;
  final String barcode;
  final String genericName;
  final String manufacturer;
  final int? categoryId;
  final int unitId;
  final int? subUnitId;
  final int perUnit;
  final int sellPricePiasters;
  final int? subUnitPricePiasters;
  final String? imagePath;
  final bool allowSubUnitSale;

  /// بالوحدة الصغرى
  final int reorderLevel;
  final bool requiresPrescription;
  final bool isActive;

  bool get isNew => id == null;

  Map<String, Object?> toRow() {
    final hasSub = subUnitId != null && perUnit > 1;
    return {
      'name': name.trim(),
      'barcode': barcode,
      'generic_name': genericName,
      'manufacturer': manufacturer,
      'category_id': categoryId,
      'unit_id': unitId,
      'sub_unit_id': hasSub ? subUnitId : null,
      'sub_units_per_unit': hasSub ? perUnit : 1,
      'sell_price_piasters': sellPricePiasters,
      'sub_unit_price_piasters': (hasSub && allowSubUnitSale)
          ? subUnitPricePiasters
          : null,
      'image_path': (imagePath?.trim().isEmpty ?? true)
          ? null
          : imagePath!.trim(),
      'allow_sub_unit_sale': hasSub && allowSubUnitSale ? 1 : 0,
      'reorder_level': reorderLevel,
      'requires_prescription': requiresPrescription ? 1 : 0,
      'is_active': isActive ? 1 : 0,
    };
  }
}

/// خطأ تحقق يُعرض للمستخدم كما هو
class InventoryValidationException implements Exception {
  const InventoryValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// كل عمليات الكتابة في وحدة المخزون.
/// بعد كل عملية ناجحة: bump() لإشارة المخزون ← تتحدث شاشة المخزون والكاشير معاً.
class InventoryActions {
  InventoryActions(this._ref);
  final Ref _ref;

  DatabaseHelper get _db => _ref.read(databaseHelperProvider);
  void _changed() => _ref.read(stockRevisionProvider.notifier).bump();

  bool _can(AppPermission permission) =>
      _ref.read(authProvider).can(permission);

  /// حماية على مستوى الإجراء نفسه — لا تعتمد على إخفاء الأزرار فقط.
  void _require(AppPermission permission, String message) {
    if (!_can(permission)) throw InventoryValidationException(message);
  }

  // ---------------------------------------------------------------------------
  //  الأصناف
  // ---------------------------------------------------------------------------

  /// حفظ صنف (إضافة أو تعديل) — يُرجع معرّف الصنف
  Future<int> saveProduct(
    ProductDraft draft, {
    OpeningBatch? openingBatch,
  }) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية تعديل المخزون');
    if (draft.name.trim().isEmpty) {
      throw const InventoryValidationException('اسم الصنف مطلوب');
    }
    if (await _db.barcodeExists(draft.barcode, excludeProductId: draft.id)) {
      throw InventoryValidationException(
        'الباركود "${draft.barcode.trim()}" مسجل لصنف آخر',
      );
    }

    final row = draft.toRow();

    // الموظف يضيف/يعدّل بيانات الصنف فقط — السعر يبقى كما هو (أو صفرًا للجديد)
    // حتى يحدده المدير من شاشة التسعير.
    if (!_can(AppPermission.pricing)) {
      if (draft.isNew) {
        row['sell_price_piasters'] = 0;
      } else {
        final current = await _db.getProductStock(draft.id!);
        row['sell_price_piasters'] =
            (current?['sell_price_piasters'] as num?)?.toInt() ?? 0;
      }
    }

    // الكميات مخزنة بالوحدة الصغرى: تغيير "عدد الصغرى في الكبرى" بعد وجود أرصدة أو مبيعات
    // يغيّر معنى كل الكميات المسجلة (20 شريطاً = 10 علب ← تصبح 6 علب و 2 شريط)
    if (!draft.isNew) {
      final current = await _db.getProductStock(draft.id!);
      final perChanged =
          current != null &&
          ((current['sub_units_per_unit'] as int?) ?? 1) !=
              row['sub_units_per_unit'];
      if (perChanged && await _db.productHasHistory(draft.id!)) {
        throw const InventoryValidationException(
          'لا يمكن تغيير عدد الوحدات الصغرى في الكبرى لصنف له تشغيلات أو مبيعات مسجلة — '
          'أنشئ صنفاً جديداً للعبوة الجديدة وأوقف القديم',
        );
      }
    }

    try {
      final int id;
      if (draft.isNew) {
        id = await _db.createProduct(row, openingBatch: openingBatch);
      } else {
        await _db.updateProduct(draft.id!, row);
        id = draft.id!;
      }
      _changed();
      return id;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw const InventoryValidationException('يوجد صنف آخر بنفس الباركود');
      }
      rethrow;
    }
  }

  Future<void> setProductActive(int id, {required bool active}) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية تعديل المخزون');
    await _db.setProductActive(id, active: active);
    _changed();
  }

  /// حفظ تعديلات شاشة التسعير السريع (سعر البيع + حد التنبيه).
  Future<int> savePrices(
    List<({int id, int sellPricePiasters, int reorderLevel})> rows,
  ) async {
    _require(AppPermission.pricing, 'تعديل الأسعار متاح لحساب المدير فقط');
    for (final r in rows) {
      if (r.sellPricePiasters < 0 ||
          r.sellPricePiasters > maxSellPricePiasters) {
        throw const InventoryValidationException(
          'سعر البيع يجب أن يكون بين صفر و 99,999.99 ج.م',
        );
      }
      if (r.reorderLevel < 0) {
        throw const InventoryValidationException('حد التنبيه لا يكون سالبًا');
      }
    }
    final saved = await _db.updateProductPricesBulk(rows);
    if (saved > 0) _changed();
    return saved;
  }

  /// حفظ تعديلات شاشة التسعير السريع الشاملة (سعر البيع + سعر الشراء/التكلفة + الكمية/الرصيد + الباركود).
  Future<int> saveQuickPricing(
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
    _require(AppPermission.pricing, 'تعديل الأسعار متاح لحساب المدير فقط');
    final seenBarcodes = <String, int>{};
    for (final r in rows) {
      if (r.sellPricePiasters < 0 ||
          r.sellPricePiasters > maxSellPricePiasters) {
        throw const InventoryValidationException(
          'سعر البيع يجب أن يكون بين صفر و 99,999.99 ج.م',
        );
      }
      if (r.costPiasters != null &&
          (r.costPiasters! < 0 || r.costPiasters! > maxSellPricePiasters)) {
        throw const InventoryValidationException(
          'سعر الشراء يجب أن يكون بين صفر و 99,999.99 ج.م',
        );
      }
      if (r.quantity != null && (r.quantity! < 0 || r.quantity! > 999999)) {
        throw const InventoryValidationException(
          'الكمية يجب أن تكون بين صفر و 999,999',
        );
      }
      if (r.reorderLevel < 0) {
        throw const InventoryValidationException('حد التنبيه لا يكون سالبًا');
      }

      if (r.updateBarcode &&
          r.barcode != null &&
          r.barcode!.trim().isNotEmpty) {
        final code = r.barcode!.trim();
        if (seenBarcodes.containsKey(code)) {
          throw InventoryValidationException(
            'الباركود "$code" مكرر لأكثر من صنف في القائمة',
          );
        }
        seenBarcodes[code] = r.id;

        if (await _db.barcodeExists(code, excludeProductId: r.id)) {
          throw InventoryValidationException(
            'الباركود "$code" مستخدم بالفعل لصنف آخر',
          );
        }
      }
    }
    final saved = await _db.updateQuickPricingBulk(rows);
    if (saved > 0) _changed();
    return saved;
  }

  /// تعيين أو تعديل باركود صنف محدد.
  Future<void> setProductBarcode(int productId, String? barcode) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية تعديل المخزون');
    final code = barcode?.trim();
    if (code != null && code.isNotEmpty) {
      if (await _db.barcodeExists(code, excludeProductId: productId)) {
        throw InventoryValidationException('الباركود "$code" مسجل لصنف آخر');
      }
    }
    await _db.updateProduct(productId, {
      'barcode': (code == null || code.isEmpty) ? null : code,
    });
    _changed();
  }

  /// مسح كافة الباركودات المسجلة للبدء بدون أي باركود مسبق.
  Future<int> clearAllBarcodes() async {
    _require(AppPermission.pricing, 'تعديل الباركود متاح لحساب المدير فقط');
    final cleared = await _db.clearAllBarcodes();
    if (cleared > 0) _changed();
    return cleared;
  }

  /// توليد باركود داخلي للأصناف التي لا باركود لها ([productId] لصنف واحد).
  Future<int> fillMissingBarcodes({int? productId}) async {
    _require(AppPermission.pricing, 'توليد الباركود متاح لحساب المدير فقط');
    final added = await _db.assignInternalBarcodes(productId: productId);
    if (added > 0) _changed();
    return added;
  }

  /// إضافة أصناف دليل الأدوية إلى المخزون برصيد صفر وبلا سعر بيع.
  ///
  /// الأصناف الموجودة (بنفس الاسم العربي بعد التطبيع) تُتخطى، فلا يتكرر
  /// الاستيراد عند الضغط مرة ثانية.
  Future<CatalogImportResult> importCatalogEntries(
    List<DrugCatalogEntry> entries,
  ) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية تعديل المخزون');
    if (entries.isEmpty) {
      return const CatalogImportResult(added: 0, skipped: 0);
    }
    final existingNames = await _db.getAllProductNames();
    final categories = await _db.getCategoriesWithCounts();
    final units = await _db.getUnits();

    final plan = planCatalogImport(
      entries: entries,
      existingProductNames: existingNames,
      categoryIdsByName: {
        for (final r in categories)
          r['name'] as String: (r['id'] as num).toInt(),
      },
      unitIdsByName: {
        for (final r in units) r['name'] as String: (r['id'] as num).toInt(),
      },
    );
    if (plan.isEmpty) {
      return CatalogImportResult(added: 0, skipped: plan.skippedExisting);
    }
    await _db.insertProductsBulk(plan.rows);
    _changed();
    return CatalogImportResult(
      added: plan.count,
      skipped: plan.skippedExisting,
    );
  }

  /// يحلّل صفوف Excel مقابل البيانات الحالية (أسماء وباركودات ووحدات وتصنيفات)
  /// دون أي كتابة — للمعاينة قبل الاستيراد.
  Future<ExcelImportPlan> previewExcelImport(List<List<String?>> rows) async {
    final existingNames = await _db.getAllProductNames();
    final categories = await _db.getCategoriesWithCounts();
    final units = await _db.getUnits();
    final barcodes = await _db.getAllBarcodes();
    return planExcelImport(
      rows: rows,
      existingNames: existingNames,
      categories: [
        for (final r in categories)
          ImportRef(
            id: (r['id'] as num).toInt(),
            name: (r['name'] as String?) ?? '',
          ),
      ],
      units: [
        for (final r in units)
          ImportRef(
            id: (r['id'] as num).toInt(),
            name: (r['name'] as String?) ?? '',
          ),
      ],
      existingBarcodes: barcodes.toSet(),
      defaultUnitId: units.isEmpty ? null : (units.first['id'] as num).toInt(),
    );
  }

  /// إضافة الأصناف الصحيحة من خطة استيراد Excel (برصيد صفر).
  Future<CatalogImportResult> importExcelRows(ExcelImportPlan plan) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية تعديل المخزون');
    final valid = plan.validRows;
    if (valid.isEmpty) {
      return CatalogImportResult(added: 0, skipped: plan.skippedExisting);
    }
    await _db.insertProductsBulk([for (final r in valid) r.toProductRow()]);
    _changed();
    return CatalogImportResult(
      added: valid.length,
      skipped: plan.skippedExisting,
    );
  }

  // ---------------------------------------------------------------------------
  //  التشغيلات
  // ---------------------------------------------------------------------------

  /// استلام بضاعة — [quantity] بالوحدة الصغرى، [costPiasters] لتكلفة الوحدة الكبرى
  Future<int> receiveBatch({
    required int productId,
    required String batchNumber,
    required DateTime expiryDate,
    required int quantity,
    required int costPiasters,
    int? supplierId,
    String? reference,
  }) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية استلام البضاعة');
    if (batchNumber.trim().isEmpty) {
      throw const InventoryValidationException('رقم التشغيلة مطلوب');
    }
    if (quantity <= 0) {
      throw const InventoryValidationException(
        'الكمية يجب أن تكون أكبر من صفر',
      );
    }
    final id = await _db.receiveBatch(
      productId: productId,
      batchNumber: batchNumber,
      expiryDate: expiryDate,
      quantity: quantity,
      costPiasters: costPiasters,
      supplierId: supplierId,
      reference: reference,
    );
    _changed();
    return id;
  }

  Future<int> adjustBatch(
    int batchId, {
    required int newQuantity,
    required String reason,
  }) async {
    _require(AppPermission.inventory, 'ليس لديك صلاحية تعديل المخزون');
    final diff = await _db.adjustBatchQuantity(
      batchId,
      newQuantity: newQuantity,
      reason: reason,
    );
    if (diff != 0) _changed();
    return diff;
  }

  Future<void> updateBatchInfo(
    int batchId, {
    required String batchNumber,
    required DateTime expiryDate,
    required int costPiasters,
    int? supplierId,
  }) async {
    _require(AppPermission.pricing, 'تعديل بيانات التشغيلة متاح للمدير فقط');
    try {
      await _db.updateBatchInfo(
        batchId,
        batchNumber: batchNumber,
        expiryDate: expiryDate,
        costPiasters: costPiasters,
        supplierId: supplierId,
      );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw const InventoryValidationException(
          'رقم التشغيلة مستخدم لنفس الصنف',
        );
      }
      rethrow;
    }
    _changed();
  }

  Future<void> writeOffBatch(int batchId, {String? reason}) async {
    _require(AppPermission.stocktake, 'إعدام التشغيلات متاح للمدير فقط');
    await _db.writeOffBatch(batchId, reason: reason);
    _changed();
  }

  /// الجرد الشامل — يحدّث أرصدة التشغيلات ويسجّل الفروق.
  Future<({int changed, int increases, int decreases, int netUnits})>
  applyStocktake({
    required Map<int, int> counts,
    String reason = 'جرد دوري',
  }) async {
    _require(AppPermission.stocktake, 'الجرد الشامل متاح لحساب المدير فقط');
    final result = await _db.applyStocktake(counts: counts, reason: reason);
    if (result.changed > 0) _changed();
    return result;
  }

  // ---------------------------------------------------------------------------
  //  فواتير المشتريات وحساب الموردين
  // ---------------------------------------------------------------------------

  /// حفظ فاتورة مشتريات كاملة (عدة أصناف) + استلام تشغيلاتها.
  Future<int> createPurchaseInvoice({
    required String invoiceNumber,
    required DateTime invoiceDate,
    required List<PurchaseLineInput> lines,
    int? supplierId,
    int discountPiasters = 0,
    int paidPiasters = 0,
    String? notes,
  }) async {
    _require(AppPermission.purchasing, 'المشتريات متاحة لحساب المدير فقط');
    if (invoiceNumber.trim().isEmpty) {
      throw const InventoryValidationException('رقم فاتورة المورد مطلوب');
    }
    if (lines.isEmpty) {
      throw const InventoryValidationException('أضف صنفًا واحدًا على الأقل');
    }
    for (final line in lines) {
      final error = validatePurchaseLine(
        productId: line.productId,
        batchNumber: line.batchNumber,
        expiryText: formatExpiryInput(line.expiryDate),
        quantity: line.quantity,
        costPiasters: line.costPiasters,
      );
      if (error != null) throw InventoryValidationException(error);
    }
    if (discountPiasters < 0) {
      throw const InventoryValidationException('الخصم لا يكون سالبًا');
    }
    if (paidPiasters < 0) {
      throw const InventoryValidationException('المدفوع لا يكون سالبًا');
    }
    try {
      final id = await _db.createPurchaseInvoice(
        invoiceNumber: invoiceNumber,
        supplierId: supplierId,
        invoiceDate: invoiceDate,
        discountPiasters: discountPiasters,
        paidPiasters: paidPiasters,
        notes: notes,
        lines: [
          for (final l in lines)
            (
              productId: l.productId,
              batchNumber: l.batchNumber,
              expiryDate: l.expiryDate,
              quantity: l.quantity,
              bonusQuantity: l.bonusQuantity,
              costPiasters: l.costPiasters,
              discountPercent: l.discountPercent,
            ),
        ],
      );
      _changed();
      return id;
    } on ArgumentError catch (e) {
      throw InventoryValidationException('${e.message}');
    } on StateError catch (e) {
      throw InventoryValidationException(e.message);
    }
  }

  Future<int> addSupplierPayment({
    required int supplierId,
    required int amountPiasters,
    String method = 'cash',
    String? note,
  }) async {
    _require(AppPermission.purchasing, 'مدفوعات الموردين متاحة للمدير فقط');
    if (amountPiasters <= 0) {
      throw const InventoryValidationException(
        'مبلغ الدفعة يجب أن يكون أكبر من صفر',
      );
    }
    final id = await _db.addSupplierPayment(
      supplierId: supplierId,
      amountPiasters: amountPiasters,
      method: method,
      note: note,
    );
    _changed();
    return id;
  }

  /// إرجاع بضاعة من تشغيلة إلى المورد (تُخصم من المخزون وتُخصم من مستحقاته).
  Future<int> returnToSupplier({
    required int batchId,
    required int quantity,
    required int amountPiasters,
    String? reason,
  }) async {
    _require(AppPermission.purchasing, 'مرتجعات الموردين متاحة للمدير فقط');
    if (quantity <= 0) {
      throw const InventoryValidationException(
        'الكمية يجب أن تكون أكبر من صفر',
      );
    }
    if (amountPiasters < 0) {
      throw const InventoryValidationException('قيمة المرتجع لا تكون سالبة');
    }
    try {
      final id = await _db.returnToSupplier(
        batchId: batchId,
        quantity: quantity,
        amountPiasters: amountPiasters,
        reason: reason,
      );
      _changed();
      return id;
    } on StateError catch (e) {
      throw InventoryValidationException(e.message);
    }
  }

  // ---------------------------------------------------------------------------
  //  التصنيفات والموردين
  // ---------------------------------------------------------------------------

  Future<int> saveCategory({
    int? id,
    required String name,
    required int colorIndex,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) {
      throw const InventoryValidationException('اسم التصنيف مطلوب');
    }
    if (await _db.categoryNameExists(clean, excludeId: id)) {
      throw InventoryValidationException('التصنيف "$clean" موجود بالفعل');
    }
    final int result;
    if (id == null) {
      result = await _db.insertCategory(clean, colorIndex: colorIndex);
    } else {
      await _db.updateCategory(id, name: clean, colorIndex: colorIndex);
      result = id;
    }
    _changed();
    return result;
  }

  Future<void> deleteCategory(int id) async {
    await _db.deleteCategory(id);
    _changed();
  }

  Future<void> reorderCategories(List<int> orderedIds) async {
    await _db.reorderCategories(orderedIds);
    _changed();
  }

  Future<int> addSupplier(String name, {String? phone}) async {
    _require(AppPermission.purchasing, 'إدارة الموردين متاحة للمدير فقط');
    if (name.trim().isEmpty) {
      throw const InventoryValidationException('اسم المورد مطلوب');
    }
    final id = await _db.insertSupplier(name, phone: phone);
    _changed();
    return id;
  }

  /// إضافة/تعديل مورد — يرمي [InventoryValidationException] عند خطأ إدخال.
  Future<int> saveSupplier({
    int? id,
    required String name,
    String? phone,
    String? address,
  }) async {
    _require(AppPermission.purchasing, 'إدارة الموردين متاحة للمدير فقط');
    final clean = name.trim();
    if (clean.isEmpty) {
      throw const InventoryValidationException('اسم المورد مطلوب');
    }
    if (await _db.supplierNameExists(clean, excludeId: id)) {
      throw InventoryValidationException('المورد "$clean" موجود بالفعل');
    }
    final int result;
    if (id == null) {
      result = await _db.insertSupplier(clean, phone: phone, address: address);
    } else {
      await _db.updateSupplier(id, name: clean, phone: phone, address: address);
      result = id;
    }
    _changed();
    return result;
  }

  /// حذف مورد — مسموح فقط إن لم تكن له تشغيلات (وإلا يبقى للسجل).
  Future<bool> deleteSupplier(int id) async {
    _require(AppPermission.purchasing, 'إدارة الموردين متاحة للمدير فقط');
    final deleted = await _db.deleteSupplier(id);
    if (deleted) _changed();
    return deleted;
  }
}

final inventoryActionsProvider = Provider<InventoryActions>(
  (ref) => InventoryActions(ref),
);
