import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/sales_providers.dart';
import '../../domain/sales_models.dart';
import '../../printing/receipt_printer.dart';
import '../sales_ui_actions.dart';
import 'sales_badges.dart';

/// لوحة تفاصيل الفاتورة المحددة
class SaleDetailsPanel extends ConsumerWidget {
  const SaleDetailsPanel({super.key, required this.saleId});
  final int saleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(saleDetailsProvider(saleId));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: details.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
        data: (sale) => sale == null
            ? const Center(child: Text('الفاتورة غير موجودة'))
            : DefaultTabController(
                length: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(sale: sale),
                    const Divider(),
                    TabBar(
                      indicatorColor: AppColors.primary,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: AppColors.textSecondary,
                      labelStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                      ),
                      tabs: [
                        Tab(
                          text:
                              'الأصناف (${Fmt.number(sale.receiptLines.length)})',
                        ),
                        Tab(
                          text:
                              'المرتجعات (${Fmt.number(sale.returns.length)})',
                        ),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _ItemsTab(sale: sale),
                          _ReturnsTab(sale: sale),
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

// =============================================================================

class _Header extends ConsumerWidget {
  const _Header({required this.sale});
  final SaleDetails sale;

  static final _fmt = DateFormat('EEEE d MMMM y — hh:mm a', 'ar_EG');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = ref.watch(returnWindowDaysProvider);
    final outOfWindow = sale.daysSinceSale > window;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DocNumber(
                sale.invoiceNumber,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              SaleStateBadge(sale.state),
              const Spacer(),
              IconButton(
                tooltip: 'إغلاق (Esc)',
                onPressed: ref.read(selectedSaleIdProvider.notifier).clear,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            Fmt.digits(_fmt.format(sale.createdAt)),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PaymentBadge(sale.paymentMethod),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 15,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    sale.customerName ?? 'عميل نقدي',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
              ),
              Text(
                sale.daysSinceSale == 0
                    ? 'اليوم'
                    : 'منذ ${Fmt.number(sale.daysSinceSale)} يوم',
                style: TextStyle(
                  fontSize: 12.5,
                  color: outOfWindow
                      ? AppColors.warning
                      : AppColors.textSecondary,
                  fontWeight: outOfWindow ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
          if (outOfWindow && sale.canReturn) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'تجاوزت مهلة الاسترجاع (${Fmt.number(window)} يوم) — المرتجع يحتاج استثناء',
                style: const TextStyle(fontSize: 12, color: AppColors.warning),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => printSaleReceipt(context, sale.id),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text('إعادة طباعة (Ctrl+P)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: sale.canReturn
                      ? () => openReturnForSale(context, ref, sale.id)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.warning,
                    foregroundColor: AppColors.background,
                  ),
                  icon: const Icon(Icons.assignment_return_outlined, size: 18),
                  label: Text(
                    sale.canReturn ? 'مرتجع (Ctrl+R)' : 'مرتجعة بالكامل',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================

class _ItemsTab extends StatelessWidget {
  const _ItemsTab({required this.sale});
  final SaleDetails sale;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final l in sale.lines) _LineCard(line: l),
        const SizedBox(height: 6),
        _Totals(sale: sale),
      ],
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({required this.line});
  final SaleLine line;

  @override
  Widget build(BuildContext context) {
    final l = line;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: l.isFullyReturned
              ? AppColors.danger.withValues(alpha: 0.35)
              : AppColors.borderSoft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Text(
                Fmt.egp(l.paidPiasters),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                l.formatQuantity(l.quantity),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const Text(
                '  •  تشغيلة ',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              DocNumber(
                l.batchNumber,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                '  •  ${Fmt.expiry(l.expiryDate)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              const Spacer(),
              if (l.discountPiasters > 0)
                Text(
                  'خصم ${Fmt.egp(l.discountPiasters)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.warning,
                  ),
                ),
            ],
          ),
          if (l.returnedQuantity > 0) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'مرتجع ${l.formatQuantity(l.returnedQuantity)} — رُدّ ${Fmt.egp(l.refundedPiasters)}'
                '${l.isFullyReturned ? '' : '  •  المتبقي ${l.formatQuantity(l.remainingQuantity)}'}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.sale});
  final SaleDetails sale;

  @override
  Widget build(BuildContext context) {
    Widget row(String k, String v, {Color? color, bool big = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            k,
            style: TextStyle(
              color: big ? AppColors.textPrimary : AppColors.textSecondary,
              fontWeight: big ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            v,
            style: TextStyle(
              color: color ?? AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: big ? 17 : 13.5,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          row('الإجمالي قبل الخصم', Fmt.egp(sale.subtotalPiasters)),
          if (sale.itemsDiscountPiasters > 0)
            row(
              'خصم الأصناف',
              '− ${Fmt.egp(sale.itemsDiscountPiasters)}',
              color: AppColors.warning,
            ),
          if (sale.invoiceDiscountPiasters > 0)
            row(
              'خصم الفاتورة',
              '− ${Fmt.egp(sale.invoiceDiscountPiasters)}',
              color: AppColors.warning,
            ),
          const Divider(height: 14),
          row(
            'إجمالي الفاتورة',
            Fmt.egp(sale.totalPiasters),
            big: true,
            color: AppColors.primary,
          ),
          if (sale.paymentMethod == PaymentMethod.cash) ...[
            row('المدفوع', Fmt.egp(sale.tenderedPiasters)),
            row('الباقي', Fmt.egp(sale.changePiasters)),
          ],
          if (sale.returnedPiasters > 0) ...[
            const Divider(height: 14),
            row(
              'المرتجعات',
              '− ${Fmt.egp(sale.returnedPiasters)}',
              color: AppColors.danger,
            ),
            row('الصافي بعد المرتجع', Fmt.egp(sale.netPiasters), big: true),
          ],
        ],
      ),
    );
  }
}

// =============================================================================

class _ReturnsTab extends StatelessWidget {
  const _ReturnsTab({required this.sale});
  final SaleDetails sale;

  static final _fmt = DateFormat('d MMM y — hh:mm a', 'ar_EG');

  @override
  Widget build(BuildContext context) {
    if (sale.returns.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.assignment_turned_in_outlined,
              size: 44,
              color: AppColors.textMuted,
            ),
            SizedBox(height: 8),
            Text(
              'لا توجد مرتجعات على هذه الفاتورة',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: sale.returns.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final r = sale.returns[i];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.assignment_return_outlined,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  const SizedBox(width: 6),
                  DocNumber(r.returnNumber),
                  const Spacer(),
                  Text(
                    '− ${Fmt.egp(r.refundPiasters)}',
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    tooltip: 'طباعة إيصال المرتجع',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.print_outlined, size: 18),
                    onPressed: () => printReturnReceipt(
                      context,
                      saleId: sale.id,
                      returnId: r.id,
                    ),
                  ),
                ],
              ),
              Text(
                '${Fmt.digits(_fmt.format(r.createdAt))} • رُدّ ${r.refundMethod.label}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
              if (r.reason != null)
                Text(
                  'السبب: ${r.reason}${r.notes != null ? ' — ${r.notes}' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: 6),
              for (final it in r.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        it.restocked
                            ? Icons.inventory_2_outlined
                            : Icons.delete_outline,
                        size: 15,
                        color: it.restocked
                            ? AppColors.success
                            : AppColors.danger,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${it.productName} — ${it.quantityLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      Text(
                        it.restocked ? 'أعيد للمخزون' : 'تالف',
                        style: TextStyle(
                          fontSize: 11,
                          color: it.restocked
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        Fmt.egp(it.refundPiasters),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
