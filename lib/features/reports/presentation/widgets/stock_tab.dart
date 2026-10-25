import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/charts.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../application/report_providers.dart';
import '../../domain/report_models.dart';

const _muted = TextStyle(color: AppColors.textMuted);

/// تبويب المخزون والصلاحية: تقرير الصلاحية + التقييم حسب التصنيف + الأصناف الراكدة
class StockTab extends ConsumerStatefulWidget {
  const StockTab({super.key});

  @override
  ConsumerState<StockTab> createState() => _StockTabState();
}

class _StockTabState extends ConsumerState<StockTab> {
  ExpiryBucket? _bucket;

  @override
  Widget build(BuildContext context) {
    final batches =
        ref.watch(expiryReportProvider).value ?? const <ExpiryBatch>[];
    final shown = _bucket == null
        ? batches
        : batches.where((b) => b.bucket == _bucket).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: 'تقرير الصلاحية',
          icon: Icons.event_busy_outlined,
          subtitle:
              'التشغيلات التي بها رصيد وانتهت أو تنتهي خلال 180 يوماً — انقر على فئة للتصفية',
          actions: [
            ExportExcelButton(
              onPressed: shown.isEmpty
                  ? null
                  : () => exportExcel(
                      context,
                      fileName: 'تقرير_الصلاحية',
                      headers: const [
                        'الصنف',
                        'التشغيلة',
                        'الصلاحية',
                        'الأيام المتبقية',
                        'الكمية',
                        'القيمة بالتكلفة',
                        'القيمة بسعر الجمهور',
                        'المورد',
                      ],
                      rows: [
                        for (final b in shown)
                          [
                            b.productName,
                            b.batchNumber,
                            b.expiryDate,
                            b.daysLeft,
                            b.formatQuantity(b.quantity),
                            XlsxExport.money(b.costValuePiasters),
                            XlsxExport.money(b.retailValuePiasters),
                            b.supplierName ?? '',
                          ],
                      ],
                    ),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (final b in ExpiryBucket.values) ...[
                    Expanded(
                      child: _BucketTile(
                        bucket: b,
                        items: batches.where((x) => x.bucket == b).toList(),
                        selected: _bucket == b,
                        onTap: () =>
                            setState(() => _bucket = _bucket == b ? null : b),
                      ),
                    ),
                    if (b != ExpiryBucket.values.last)
                      const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              const _ExpiryHeader(),
              SizedBox(
                height: 320,
                child: shown.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد تشغيلات في هذه الفئة',
                          style: _muted,
                        ),
                      )
                    : ListView.builder(
                        itemCount: shown.length,
                        itemExtent: 50,
                        itemBuilder: (_, i) => _ExpiryRow(batch: shown[i]),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _ValuationCard()),
            SizedBox(width: 16),
            Expanded(child: _SlowMoversCard()),
          ],
        ),
      ],
    );
  }
}

class _BucketTile extends StatelessWidget {
  const _BucketTile({
    required this.bucket,
    required this.items,
    required this.selected,
    required this.onTap,
  });
  final ExpiryBucket bucket;
  final List<ExpiryBatch> items;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = items.fold<int>(0, (s, b) => s + b.costValuePiasters);
    return Material(
      color: bucket.color.withValues(alpha: selected ? 0.2 : 0.08),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: bucket.color.withValues(alpha: selected ? 0.9 : 0.35),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bucket.label,
                style: TextStyle(
                  color: bucket.color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${Fmt.number(items.length)} تشغيلة',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'بالتكلفة ${Fmt.egp(value)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

abstract final class _E {
  static const product = 5;
  static const supplier = 3;
  static const expiry = 3;
  static const qty = 3;
  static const cost = 2;
  static const retail = 2;
}

class _ExpiryHeader extends StatelessWidget {
  const _ExpiryHeader();

  @override
  Widget build(BuildContext context) {
    Widget h(String t, int flex) => Expanded(
      flex: flex,
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          h('الصنف / التشغيلة', _E.product),
          h('المورد', _E.supplier),
          h('الصلاحية', _E.expiry),
          h('الكمية', _E.qty),
          h('بالتكلفة', _E.cost),
          h('بسعر الجمهور', _E.retail),
        ],
      ),
    );
  }
}

class _ExpiryRow extends StatelessWidget {
  const _ExpiryRow({required this.batch});
  final ExpiryBatch batch;

  @override
  Widget build(BuildContext context) {
    final b = batch;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: _E.product,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  b.batchNumber,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: _E.supplier,
            child: Text(
              b.supplierName ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: _E.expiry,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Fmt.expiry(b.expiryDate),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: b.bucket.color,
                  ),
                ),
                Text(
                  b.daysLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: _E.qty,
            child: Text(
              b.formatQuantity(b.quantity),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            flex: _E.cost,
            child: Text(
              Fmt.egp(b.costValuePiasters),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: _E.retail,
            child: Text(
              Fmt.egp(b.retailValuePiasters),
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ValuationCard extends ConsumerWidget {
  const _ValuationCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vals =
        ref.watch(valuationProvider).value ?? const <CategoryValuation>[];
    final totalCost = vals.fold<int>(0, (s, v) => s + v.costValuePiasters);
    final totalRetail = vals.fold<int>(0, (s, v) => s + v.retailValuePiasters);
    final maxCost = vals.isEmpty
        ? 1
        : vals.map((v) => v.costValuePiasters).reduce(math.max);

    Widget stat(String label, int value, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                Fmt.egp(value),
                style: TextStyle(fontWeight: FontWeight.w700, color: color),
              ),
            ),
          ],
        ),
      ),
    );

    return SectionCard(
      title: 'تقييم المخزون حسب التصنيف',
      icon: Icons.account_balance_wallet_outlined,
      subtitle: 'الرصيد الصالح للبيع فقط (بدون التشغيلات المنتهية)',
      actions: [
        ExportExcelButton(
          onPressed: vals.isEmpty
              ? null
              : () => exportExcel(
                  context,
                  fileName: 'تقييم_المخزون',
                  headers: const [
                    'التصنيف',
                    'عدد الأصناف',
                    'القيمة بالتكلفة',
                    'القيمة بسعر الجمهور',
                    'الربح المتوقع',
                  ],
                  rows: [
                    for (final v in vals)
                      [
                        v.name,
                        v.products,
                        XlsxExport.money(v.costValuePiasters),
                        XlsxExport.money(v.retailValuePiasters),
                        XlsxExport.money(v.expectedProfitPiasters),
                      ],
                  ],
                ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              stat('بسعر التكلفة', totalCost, AppColors.primary),
              const SizedBox(width: 8),
              stat('بسعر الجمهور', totalRetail, AppColors.info),
              const SizedBox(width: 8),
              stat(
                'الربح المتوقع',
                totalRetail - totalCost,
                AppColors.secondary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vals.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: Text('لا يوجد مخزون', style: _muted)),
            )
          else
            for (final v in vals)
              HBarRow(
                label: v.name,
                leadingColor: v.color,
                color: v.color,
                value: Fmt.egp(v.costValuePiasters),
                hint: '${Fmt.number(v.products)} صنف',
                fraction: v.costValuePiasters / maxCost,
              ),
        ],
      ),
    );
  }
}

class _SlowMoversCard extends ConsumerWidget {
  const _SlowMoversCard();

  static const _options = [30, 60, 90, 180];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idle = ref.watch(idleDaysProvider);
    final items = ref.watch(slowMoversProvider).value ?? const <SlowMover>[];
    final value = items.fold<int>(0, (s, m) => s + m.stockCostPiasters);

    return SectionCard(
      title: 'أصناف راكدة',
      icon: Icons.hourglass_disabled_outlined,
      subtitle:
          '${Fmt.number(items.length)} صنف لم يُبع منذ ${Fmt.number(idle)} يوماً — مخزون مجمّد بقيمة ${Fmt.egp(value)}',
      actions: [
        ExportExcelButton(
          onPressed: items.isEmpty
              ? null
              : () => exportExcel(
                  context,
                  fileName: 'الأصناف_الراكدة',
                  headers: const [
                    'الصنف',
                    'التصنيف',
                    'الرصيد',
                    'القيمة بالتكلفة',
                    'آخر بيع',
                    'أقرب صلاحية',
                  ],
                  rows: [
                    for (final m in items)
                      [
                        m.name,
                        m.categoryName ?? '',
                        m.formatQuantity(m.stockQty),
                        XlsxExport.money(m.stockCostPiasters),
                        m.lastSale == null
                            ? 'لم يُبع أبداً'
                            : DateUtils.dateOnly(
                                m.lastSale!,
                              ).toIso8601String().substring(0, 10),
                        m.nearestExpiry ?? '',
                      ],
                  ],
                ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final d in _options)
                ChoiceChip(
                  label: Text('${Fmt.number(d)} يوم'),
                  selected: idle == d,
                  onSelected: (_) => ref.read(idleDaysProvider.notifier).set(d),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 340,
            child: items.isEmpty
                ? const Center(
                    child: Text(
                      'لا توجد أصناف راكدة في هذه المدة',
                      style: _muted,
                    ),
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final m = items[i];
                      final days = m.daysSinceSale;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '${m.formatQuantity(m.stockQty)} • '
                                    '${days == null ? 'لم يُبع أبداً' : 'آخر بيع منذ ${Fmt.number(days)} يوم'}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              Fmt.egp(m.stockCostPiasters),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
