import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_helper.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/inventory_providers.dart';

/// بطاقات الإحصائيات أعلى شاشة المخزون — النقر على بطاقة يطبّق الفلتر المقابل
class InventoryStatsBar extends ConsumerWidget {
  const InventoryStatsBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(inventoryStatsProvider).value;
    final filter = ref.watch(inventoryQueryProvider).filter;
    final nearDays = ref.watch(nearExpiryDaysProvider);
    final notifier = ref.read(inventoryQueryProvider.notifier);

    void apply(InventoryFilter f) =>
        notifier.setFilter(filter == f ? InventoryFilter.all : f);

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final barHeight = (92.0 * textScale).clamp(92.0, 118.0);

    return SizedBox(
      height: barHeight,
      child: Row(
        children: [
          _StatCard(
            icon: Icons.account_balance_wallet_outlined,
            color: AppColors.primary,
            label: 'قيمة المخزون (تكلفة)',
            value: stats == null ? '...' : Fmt.egp(stats.costValuePiasters),
            hint: stats == null
                ? null
                : 'بسعر الجمهور ${Fmt.egp(stats.retailValuePiasters)}',
            flex: 3,
          ),
          _StatCard(
            icon: Icons.trending_up,
            color: AppColors.secondary,
            label: 'الربح المتوقع',
            value: stats == null
                ? '...'
                : Fmt.egp(stats.expectedProfitPiasters),
            hint: stats == null
                ? null
                : '${Fmt.number(stats.activeProducts)} صنف نشط',
            flex: 3,
          ),
          _StatCard(
            icon: Icons.trending_down,
            color: AppColors.warning,
            label: 'رصيد منخفض',
            value: stats == null ? '...' : Fmt.number(stats.lowStock),
            hint: 'وصل لحد الطلب',
            selected: filter == InventoryFilter.lowStock,
            onTap: () => apply(InventoryFilter.lowStock),
          ),
          _StatCard(
            icon: Icons.remove_shopping_cart_outlined,
            color: AppColors.danger,
            label: 'نفد',
            value: stats == null ? '...' : Fmt.number(stats.outOfStock),
            hint: 'بدون رصيد صالح',
            selected: filter == InventoryFilter.outOfStock,
            onTap: () => apply(InventoryFilter.outOfStock),
          ),
          _StatCard(
            icon: Icons.hourglass_bottom,
            color: AppColors.warning,
            label: 'تشغيلات قاربت',
            value: stats == null ? '...' : Fmt.number(stats.nearExpiryBatches),
            hint: 'خلال ${Fmt.number(nearDays)} يوم',
            selected: filter == InventoryFilter.nearExpiry,
            onTap: () => apply(InventoryFilter.nearExpiry),
          ),
          _StatCard(
            icon: Icons.dangerous_outlined,
            color: AppColors.danger,
            label: 'تشغيلات منتهية',
            value: stats == null ? '...' : Fmt.number(stats.expiredBatches),
            hint: stats == null || stats.expiredValuePiasters == 0
                ? 'لا خسائر'
                : 'خسارة ${Fmt.egp(stats.expiredValuePiasters)}',
            selected: filter == InventoryFilter.expired,
            onTap: () => apply(InventoryFilter.expired),
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.hint,
    this.onTap,
    this.selected = false,
    this.flex = 2,
    this.isLast = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? hint;
  final VoidCallback? onTap;
  final bool selected;
  final int flex;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: EdgeInsetsDirectional.only(end: isLast ? 0 : 12),
        child: Material(
          color: selected ? color.withValues(alpha: 0.12) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: selected ? color : AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              value,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (hint != null)
                          Text(
                            hint!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: color.withValues(alpha: 0.9),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
