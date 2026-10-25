import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../application/cart_notifier.dart';
import '../application/pos_providers.dart';
import 'pos_actions.dart';
import 'widgets/cart_panel.dart';
import 'widgets/category_filter_bar.dart';
import 'widgets/held_carts_dialog.dart';
import 'widgets/pos_search_bar.dart';
import 'widgets/product_grid.dart';

/// شاشة نقطة البيع (الكاشير)
///
/// التخطيط (RTL): الأصناف على اليمين — الفاتورة على اليسار
///
/// اختصارات لوحة المفاتيح:
///   F6            التركيز على البحث
///   F7            خصم على الصنف المحدد
///   F8            خصم على الفاتورة
///   F12 / Ctrl+Enter  إتمام البيع
///   Esc           مسح البحث
///   Alt+↑ / Alt+↓ التنقل بين أصناف السلة
///   Num+ / Num−   زيادة / إنقاص كمية الصنف المحدد
///   Shift+Delete  حذف الصنف المحدد
///   Ctrl+Delete   تفريغ السلة
///   Ctrl+H        تعليق الفاتورة الحالية
///   Ctrl+Shift+H  الفواتير المعلّقة
class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  @override
  void initState() {
    super.initState();
    focusPosSearch(ref);
  }

  void _clearSearch() {
    ref.read(posSearchControllerProvider).clear();
    ref.read(posSearchQueryProvider.notifier).clear();
    focusPosSearch(ref);
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() {
    final cart = ref.read(cartProvider.notifier);
    return {
      const SingleActivator(LogicalKeyboardKey.f6): () => focusPosSearch(ref),
      const SingleActivator(LogicalKeyboardKey.f7): () =>
          editSelectedItemDiscount(context, ref),
      const SingleActivator(LogicalKeyboardKey.f8): () =>
          editInvoiceDiscount(context, ref),
      const SingleActivator(LogicalKeyboardKey.f12): () =>
          runCheckout(context, ref),
      const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
          runCheckout(context, ref),
      const SingleActivator(LogicalKeyboardKey.escape): _clearSearch,
      const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
          cart.moveSelection(-1),
      const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
          cart.moveSelection(1),
      const SingleActivator(LogicalKeyboardKey.numpadAdd): () =>
          reportCartResult(context, cart.incrementSelected(1)),
      const SingleActivator(LogicalKeyboardKey.numpadSubtract): () =>
          reportCartResult(context, cart.incrementSelected(-1)),
      const SingleActivator(LogicalKeyboardKey.delete, shift: true):
          cart.removeSelected,
      const SingleActivator(LogicalKeyboardKey.delete, control: true): () =>
          confirmClearCart(context, ref),
      const SingleActivator(LogicalKeyboardKey.keyH, control: true): () =>
          showHoldCartDialog(context, ref),
      const SingleActivator(
        LogicalKeyboardKey.keyH,
        control: true,
        shift: true,
      ): () =>
          showHeldCartsDialog(context, ref),
    };
  }

  @override
  Widget build(BuildContext context) {
    // عند العودة لشاشة الكاشير (F1) نعيد التركيز للبحث فوراً
    ref.listen<AppSection>(navigationProvider, (prev, next) {
      if (next == AppSection.pos && prev != AppSection.pos) focusPosSearch(ref);
    });

    // رسائل مزامنة السلة (مثلاً: صنف أُوقف من شاشة المخزون أثناء وجوده في السلة)
    ref.listen<String?>(cartNoticeProvider, (_, message) {
      if (message == null) return;
      showAppSnack(
        context,
        message,
        kind: SnackKind.warning,
        duration: const Duration(seconds: 5),
      );
      ref.read(cartNoticeProvider.notifier).clear();
    });

    return CallbackShortcuts(
      bindings: _shortcuts(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cartWidth = constraints.maxWidth >= 1250 ? 470.0 : 410.0;

          return Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---------------- الأصناف (يمين) ----------------
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PosSearchBar(),
                      SizedBox(height: 12),
                      CategoryFilterBar(),
                      SizedBox(height: 12),
                      Expanded(child: ProductGrid()),
                      _ShortcutsHint(),
                    ],
                  ),
                ),
                const SizedBox(width: 16),

                // ---------------- الفاتورة (يسار) ----------------
                SizedBox(width: cartWidth, child: const CartPanel()),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// شريط تلميحات الاختصارات أسفل الشبكة
class _ShortcutsHint extends StatelessWidget {
  const _ShortcutsHint();

  static const _items = [
    ('F6', 'بحث'),
    ('Enter', 'إضافة / باركود'),
    ('F7', 'خصم صنف'),
    ('F8', 'خصم الفاتورة'),
    ('F12', 'إتمام البيع'),
    ('Alt+↑↓', 'تنقل بالسلة'),
    ('Num ±', 'الكمية'),
    ('Shift+Del', 'حذف صنف'),
    ('Ctrl+H', 'تعليق الفاتورة'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.sidebar,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final (key, label) in _items)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    key,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
