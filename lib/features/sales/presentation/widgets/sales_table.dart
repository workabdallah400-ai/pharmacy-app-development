import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/sales_dao.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/sales_providers.dart';
import '../../domain/sales_models.dart';
import '../../printing/receipt_printer.dart';
import '../sales_ui_actions.dart';
import 'sales_badges.dart';

/// جدول الفواتير
class SalesTable extends ConsumerWidget {
  const SalesTable({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(salesListProvider);
    final selectedId = ref.watch(selectedSaleIdProvider);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, c) {
          final compact = c.maxWidth < 820;
          return Column(
            children: [
              _Header(compact: compact),
              const Divider(),
              Expanded(
                child: list.when(
                  skipLoadingOnReload: true,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Text(
                      'تعذر تحميل الفواتير: $e',
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
                  data: (items) => items.isEmpty
                      ? const _Empty()
                      : ListView.builder(
                          itemCount: items.length,
                          itemExtent: 58,
                          itemBuilder: (_, i) => _Row(
                            sale: items[i],
                            compact: compact,
                            selected: items[i].id == selectedId,
                            striped: i.isOdd,
                          ),
                        ),
                ),
              ),
              const Divider(),
              _Footer(count: list.value?.length),
            ],
          );
        },
      ),
    );
  }
}

abstract final class _C {
  static const number = 4;
  static const date = 4;
  static const customer = 3;
  static const items = 2;
  static const payment = 2;
  static const total = 3;
  static const returned = 3;
  static const state = 3;
}

class _Header extends StatelessWidget {
  const _Header({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Widget h(String t, int flex) => Expanded(
      flex: flex,
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
    return Container(
      color: AppColors.surfaceAlt,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          h('رقم الفاتورة', _C.number),
          h('التاريخ والوقت', _C.date),
          if (!compact) h('العميل', _C.customer),
          if (!compact) h('الأصناف', _C.items),
          h('الدفع', _C.payment),
          h('الإجمالي', _C.total),
          if (!compact) h('المرتجع', _C.returned),
          h('الحالة', _C.state),
        ],
      ),
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({
    required this.sale,
    required this.compact,
    required this.selected,
    required this.striped,
  });

  final SaleSummary sale;
  final bool compact;
  final bool selected;
  final bool striped;

  static final _fmt = DateFormat('d MMM — hh:mm a', 'ar_EG');

  Future<void> _menu(BuildContext context, WidgetRef ref, Offset pos) async {
    ref.read(selectedSaleIdProvider.notifier).select(sale.id);
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: [
        const PopupMenuItem(
          value: 'print',
          child: ListTile(
            leading: Icon(Icons.print_outlined),
            title: Text('إعادة طباعة'),
            dense: true,
          ),
        ),
        PopupMenuItem(
          value: 'return',
          enabled: sale.state != SaleState.returned,
          child: const ListTile(
            leading: Icon(Icons.assignment_return_outlined),
            title: Text('مرتجع'),
            dense: true,
          ),
        ),
      ],
    );
    if (!context.mounted) return;
    if (action == 'print') {
      await printSaleReceipt(context, sale.id);
    } else if (action == 'return') {
      if (!context.mounted) return;
      await openReturnForSale(context, ref, sale.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bg = selected
        ? AppColors.primarySoft
        : striped
        ? AppColors.background.withValues(alpha: 0.35)
        : Colors.transparent;

    return GestureDetector(
      onSecondaryTapDown: (d) => _menu(context, ref, d.globalPosition),
      child: Material(
        color: bg,
        child: InkWell(
          onTap: () =>
              ref.read(selectedSaleIdProvider.notifier).select(sale.id),
          onDoubleTap: () => printSaleReceipt(context, sale.id),
          hoverColor: AppColors.surfaceHover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: selected ? AppColors.primary : Colors.transparent,
                  width: 3,
                ),
                bottom: const BorderSide(
                  color: AppColors.borderSoft,
                  width: 0.6,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: _C.number,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DocNumber(sale.invoiceNumber),
                  ),
                ),
                Expanded(
                  flex: _C.date,
                  child: Text(
                    Fmt.digits(_fmt.format(sale.createdAt)),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                if (!compact)
                  Expanded(
                    flex: _C.customer,
                    child: Text(
                      sale.customerName ?? '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sale.customerName == null
                            ? AppColors.textMuted
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                if (!compact)
                  Expanded(
                    flex: _C.items,
                    child: Text(
                      '${Fmt.number(sale.productsCount)} صنف',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                Expanded(
                  flex: _C.payment,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: PaymentBadge(sale.paymentMethod),
                  ),
                ),
                Expanded(
                  flex: _C.total,
                  child: Text(
                    Fmt.egp(sale.totalPiasters),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (!compact)
                  Expanded(
                    flex: _C.returned,
                    child: Text(
                      sale.returnedPiasters > 0
                          ? '− ${Fmt.egp(sale.returnedPiasters)}'
                          : '—',
                      style: TextStyle(
                        color: sale.returnedPiasters > 0
                            ? AppColors.danger
                            : AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Expanded(
                  flex: _C.state,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SaleStateBadge(sale.state),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 56,
            color: AppColors.textMuted,
          ),
          SizedBox(height: 12),
          Text(
            'لا توجد فواتير في هذه الفترة',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 4),
          Text(
            'غيّر الفترة أو امسح باركود إيصال للبحث في كل التواريخ',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.count});
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Text(
            count == null
                ? '...'
                : count! >= maxSalesRows
                ? 'أحدث ${Fmt.number(maxSalesRows)} فاتورة — ضيّق الفترة لعرض الأقدم'
                : '${Fmt.number(count!)} فاتورة',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          const Text(
            'نقرة: التفاصيل • نقرتان: إعادة طباعة • زر الفأرة الأيمن: المزيد',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
