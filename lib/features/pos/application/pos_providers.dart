import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../domain/cart_hold.dart';
import '../domain/pos_product.dart';

/// نص البحث الحالي في شاشة الكاشير
class PosSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value.trim();
  void clear() => state = '';
}

final posSearchQueryProvider = NotifierProvider<PosSearchQueryNotifier, String>(
  PosSearchQueryNotifier.new,
);

/// فلتر التصنيف (null = كل التصنيفات)
class PosCategoryFilterNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? categoryId) => state = categoryId;
}

final posCategoryFilterProvider =
    NotifierProvider<PosCategoryFilterNotifier, int?>(
      PosCategoryFilterNotifier.new,
    );

/// تصنيف مختصر لشريط الفلاتر
typedef PosCategory = ({int id, String name, int colorIndex});

final posCategoriesProvider = FutureProvider<List<PosCategory>>((ref) async {
  ref.watch(stockRevisionProvider); // يتحدث عند تعديل التصنيفات من شاشة المخزون
  final rows = await ref.watch(databaseHelperProvider).getCategories();
  return [
    for (final r in rows)
      (
        id: (r['id'] as num).toInt(),
        name: r['name'] as String,
        colorIndex: (r['color'] as num?)?.toInt() ?? 0,
      ),
  ];
});

/// نتائج البحث — تُعاد تلقائياً عند تغيير النص أو التصنيف أو المخزون
final posSearchResultsProvider = FutureProvider<List<PosProduct>>((ref) async {
  ref.watch(stockRevisionProvider);
  final query = ref.watch(posSearchQueryProvider);
  final categoryId = ref.watch(posCategoryFilterProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .searchProducts(query, categoryId: categoryId);
  return rows.map(PosProduct.fromRow).toList(growable: false);
});

/// متحكم نص البحث — مشترك ليتمكن اختصار Esc من مسح الحقل من أي مكان
final posSearchControllerProvider = Provider<TextEditingController>((ref) {
  final controller = TextEditingController();
  ref.onDispose(controller.dispose);
  return controller;
});

/// FocusNode مشترك لحقل البحث — لإعادة التركيز إليه بعد أي إجراء
/// (ضروري لعمل قارئ الباركود دون الحاجة للنقر على الحقل)
final posSearchFocusProvider = Provider<FocusNode>((ref) {
  final node = FocusNode(debugLabel: 'pos-search');
  ref.onDispose(node.dispose);
  return node;
});

/// إشارة تغيير الفواتير المعلّقة (تُطلق بعد التعليق أو الاستكمال أو الحذف).
class HeldCartsRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final heldCartsRevisionProvider =
    NotifierProvider<HeldCartsRevisionNotifier, int>(
      HeldCartsRevisionNotifier.new,
    );

/// الفواتير المعلّقة — الأحدث أولًا.
final heldCartsProvider = FutureProvider<List<HeldCart>>((ref) async {
  ref.watch(heldCartsRevisionProvider);
  final rows = await ref.watch(databaseHelperProvider).getHeldCarts();
  return rows.map(HeldCart.fromRow).toList(growable: false);
});
