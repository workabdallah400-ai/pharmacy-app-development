import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../sales/application/sales_providers.dart' show DatePreset;
import '../application/report_providers.dart';
import 'widgets/overview_tab.dart';
import 'widgets/products_tab.dart';
import 'widgets/returns_tab.dart';
import 'widgets/stock_tab.dart';
import 'widgets/tax_tab.dart';

/// شاشة التقارير والإحصائيات
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: AppColors.primary,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              dividerColor: Colors.transparent,
              labelStyle: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
              tabs: [
                Tab(
                  icon: Icon(Icons.dashboard_outlined, size: 20),
                  text: 'نظرة عامة',
                ),
                Tab(
                  icon: Icon(Icons.leaderboard_outlined, size: 20),
                  text: 'أداء الأصناف',
                ),
                Tab(
                  icon: Icon(Icons.inventory_2_outlined, size: 20),
                  text: 'المخزون والصلاحية',
                ),
                Tab(
                  icon: Icon(Icons.assignment_return_outlined, size: 20),
                  text: 'المرتجعات',
                ),
                Tab(
                  icon: Icon(Icons.account_balance_outlined, size: 20),
                  text: 'التقرير الضريبي',
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _RangeBar(),
          ),
          Divider(height: 17),
          Expanded(
            child: TabBarView(
              children: [
                OverviewTab(),
                ProductsTab(),
                StockTab(),
                ReturnsTab(),
                TaxTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// اختيار فترة التقرير + عرض الفترة السابقة المستخدمة في المقارنة
class _RangeBar extends ConsumerWidget {
  const _RangeBar();

  static final _fmt = DateFormat('d MMM y', 'ar_EG');

  String _label(DateTime a, DateTime b) {
    final from = Fmt.digits(_fmt.format(a));
    if (DateUtils.isSameDay(a, b)) return from;
    return '$from ← ${Fmt.digits(_fmt.format(b))}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(reportRangeProvider);
    final notifier = ref.read(reportRangeProvider.notifier);
    final prev = r.previous;

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in DatePreset.values.where(
                  (p) => p != DatePreset.custom,
                ))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      label: Text(p.label),
                      selected: r.preset == p,
                      labelStyle: TextStyle(
                        color: r.preset == p
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        fontWeight: r.preset == p
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      side: BorderSide(
                        color: r.preset == p
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                      onSelected: (_) => notifier.setPreset(p),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    r.preset == DatePreset.custom
                        ? _label(r.from, r.to)
                        : 'فترة مخصصة...',
                  ),
                  side: BorderSide(
                    color: r.preset == DatePreset.custom
                        ? AppColors.primary
                        : AppColors.border,
                  ),
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(now.year, now.month, now.day),
                      initialDateRange: DateTimeRange(start: r.from, end: r.to),
                      helpText: 'اختر فترة التقرير',
                      saveText: 'تطبيق',
                    );
                    if (picked != null) {
                      notifier.setRange(picked.start, picked.end);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              _label(r.from, r.to),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              'مقارنة بـ ${_label(prev.from, prev.to)}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
