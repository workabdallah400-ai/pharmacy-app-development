import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/charts.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../application/report_providers.dart';
import '../../domain/report_models.dart';

/// تبويب المرتجعات: المؤشرات + الأسباب + الأصناف الأكثر إرجاعاً
class ReturnsTab extends ConsumerWidget {
  const ReturnsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(reportTotalsProvider).value;
    final reasons =
        ref.watch(returnReasonsProvider).value ?? const <ReturnReasonStat>[];
    final products =
        (ref.watch(productPerformanceProvider).value ??
                const <ProductPerformance>[])
            .where((p) => p.returnedQty > 0)
            .toList()
          ..sort((a, b) => b.refundPiasters.compareTo(a.refundPiasters));

    final damaged = products.where((p) => p.damagedQty > 0).length;
    final returnRate = t == null || t.salesPiasters <= 0
        ? null
        : (t.refundPiasters * 10000 / t.salesPiasters).round();
    final maxReason = reasons.isEmpty ? 1 : reasons.first.totalPiasters;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: KpiTile(
                icon: Icons.assignment_return_outlined,
                color: AppColors.danger,
                label: 'عمليات المرتجع',
                value: t == null ? '...' : Fmt.number(t.returnsCount),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.money_off_outlined,
                color: AppColors.warning,
                label: 'قيمة المبالغ المستردة',
                value: t == null ? '...' : Fmt.egp(t.refundPiasters),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.percent,
                color: AppColors.info,
                label: 'نسبة المرتجع من المبيعات',
                value: returnRate == null ? '—' : Fmt.percent(returnRate),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.delete_outline,
                color: AppColors.danger,
                label: 'أصناف بها مرتجع تالف',
                value: Fmt.number(damaged),
                hint: 'لم تُعد للمخزون',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: SectionCard(
                title: 'أسباب المرتجع',
                icon: Icons.help_outline,
                child: reasons.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'لا توجد مرتجعات في هذه الفترة',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          for (final r in reasons)
                            HBarRow(
                              label: r.reason,
                              value: Fmt.egp(r.totalPiasters),
                              hint: '${Fmt.number(r.count)} عملية',
                              fraction: r.totalPiasters / maxReason,
                              color: AppColors.danger,
                            ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 3,
              child: SectionCard(
                title: 'الأصناف الأكثر إرجاعاً',
                icon: Icons.medication_liquid_outlined,
                actions: [
                  ExportExcelButton(
                    onPressed: products.isEmpty
                        ? null
                        : () => exportExcel(
                            context,
                            fileName: 'الأصناف_الأكثر_إرجاعاً',
                            headers: const [
                              'الصنف',
                              'الكمية المرتجعة',
                              'منها تالف',
                              'المبلغ المسترد',
                              'نسبة الإرجاع %',
                            ],
                            rows: [
                              for (final p in products)
                                [
                                  p.name,
                                  p.formatQuantity(p.returnedQty),
                                  p.formatQuantity(p.damagedQty),
                                  XlsxExport.money(p.refundPiasters),
                                  (p.returnRateBp / 100).toStringAsFixed(1),
                                ],
                            ],
                          ),
                  ),
                ],
                child: products.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'لا توجد أصناف مرتجعة',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          for (final p in products.take(15))
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: AppColors.borderSoft,
                                    width: 0.6,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          'مرتجع ${p.formatQuantity(p.returnedQty)}'
                                          '${p.damagedQty > 0 ? ' • تالف ${p.formatQuantity(p.damagedQty)}' : ''}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (p.soldQty > 0)
                                    Container(
                                      margin: const EdgeInsetsDirectional.only(
                                        end: 12,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.danger.withValues(
                                          alpha: 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        'إرجاع ${Fmt.percent(p.returnRateBp)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.danger,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  Text(
                                    Fmt.egp(p.refundPiasters),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
