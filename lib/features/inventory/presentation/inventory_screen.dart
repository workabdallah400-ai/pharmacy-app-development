import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../users/application/users_providers.dart';
import '../../users/domain/user_models.dart';
import '../application/inventory_providers.dart';
import 'inventory_ui_actions.dart';
import 'widgets/inventory_stats_bar.dart';
import 'widgets/inventory_table.dart';
import 'widgets/inventory_toolbar.dart';
import 'widgets/product_details_panel.dart';

/// شاشة إدارة المخزون
///
/// التخطيط (RTL): الإحصائيات ← شريط الأدوات ← الجدول (يمين) + لوحة التفاصيل (يسار)
///
/// اختصارات لوحة المفاتيح:
///   Ctrl+N   صنف جديد
///   Ctrl+R   استلام بضاعة (للصنف المحدد إن وُجد)
///   Ctrl+E   تعديل الصنف المحدد
///   Ctrl+F   البحث
///   Esc      إغلاق لوحة التفاصيل
class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  static const double _panelWidth = 460;

  Map<ShortcutActivator, VoidCallback> _shortcuts(
    BuildContext context,
    WidgetRef ref,
  ) {
    final auth = ref.read(authProvider);
    return {
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
          openAddProduct(context, ref),
      const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
          openReceive(
            context,
            ref,
            product: ref.read(selectedProductProvider).value,
          ),
      const SingleActivator(LogicalKeyboardKey.keyE, control: true): () {
        final p = ref.read(selectedProductProvider).value;
        if (p != null) openEditProduct(context, ref, p);
      },
      const SingleActivator(LogicalKeyboardKey.f3): () {
        final p = ref.read(selectedProductProvider).value;
        if (p != null) openQuickBarcode(context, ref, p);
      },
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
          ref.read(inventorySearchFocusProvider).requestFocus(),
      if (auth.can(AppPermission.pricing))
        const SingleActivator(
          LogicalKeyboardKey.keyP,
          control: true,
          shift: true,
        ): () =>
            openPricing(context),
      if (auth.can(AppPermission.stocktake))
        const SingleActivator(
          LogicalKeyboardKey.keyJ,
          control: true,
          shift: true,
        ): () =>
            openStocktake(context),
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          ref.read(selectedProductIdProvider.notifier).clear(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasSelection = ref.watch(selectedProductIdProvider) != null;

    return CallbackShortcuts(
      bindings: _shortcuts(context, ref),
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const InventoryStatsBar(),
              const SizedBox(height: 14),
              const InventoryToolbar(),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: InventoryTable()),
                    // لوحة التفاصيل تنزلق عند تحديد صنف
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: hasSelection ? _panelWidth + 14 : 0,
                      child: hasSelection
                          ? const Padding(
                              padding: EdgeInsetsDirectional.only(start: 14),
                              child: ClipRect(
                                child: OverflowBox(
                                  alignment: AlignmentDirectional.centerEnd,
                                  minWidth: _panelWidth,
                                  maxWidth: _panelWidth,
                                  child: ProductDetailsPanel(),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
