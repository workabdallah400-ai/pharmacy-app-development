import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/inventory_models.dart';
import '../domain/supplier_models.dart';

/// ترتيب جدول المخزون
enum InventorySort {
  name('الاسم'),
  stockAsc('الرصيد (الأقل أولاً)'),
  expiryAsc('الصلاحية (الأقرب أولاً)'),
  priceDesc('السعر (الأعلى أولاً)');

  const InventorySort(this.label);
  final String label;
}

/// حالة فلاتر شاشة المخزون
class InventoryQuery {
  const InventoryQuery({
    this.search = '',
    this.filter = InventoryFilter.all,
    this.categoryId,
    this.showInactive = false,
    this.sort = InventorySort.name,
  });

  final String search;
  final InventoryFilter filter;
  final int? categoryId;
  final bool showInactive;
  final InventorySort sort;

  bool get hasActiveFilters =>
      search.isNotEmpty ||
      filter != InventoryFilter.all ||
      categoryId != null ||
      showInactive;

  InventoryQuery copyWith({
    String? search,
    InventoryFilter? filter,
    int? categoryId,
    bool clearCategory = false,
    bool? showInactive,
    InventorySort? sort,
  }) {
    return InventoryQuery(
      search: search ?? this.search,
      filter: filter ?? this.filter,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      showInactive: showInactive ?? this.showInactive,
      sort: sort ?? this.sort,
    );
  }
}

class InventoryQueryNotifier extends Notifier<InventoryQuery> {
  @override
  InventoryQuery build() => const InventoryQuery();

  void setSearch(String v) => state = state.copyWith(search: v.trim());
  void setFilter(InventoryFilter f) => state = state.copyWith(filter: f);
  void setCategory(int? id) => state = id == null
      ? state.copyWith(clearCategory: true)
      : state.copyWith(categoryId: id);
  void toggleInactive() =>
      state = state.copyWith(showInactive: !state.showInactive);
  void setSort(InventorySort s) => state = state.copyWith(sort: s);
  void reset() => state = InventoryQuery(sort: state.sort);
}

final inventoryQueryProvider =
    NotifierProvider<InventoryQueryNotifier, InventoryQuery>(
      InventoryQueryNotifier.new,
    );

/// عدد أيام التنبيه قبل الانتهاء (من الإعدادات — الافتراضي 90)
final nearExpiryDaysProvider = Provider<int>((ref) {
  final settings = ref.watch(settingsProvider).value;
  return int.tryParse(settings?['near_expiry_days'] ?? '') ?? 90;
});

/// قائمة الأصناف بعد الفلترة والترتيب
final inventoryListProvider = FutureProvider<List<InventoryItem>>((ref) async {
  ref.watch(stockRevisionProvider);
  final q = ref.watch(inventoryQueryProvider);
  final nearDays = ref.watch(nearExpiryDaysProvider);

  final rows = await ref
      .watch(databaseHelperProvider)
      .getInventory(
        filter: q.filter,
        search: q.search,
        categoryId: q.categoryId,
        includeInactive: q.showInactive,
        nearExpiryDays: nearDays,
      );
  final items = rows.map(InventoryItem.fromRow).toList();

  switch (q.sort) {
    case InventorySort.name:
      break; // مرتبة من SQL
    case InventorySort.stockAsc:
      items.sort((a, b) => a.sellableQuantity.compareTo(b.sellableQuantity));
    case InventorySort.expiryAsc:
      items.sort((a, b) {
        if (a.nearestExpiry == null) return b.nearestExpiry == null ? 0 : 1;
        if (b.nearestExpiry == null) return -1;
        return a.nearestExpiry!.compareTo(b.nearestExpiry!);
      });
    case InventorySort.priceDesc:
      items.sort((a, b) => b.sellPricePiasters.compareTo(a.sellPricePiasters));
  }
  return items;
});

/// إحصائيات أعلى الشاشة
final inventoryStatsProvider = FutureProvider<InventoryStats>((ref) {
  ref.watch(stockRevisionProvider);
  final nearDays = ref.watch(nearExpiryDaysProvider);
  return ref
      .watch(databaseHelperProvider)
      .inventoryStats(nearExpiryDays: nearDays);
});

/// القوائم المرجعية (تصنيفات + وحدات + موردين)
final inventoryLookupsProvider = FutureProvider<InventoryLookups>((ref) async {
  ref.watch(stockRevisionProvider);
  final db = ref.watch(databaseHelperProvider);
  final results = await Future.wait([
    db.getCategoriesWithCounts(),
    db.getUnits(),
    db.getSuppliers(),
  ]);
  return InventoryLookups(
    categories: results[0].map(CategoryInfo.fromRow).toList(),
    units: results[1].map(LookupItem.fromRow).toList(),
    suppliers: results[2].map(LookupItem.fromRow).toList(),
  );
});

/// أسماء الأصناف الحالية — لمنع التكرار عند استيراد دليل الأدوية.
final allProductNamesProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(stockRevisionProvider);
  return ref.watch(databaseHelperProvider).getAllProductNames();
});

/// الموردون مع إحصائيات التوريد — [search] بحث بالاسم أو الهاتف
final suppliersProvider = FutureProvider.autoDispose
    .family<List<SupplierInfo>, String>((ref, search) async {
      ref.watch(stockRevisionProvider);
      final rows = await ref
          .watch(databaseHelperProvider)
          .getSuppliersWithStats(search: search);
      return rows.map(SupplierInfo.fromRow).toList();
    });

/// سجل توريدات مورد واحد (آخر 50 تشغيلة)
final supplierDeliveriesProvider = FutureProvider.autoDispose
    .family<List<SupplierDelivery>, int>((ref, supplierId) async {
      ref.watch(stockRevisionProvider);
      final rows = await ref
          .watch(databaseHelperProvider)
          .getSupplierDeliveries(supplierId);
      return rows.map(SupplierDelivery.fromRow).toList();
    });

/// الصنف المحدد في الجدول (يفتح لوحة التفاصيل)
class SelectedProductNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? id) => state = id;
  void clear() => state = null;
}

final selectedProductIdProvider =
    NotifierProvider<SelectedProductNotifier, int?>(
      SelectedProductNotifier.new,
    );

/// بيانات الصنف المحدد (محدثة دائماً من قاعدة البيانات)
final selectedProductProvider = FutureProvider<InventoryItem?>((ref) async {
  ref.watch(stockRevisionProvider);
  final id = ref.watch(selectedProductIdProvider);
  if (id == null) return null;
  final row = await ref.watch(databaseHelperProvider).getProductStock(id);
  return row == null ? null : InventoryItem.fromRow(row);
});

/// تشغيلات صنف بترتيب FEFO (مع التشغيلات الفارغة اختيارياً)
final productBatchesProvider = FutureProvider.autoDispose
    .family<List<BatchInfo>, ({int productId, bool includeEmpty})>((
      ref,
      args,
    ) async {
      ref.watch(stockRevisionProvider);
      final rows = await ref
          .watch(databaseHelperProvider)
          .getBatchesForProduct(
            args.productId,
            includeEmpty: args.includeEmpty,
          );
      return rows.map(BatchInfo.fromRow).toList();
    });

/// سجل حركات صنف
final productMovementsProvider = FutureProvider.autoDispose
    .family<List<StockMovement>, int>((ref, productId) async {
      ref.watch(stockRevisionProvider);
      final rows = await ref
          .watch(databaseHelperProvider)
          .getMovements(productId);
      return rows.map(StockMovement.fromRow).toList();
    });

/// FocusNode لحقل بحث المخزون (اختصار Ctrl+F)
final inventorySearchFocusProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'inventory-search');
  ref.onDispose(node.dispose);
  return node;
});
