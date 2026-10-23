import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../application/sales_providers.dart';
import '../printing/receipt_printer.dart';
import 'sales_ui_actions.dart';
import 'widgets/sale_details_panel.dart';
import 'widgets/sales_summary_bar.dart';
import 'widgets/sales_table.dart';
import 'widgets/sales_toolbar.dart';

/// شاشة المبيعات والفواتير والمرتجعات
///
/// اختصارات لوحة المفاتيح:
///   Ctrl+F   البحث (أو امسح باركود الإيصال ثم Enter)
///   Ctrl+P   إعادة طباعة الفاتورة المحددة
///   Ctrl+R   مرتجع من الفاتورة المحددة
///   Esc      إغلاق لوحة التفاصيل
class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key});

  static const double _panelWidth = 480;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(selectedSaleIdProvider);

    ref.listen<AppSection>(navigationProvider, (prev, next) {
      if (next == AppSection.sales && prev != AppSection.sales) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => ref.read(salesSearchFocusProvider).requestFocus(),
        );
      }
    });

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            ref.read(salesSearchFocusProvider).requestFocus(),
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): () {
          final id = ref.read(selectedSaleIdProvider);
          if (id != null) printSaleReceipt(context, id);
        },
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): () {
          final id = ref.read(selectedSaleIdProvider);
          if (id != null) openReturnForSale(context, ref, id);
        },
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            ref.read(selectedSaleIdProvider.notifier).clear(),
      },
      child: FocusScope(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SalesSummaryBar(),
              const SizedBox(height: 14),
              const SalesToolbar(),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: SalesTable()),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: selectedId != null ? _panelWidth + 14 : 0,
                      child: selectedId == null
                          ? null
                          : Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 14,
                              ),
                              child: ClipRect(
                                child: OverflowBox(
                                  alignment: AlignmentDirectional.centerEnd,
                                  minWidth: _panelWidth,
                                  maxWidth: _panelWidth,
                                  child: SaleDetailsPanel(
                                    key: ValueKey(selectedId),
                                    saleId: selectedId,
                                  ),
                                ),
                              ),
                            ),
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
