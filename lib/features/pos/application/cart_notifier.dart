import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/db_models.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/cart_hold.dart';
import '../domain/cart_item.dart';
import '../domain/discount.dart';
import '../domain/pos_product.dart';
import 'pos_providers.dart';

/// منطق سلة الكاشير (Riverpod 3 Notifier)
///
/// كل الدوال التي قد تفشل تُرجع `String?`:
///   null  = نجحت العملية
///   نص    = رسالة خطأ عربية جاهزة للعرض
class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() {
    // أي تغيير في المخزون (بيع، مرتجع، استلام، جرد، إيقاف صنف، استعادة نسخة)
    // ← تحديث بيانات الأصناف داخل السلة من قاعدة البيانات
    ref.listen<int>(stockRevisionProvider, (_, _) => _syncWithDatabase());
    return const CartState();
  }

  /// مزامنة لقطات الأصناف في السلة مع قاعدة البيانات:
  /// - تحديث السعر والرصيد وأقرب صلاحية
  /// - حذف الأصناف الموقوفة أو المحذوفة مع رسالة للكاشير
  /// آمنة مع التعديلات المتزامنة: تُطبَّق على الحالة الحالية بعد انتهاء القراءة.
  Future<void> _syncWithDatabase() async {
    if (state.isEmpty) return;
    final ids = {for (final i in state.items) i.product.id};
    final List<Map<String, Object?>> rows;
    try {
      rows = await ref.read(databaseHelperProvider).getProductsStock(ids);
    } catch (_) {
      return; // قاعدة البيانات قيد الصيانة (استعادة) — المزامنة التالية ستلحق
    }
    if (!ref.mounted) return;

    final fresh = <int, PosProduct>{
      for (final r in rows)
        if ((r['is_active'] as int? ?? 0) == 1)
          (r['id'] as num).toInt(): PosProduct.fromRow(r),
    };
    final removed = <String>[];
    final items = <CartItem>[];
    for (final item in state.items) {
      final p = fresh[item.product.id];
      if (p == null) {
        removed.add(item.product.name);
      } else if (item.bySubUnit && !p.canSellSubUnit) {
        // أُلغي البيع بالتجزئة من شاشة المخزون ← تحويل السطر لوحدات كاملة
        items.add(
          CartItem(
            product: p,
            quantity: math.max(1, item.quantity ~/ p.perUnit),
            discount: item.discount,
          ),
        );
      } else {
        items.add(item.copyWith(product: p));
      }
    }
    final stillSelected = items.any((i) => i.key == state.selectedKey);
    state = CartState(
      items: items,
      invoiceDiscount: items.isEmpty
          ? const Discount.none()
          : state.invoiceDiscount,
      selectedKey: stillSelected
          ? state.selectedKey
          : (items.isEmpty ? null : items.last.key),
    );
    if (removed.isNotEmpty) {
      ref
          .read(cartNoticeProvider.notifier)
          .show(
            'تم حذف ${removed.join('، ')} من السلة — الصنف موقوف أو غير موجود',
          );
    }
  }

  // ---------------------------------------------------------------------------
  //  الإضافة
  // ---------------------------------------------------------------------------

  String? addProduct(
    PosProduct product, {
    bool bySubUnit = false,
    int quantity = 1,
  }) {
    final useSub = bySubUnit && product.canSellSubUnit;

    if (product.isOutOfStock) {
      return 'الصنف "${product.name}" غير متوفر — لا توجد تشغيلات صالحة للبيع';
    }
    if (product.sellPricePiasters <= 0) {
      return 'الصنف "${product.name}" ليس له سعر بيع — حدّده من شاشة المخزون أولاً';
    }

    final key = CartItem.keyFor(product.id, bySubUnit: useSub);
    final existing = _find(key);
    final newQty = (existing?.quantity ?? 0) + quantity;

    final error = _checkStock(
      product,
      key: key,
      quantity: newQty,
      bySubUnit: useSub,
    );
    if (error != null) return error;

    final items = [...state.items];
    if (existing != null) {
      // تحديث بيانات الصنف أيضاً (قد يكون الرصيد تغيّر منذ الإضافة الأولى)
      items[items.indexOf(existing)] = existing.copyWith(
        product: product,
        quantity: newQty,
      );
    } else {
      items.add(
        CartItem(product: product, quantity: newQty, bySubUnit: useSub),
      );
    }
    state = state.copyWith(items: items, selectedKey: key);
    return null;
  }

  // ---------------------------------------------------------------------------
  //  تعديل البنود
  // ---------------------------------------------------------------------------

  String? setQuantity(String key, int quantity) {
    final item = _find(key);
    if (item == null) return null;
    if (quantity <= 0) {
      remove(key);
      return null;
    }
    final error = _checkStock(
      item.product,
      key: key,
      quantity: quantity,
      bySubUnit: item.bySubUnit,
    );
    if (error != null) return error;
    _replace(item, item.copyWith(quantity: quantity));
    return null;
  }

  String? increment(String key, [int delta = 1]) {
    final item = _find(key);
    if (item == null) return null;
    return setQuantity(key, item.quantity + delta);
  }

  /// التبديل بين البيع بالعلبة والبيع بالشريط مع تحويل الكمية
  String? toggleUnit(String key) {
    final item = _find(key);
    if (item == null || !item.product.canSellSubUnit) return null;

    final toSub = !item.bySubUnit;
    final per = item.product.perUnit;
    if (!toSub && item.quantity % per != 0) {
      // 3 شرائط لا تساوي عدداً صحيحاً من العلب — لا نغيّر الكمية بصمت
      return 'لا يمكن التحويل: ${item.quantity} ${item.unitLabel} لا تساوي عدداً صحيحاً من '
          '${item.product.unitName} (${item.product.unitName} = $per ${item.product.subUnitName})';
    }
    var newQty = toSub
        ? item.quantity * per
        : math.max(1, item.quantity ~/ per);
    final newKey = CartItem.keyFor(item.product.id, bySubUnit: toSub);

    // إن كان هناك سطر آخر بنفس الوحدة الجديدة — ندمج الكميات
    final other = _find(newKey);
    if (other != null) newQty += other.quantity;

    // التحقق: نستثني السطرين (القديم والمدمج) من المحجوز
    final reservedElsewhere = state.items
        .where(
          (i) =>
              i.product.id == item.product.id &&
              i.key != key &&
              i.key != newKey,
        )
        .fold<int>(0, (s, i) => s + i.subQuantity);
    final needed = toSub ? newQty : newQty * per;
    if (needed + reservedElsewhere > item.product.sellableQuantity) {
      return 'لا يمكن التحويل — المتاح من "${item.product.name}" '
          '${item.product.formatQuantity(item.product.sellableQuantity)} فقط';
    }

    final converted = CartItem(
      product: item.product,
      quantity: newQty,
      bySubUnit: toSub,
      discount: item.discount,
    );
    final items = <CartItem>[];
    for (final i in state.items) {
      if (i.key == key) {
        items.add(converted);
      } else if (i.key != newKey) {
        items.add(i);
      }
    }
    state = state.copyWith(items: items, selectedKey: newKey);
    return null;
  }

  void setItemDiscount(String key, Discount discount) {
    final item = _find(key);
    if (item == null) return;
    _replace(item, item.copyWith(discount: discount));
  }

  void setInvoiceDiscount(Discount discount) {
    state = state.copyWith(invoiceDiscount: discount);
  }

  void remove(String key) {
    final index = state.items.indexWhere((i) => i.key == key);
    if (index < 0) return;
    final items = [...state.items]..removeAt(index);
    // تحديد البند المجاور تلقائياً
    final nextKey = items.isEmpty
        ? null
        : items[math.min(index, items.length - 1)].key;
    state = CartState(
      items: items,
      invoiceDiscount: items.isEmpty
          ? const Discount.none()
          : state.invoiceDiscount,
      selectedKey: nextKey,
    );
  }

  void clear() => state = const CartState();

  // ---------------------------------------------------------------------------
  //  التحديد (للتحكم بلوحة المفاتيح)
  // ---------------------------------------------------------------------------

  void select(String key) => state = state.copyWith(selectedKey: key);

  void moveSelection(int delta) {
    if (state.items.isEmpty) return;
    final current = state.items.indexWhere((i) => i.key == state.selectedKey);
    final next = current < 0
        ? 0
        : (current + delta).clamp(0, state.items.length - 1).toInt();
    state = state.copyWith(selectedKey: state.items[next].key);
  }

  String? incrementSelected(int delta) {
    final key = state.selectedKey;
    return key == null ? null : increment(key, delta);
  }

  void removeSelected() {
    final key = state.selectedKey;
    if (key != null) remove(key);
  }

  // ---------------------------------------------------------------------------
  //  إتمام البيع
  // ---------------------------------------------------------------------------

  /// يحفظ الفاتورة في SQLite (Transaction + FEFO) ثم يفرغ السلة.
  /// يرمي [CheckoutException] أو [InsufficientStockException] عند الفشل
  /// وتبقى السلة كما هي حتى يعدّلها الكاشير.
  Future<CompletedSale> checkout({
    required PaymentMethod paymentMethod,
    required int paidPiasters,
    String? customerName,
    int? customerId,
    bool onCredit = false,
  }) async {
    final snapshot = state;
    if (snapshot.isEmpty) {
      throw const CheckoutException('السلة فارغة — أضف صنفاً واحداً على الأقل');
    }

    final settings = await ref.read(settingsProvider.future);
    final result = await ref
        .read(databaseHelperProvider)
        .checkout(
          lines: [for (final i in snapshot.items) i.toCheckoutLine()],
          invoiceDiscountPiasters: snapshot.invoiceDiscountPiasters,
          paidPiasters: paidPiasters,
          paymentMethod: paymentMethod,
          customerName: customerName,
          customerId: customerId,
          onCredit: onCredit,
          enforceCreditLimit: (settings['enforce_credit_limit'] ?? '1') == '1',
          // يُعاد التحقق داخل الـ Transaction (الواجهة قد تكون قديمة)
          requireOpenShift: (settings['require_open_shift'] ?? '1') == '1',
        );

    state = const CartState();
    ref
        .read(stockRevisionProvider.notifier)
        .bump(); // تحديث الأرصدة في كل الشاشات
    ref.invalidate(todaySummaryProvider); // تحديث مبيعات اليوم في الشريط العلوي

    return CompletedSale(result: result, items: snapshot.items);
  }

  // ---------------------------------------------------------------------------
  //  تعليق الفاتورة واستكمالها
  // ---------------------------------------------------------------------------

  /// يحفظ السلة الحالية كفاتورة معلّقة ثم يفرغها.
  Future<void> holdCart({required String label, String? customerName}) async {
    final snapshot = state;
    if (snapshot.isEmpty) {
      throw StateError('السلة فارغة — أضف صنفاً واحداً على الأقل');
    }
    await ref
        .read(databaseHelperProvider)
        .holdCart(
          label: label,
          customerName: customerName,
          itemsJson: encodeCartItems(snapshot.items),
          totalPiasters: snapshot.totalPiasters,
          itemCount: snapshot.linesCount,
        );
    state = const CartState();
    ref.read(heldCartsRevisionProvider.notifier).bump();
  }

  /// يستكمل فاتورة معلّقة: يعيد تحميل الأصناف الحية من القاعدة ثم يحذف التعليق.
  /// يُرجع ملاحظات عربية لما تغيّر (أصناف حُذفت أو كميات عُدّلت) — فارغة إن كان
  /// كل شيء كما هو.
  Future<List<String>> resumeHeldCart(HeldCart cart) async {
    final lines = cart.lines;
    final db = ref.read(databaseHelperProvider);
    final notices = <String>[];

    if (lines.isEmpty) {
      await db.deleteHeldCart(cart.id);
      ref.read(heldCartsRevisionProvider.notifier).bump();
      return const ['الفاتورة المعلّقة تالفة — تم حذفها'];
    }

    final rows = await db.getProductsStock({
      for (final l in lines) l.productId,
    });
    final fresh = <int, PosProduct>{};
    for (final r in rows) {
      // الصنف الموقوف لا يعود للسلة — نفس منطق المزامنة
      if ((r['is_active'] as int? ?? 0) != 1) continue;
      fresh[(r['id'] as num).toInt()] = PosProduct.fromRow(r);
    }

    final merged = <String, CartItem>{};
    for (final line in lines) {
      final p = fresh[line.productId];
      if (p == null) {
        notices.add('صنف محذوف أو موقوف أُسقط من الفاتورة');
        continue;
      }
      if (p.sellPricePiasters <= 0) {
        notices.add(
          '"${p.name}" ليس له سعر بيع — حُدد السعر قبل إتمام الفاتورة',
        );
        continue;
      }

      final bySub = line.bySubUnit && p.canSellSubUnit;
      var quantity = line.quantity <= 0 ? 1 : line.quantity;

      // الكمية المطلوبة بالوحدة الصغرى لا تتجاوز المتاح الآن
      int needed() => bySub ? quantity : quantity * p.perUnit;
      if (needed() > p.sellableQuantity) {
        if (p.sellableQuantity <= 0) {
          notices.add('"${p.name}" نفد من المخزون — أُسقط من الفاتورة');
          continue;
        }
        final int units = bySub
            ? p.sellableQuantity
            : math.max<int>(1, p.sellableQuantity ~/ p.perUnit);
        quantity = units;
        notices.add(
          '"${p.name}" رصيده تغيّر — عُدّلت الكمية إلى '
          '${p.formatQuantity(needed())}',
        );
      }

      final key = CartItem.keyFor(p.id, bySubUnit: bySub);
      final existing = merged[key];
      final item = CartItem(
        product: p,
        quantity: (existing?.quantity ?? 0) + quantity,
        bySubUnit: bySub,
        discount: line.discount,
      );
      merged[key] = item;
    }

    await db.deleteHeldCart(cart.id);
    ref.read(heldCartsRevisionProvider.notifier).bump();

    if (merged.isEmpty) {
      notices.add('لم يتبقَّ صنف صالح في الفاتورة المعلّقة — أُفرغت السلة');
      state = const CartState();
      return notices;
    }

    final items = merged.values.toList(growable: false);
    state = CartState(items: items, selectedKey: items.last.key);
    return notices;
  }

  // ---------------------------------------------------------------------------
  //  أدوات داخلية
  // ---------------------------------------------------------------------------

  CartItem? _find(String key) {
    for (final i in state.items) {
      if (i.key == key) return i;
    }
    return null;
  }

  void _replace(CartItem oldItem, CartItem newItem) {
    final items = [...state.items];
    final index = items.indexOf(oldItem);
    if (index < 0) return;
    items[index] = newItem;
    state = state.copyWith(items: items, selectedKey: newItem.key);
  }

  /// التحقق من أن الكمية المطلوبة (مع باقي أسطر نفس الصنف) لا تتجاوز الرصيد الصالح
  String? _checkStock(
    PosProduct product, {
    required String key,
    required int quantity,
    required bool bySubUnit,
  }) {
    final requested = bySubUnit ? quantity : quantity * product.perUnit;
    final reserved = state.reservedSubQuantity(product.id, excludingKey: key);
    final available = product.sellableQuantity - reserved;
    if (requested > available) {
      return available <= 0
          ? 'تمت إضافة كل الرصيد المتاح من "${product.name}" للسلة بالفعل'
          : 'المتاح من "${product.name}" هو ${product.formatQuantity(available)} فقط';
    }
    return null;
  }
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(
  CartNotifier.new,
);

/// رسائل المزامنة التلقائية للسلة (تعرضها شاشة الكاشير كـ SnackBar)
class CartNoticeNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void show(String message) => state = message;
  void clear() => state = null;
}

final cartNoticeProvider = NotifierProvider<CartNoticeNotifier, String?>(
  CartNoticeNotifier.new,
);
