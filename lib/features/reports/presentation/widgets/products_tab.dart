import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../application/report_providers.dart';
import '../../domain/report_models.dart';

enum ProductRanking {
  revenue('الأعلى مبيعاً'),
  quantity('الأكثر كمية'),
  profit('الأعلى ربحاً'),
  lowMargin('الأقل هامشاً');

  const ProductRanking(this.label);
  final String label;
}

/// تبويب أداء الأصناف: الترتيب حسب المبيعات أو الكمية أو الربح أو الهامش
class ProductsTab extends ConsumerStatefulWidget {
  const ProductsTab({super.key});

  @override
  ConsumerState<ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends ConsumerState<ProductsTab> {
  ProductRanking _ranking = ProductRanking.revenue;
  String _search = '';

  List<ProductPerformance> _apply(List<ProductPerformance> all) {
    final q = _search.trim();
    final list = all
        .where((p) => p.soldQty > 0 || p.returnedQty > 0)
        .where(
          (p) =>
              q.isEmpty ||
              p.name.contains(q) ||
              (p.genericName?.contains(q) ?? false),
        )
        .toList();
    switch (_ranking) {
      case ProductRanking.revenue:
        list.sort(
          (a, b) => b.netRevenuePiasters.compareTo(a.netRevenuePiasters),
        );
      case ProductRanking.quantity:
        list.sort((a, b) => b.netQty.compareTo(a.netQty));
      case ProductRanking.profit:
        list.sort((a, b) => b.profitPiasters.compareTo(a.profitPiasters));
      case ProductRanking.lowMargin:
        list
          ..removeWhere((p) => p.netRevenuePiasters <= 0)
          ..sort((a, b) => a.marginBp.compareTo(b.marginBp));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productPerformanceProvider);
    final all = async.value ?? const <ProductPerformance>[];
    final items = _apply(all);

    final soldCount = all.where((p) => p.netQty > 0).length;
    final revenue = all.fold<int>(0, (s, p) => s + p.netRevenuePiasters);
    final profit = all.fold<int>(0, (s, p) => s + p.profitPiasters);
    final margin = revenue <= 0 ? null : (profit * 10000 / revenue).round();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: KpiTile(
                  icon: Icons.medication_outlined,
                  color: AppColors.info,
                  label: 'أصناف مباعة',
                  value: Fmt.number(soldCount),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KpiTile(
                  icon: Icons.payments_outlined,
                  color: AppColors.primary,
                  label: 'صافي مبيعات الأصناف',
                  value: Fmt.egp(revenue),
                  hint: 'بعد الخصومات والمرتجعات',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KpiTile(
                  icon: Icons.trending_up,
                  color: AppColors.secondary,
                  label: 'إجمالي الربح',
                  value: Fmt.egp(profit),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KpiTile(
                  icon: Icons.percent,
                  color: AppColors.warning,
                  label: 'متوسط هامش الربح',
                  value: margin == null ? '—' : Fmt.percent(margin),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SegmentedButton<ProductRanking>(
                showSelectedIcon: false,
                segments: [
                  for (final r in ProductRanking.values)
                    ButtonSegment(value: r, label: Text(r.label)),
                ],
                selected: {_ranking},
                onSelectionChanged: (s) => setState(() => _ranking = s.first),
              ),
              const Spacer(),
              SizedBox(
                width: 260,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'بحث عن صنف...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(width: 8),
              ExportExcelButton(
                onPressed: items.isEmpty
                    ? null
                    : () => exportExcel(
                        context,
                        fileName: 'أداء_الأصناف',
                        headers: const [
                          'الترتيب',
                          'الصنف',
                          'المادة الفعالة',
                          'التصنيف',
                          'الكمية المباعة',
                          'الكمية المرتجعة',
                          'صافي المبيعات',
                          'التكلفة',
                          'الربح',
                          'الهامش %',
                        ],
                        rows: [
                          for (var i = 0; i < items.length; i++)
                            [
                              i + 1,
                              items[i].name,
                              items[i].genericName ?? '',
                              items[i].categoryName ?? '',
                              items[i].formatQuantity(items[i].netQty),
                              items[i].formatQuantity(items[i].returnedQty),
                              XlsxExport.money(items[i].netRevenuePiasters),
                              XlsxExport.money(items[i].netCostPiasters),
                              XlsxExport.money(items[i].profitPiasters),
                              (items[i].marginBp / 100).toStringAsFixed(1),
                            ],
                        ],
                      ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  const _Header(),
                  const Divider(),
                  Expanded(
                    child: async.isLoading && all.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : items.isEmpty
                        ? const Center(
                            child: Text(
                              'لا توجد مبيعات في هذه الفترة',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          )
                        : ListView.builder(
                            itemCount: items.length,
                            itemExtent: 54,
                            itemBuilder: (_, i) =>
                                _Row(item: items[i], rank: i + 1),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

abstract final class _C {
  static const rank = 1;
  static const product = 5;
  static const category = 3;
  static const qty = 3;
  static const returned = 2;
  static const revenue = 3;
  static const cost = 3;
  static const profit = 3;
  static const margin = 2;
}

class _Header extends StatelessWidget {
  const _Header();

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
          h('#', _C.rank),
          h('الصنف', _C.product),
          h('التصنيف', _C.category),
          h('الكمية المباعة', _C.qty),
          h('المرتجع', _C.returned),
          h('صافي المبيعات', _C.revenue),
          h('التكلفة', _C.cost),
          h('الربح', _C.profit),
          h('الهامش', _C.margin),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.rank});
  final ProductPerformance item;
  final int rank;

  static const _medals = [
    Color(0xFFF59E0B),
    Color(0xFF94A3B8),
    Color(0xFFB45309),
  ];

  @override
  Widget build(BuildContext context) {
    final p = item;
    final marginColor = p.marginBp < 0
        ? AppColors.danger
        : p.marginBp < 1000
        ? AppColors.warning
        : AppColors.success;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: _C.rank,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: rank <= 3
                      ? _medals[rank - 1].withValues(alpha: 0.2)
                      : AppColors.background,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  Fmt.number(rank),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: rank <= 3
                        ? _medals[rank - 1]
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: _C.product,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                if (p.genericName != null)
                  Text(
                    p.genericName!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: _C.category,
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: p.categoryColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    p.categoryName ?? 'بدون تصنيف',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: _C.qty,
            child: Text(
              p.formatQuantity(p.netQty),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            flex: _C.returned,
            child: Text(
              p.returnedQty == 0 ? '—' : p.formatQuantity(p.returnedQty),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: p.returnedQty == 0
                    ? AppColors.textMuted
                    : AppColors.danger,
              ),
            ),
          ),
          Expanded(
            flex: _C.revenue,
            child: Text(
              Fmt.egp(p.netRevenuePiasters),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          Expanded(
            flex: _C.cost,
            child: Text(
              Fmt.egp(p.netCostPiasters),
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: _C.profit,
            child: Text(
              Fmt.egp(p.profitPiasters),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: p.profitPiasters < 0
                    ? AppColors.danger
                    : AppColors.secondary,
              ),
            ),
          ),
          Expanded(
            flex: _C.margin,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: marginColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  Fmt.percent(p.marginBp),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: marginColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
