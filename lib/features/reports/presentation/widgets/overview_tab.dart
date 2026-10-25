import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/database/sales_dao.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/charts.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../sales/presentation/widgets/sales_badges.dart';
import '../../application/report_providers.dart';
import '../../domain/report_models.dart';

/// تبويب النظرة العامة: المؤشرات + المبيعات اليومية + طرق الدفع + الذروة + التصنيفات
class OverviewTab extends ConsumerWidget {
  const OverviewTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(reportTotalsProvider).value;
    final prev = ref.watch(previousTotalsProvider).value;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _KpiRow(t: t, prev: prev),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(flex: 3, child: _SalesChartCard()),
            const SizedBox(width: 16),
            Expanded(flex: 2, child: _PaymentCard(t: t)),
          ],
        ),
        const SizedBox(height: 16),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: _HourlyCard()),
            SizedBox(width: 16),
            Expanded(flex: 2, child: _CategoryCard()),
          ],
        ),
      ],
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.t, required this.prev});
  final SalesPeriodTotals? t;
  final SalesPeriodTotals? prev;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    final prev = this.prev;
    String money(int? v) => v == null ? '...' : Fmt.egp(v);
    int? change(int Function(SalesPeriodTotals) f) =>
        t == null || prev == null ? null : percentChangeBp(f(t), f(prev));

    final margin = t == null || t.netPiasters <= 0
        ? null
        : (t.estimatedProfitPiasters * 10000 / t.netPiasters).round();
    final returnRate = t == null || t.salesPiasters <= 0
        ? null
        : (t.refundPiasters * 10000 / t.salesPiasters).round();

    final tiles = <Widget>[
      KpiTile(
        icon: Icons.account_balance_outlined,
        color: AppColors.primary,
        label: 'صافي المبيعات',
        value: money(t?.netPiasters),
        changeBp: change((x) => x.netPiasters),
      ),
      KpiTile(
        icon: Icons.receipt_long_outlined,
        color: AppColors.info,
        label: 'عدد الفواتير',
        value: t == null ? '...' : Fmt.number(t.invoices),
        changeBp: change((x) => x.invoices),
      ),
      KpiTile(
        icon: Icons.shopping_basket_outlined,
        color: const Color(0xFFA78BFA),
        label: 'متوسط الفاتورة',
        value: money(t?.averageInvoicePiasters),
        changeBp: change((x) => x.averageInvoicePiasters),
      ),
      KpiTile(
        icon: Icons.trending_up,
        color: AppColors.secondary,
        label: 'الربح التقديري',
        value: money(t?.estimatedProfitPiasters),
        hint: margin == null ? null : 'هامش ${Fmt.percent(margin)}',
        changeBp: change((x) => x.estimatedProfitPiasters),
      ),
      KpiTile(
        icon: Icons.local_offer_outlined,
        color: AppColors.warning,
        label: 'الخصومات',
        value: money(t?.discountPiasters),
        changeBp: change((x) => x.discountPiasters),
        positiveIsGood: false,
      ),
      KpiTile(
        icon: Icons.assignment_return_outlined,
        color: AppColors.danger,
        label: 'المرتجعات',
        value: money(t?.refundPiasters),
        hint: returnRate == null
            ? null
            : '${Fmt.percent(returnRate)} من المبيعات',
        changeBp: change((x) => x.refundPiasters),
        positiveIsGood: false,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          Expanded(child: tiles[i]),
          if (i < tiles.length - 1) const SizedBox(width: 12),
        ],
      ],
    );
  }
}

class _SalesChartCard extends ConsumerWidget {
  const _SalesChartCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(salesSeriesProvider);
    final points = series.value ?? const <SeriesPoint>[];

    return SectionCard(
      title: 'المبيعات خلال الفترة',
      icon: Icons.bar_chart,
      subtitle: 'تمرير المؤشر فوق العمود يعرض التفاصيل',
      actions: [
        const LegendDot(color: AppColors.primary, label: 'المبيعات'),
        const SizedBox(width: 10),
        const LegendDot(color: AppColors.danger, label: 'المرتجعات'),
        const SizedBox(width: 6),
        ExportExcelButton(
          onPressed: points.isEmpty
              ? null
              : () => exportExcel(
                  context,
                  fileName: 'مبيعات_الفترة',
                  headers: const [
                    'الفترة',
                    'عدد الفواتير',
                    'المبيعات',
                    'المرتجعات',
                    'الصافي',
                  ],
                  rows: [
                    for (final p in points)
                      [
                        p.tooltipLabel,
                        p.invoices,
                        XlsxExport.money(p.salesPiasters),
                        XlsxExport.money(p.refundPiasters),
                        XlsxExport.money(p.netPiasters),
                      ],
                  ],
                ),
        ),
      ],
      child: series.isLoading && points.isEmpty
          ? const SizedBox(
              height: 240,
              child: Center(child: CircularProgressIndicator()),
            )
          : SimpleBarChart(
              height: 240,
              data: [
                for (final p in points)
                  BarDatum(
                    label: p.label,
                    value: p.salesPiasters.toDouble(),
                    secondary: p.refundPiasters.toDouble(),
                    tooltip:
                        '${p.tooltipLabel}\n'
                        'المبيعات: ${Fmt.egp(p.salesPiasters)}\n'
                        'المرتجعات: ${Fmt.egp(p.refundPiasters)}\n'
                        'عدد الفواتير: ${Fmt.number(p.invoices)}',
                  ),
              ],
            ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.t});
  final SalesPeriodTotals? t;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    final values = <PaymentMethod, int>{
      PaymentMethod.cash: t?.cashSalesPiasters ?? 0,
      PaymentMethod.card: t?.cardSalesPiasters ?? 0,
      PaymentMethod.wallet: t?.walletSalesPiasters ?? 0,
    };
    final total = values.values.fold<int>(0, (a, b) => a + b);

    return SectionCard(
      title: 'طرق الدفع',
      icon: Icons.pie_chart_outline,
      subtitle: 'توزيع المبيعات حسب طريقة الدفع',
      child: SizedBox(
        height: 240,
        child: Row(
          children: [
            DonutChart(
              size: 160,
              thickness: 22,
              segments: [
                for (final e in values.entries)
                  DonutSegment(
                    value: e.value.toDouble(),
                    color: e.key.color,
                    label: e.key.label,
                  ),
              ],
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'الإجمالي',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    compactMoney(total.toDouble()),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final e in values.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Icon(e.key.icon, size: 18, color: e.key.color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              e.key.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                Fmt.egp(e.value),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                total == 0
                                    ? '—'
                                    : Fmt.percent(
                                        (e.value * 10000 / total).round(),
                                      ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HourlyCard extends ConsumerWidget {
  const _HourlyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = ref.watch(hourlyProvider).value ?? const <HourPoint>[];
    HourPoint? peak;
    for (final h in hours) {
      if (h.salesPiasters > (peak?.salesPiasters ?? 0)) peak = h;
    }

    return SectionCard(
      title: 'ساعات الذروة',
      icon: Icons.schedule,
      subtitle: peak == null
          ? 'توزيع المبيعات على ساعات اليوم'
          : 'أعلى ساعة مبيعات: ${peak.label} — ${Fmt.number(peak.invoices)} فاتورة',
      child: SimpleBarChart(
        height: 200,
        maxLabels: 8,
        highlightIndex: peak == null ? null : hours.indexOf(peak),
        data: [
          for (final h in hours)
            BarDatum(
              label: h.label,
              value: h.salesPiasters.toDouble(),
              tooltip:
                  '${h.label}\n${Fmt.egp(h.salesPiasters)} — ${Fmt.number(h.invoices)} فاتورة',
            ),
        ],
      ),
    );
  }
}

class _CategoryCard extends ConsumerWidget {
  const _CategoryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats =
        ref.watch(categoryPerformanceProvider).value ??
        const <CategoryPerformance>[];
    final positive = cats.where((c) => c.netRevenuePiasters > 0).toList();
    final top = positive.take(7).toList();
    final maxRevenue = top.isEmpty ? 1 : top.first.netRevenuePiasters;
    final total = positive.fold<int>(0, (s, c) => s + c.netRevenuePiasters);

    return SectionCard(
      title: 'المبيعات حسب التصنيف',
      icon: Icons.category_outlined,
      actions: [
        ExportExcelButton(
          onPressed: cats.isEmpty
              ? null
              : () => exportExcel(
                  context,
                  fileName: 'المبيعات_حسب_التصنيف',
                  headers: const [
                    'التصنيف',
                    'عدد الأصناف',
                    'صافي المبيعات',
                    'الربح',
                  ],
                  rows: [
                    for (final c in cats)
                      [
                        c.name,
                        c.products,
                        XlsxExport.money(c.netRevenuePiasters),
                        XlsxExport.money(c.profitPiasters),
                      ],
                  ],
                ),
        ),
      ],
      child: SizedBox(
        height: 200,
        child: top.isEmpty
            ? const Center(
                child: Text(
                  'لا توجد مبيعات في هذه الفترة',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            : ListView(
                children: [
                  for (final c in top)
                    HBarRow(
                      label: c.name,
                      leadingColor: c.color,
                      color: c.color,
                      value: Fmt.egp(c.netRevenuePiasters),
                      hint: total > 0
                          ? Fmt.percent(
                              (c.netRevenuePiasters * 10000 / total).round(),
                            )
                          : null,
                      fraction: c.netRevenuePiasters / maxRevenue,
                    ),
                ],
              ),
      ),
    );
  }
}
