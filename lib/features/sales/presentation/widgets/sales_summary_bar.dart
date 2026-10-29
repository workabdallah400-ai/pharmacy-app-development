import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/sales_providers.dart';

/// ملخص الفترة المختارة
class SalesSummaryBar extends ConsumerWidget {
  const SalesSummaryBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(salesTotalsProvider).value;
    String money(int? v) => v == null ? '...' : Fmt.egp(v);

    final profitMargin = t == null || t.netPiasters <= 0
        ? null
        : Fmt.percent(
            (t.estimatedProfitPiasters * 10000 / t.netPiasters).round(),
          );

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final barHeight = (92.0 * textScale).clamp(92.0, 118.0);

    return SizedBox(
      height: barHeight,
      child: Row(
        children: [
          _Card(
            icon: Icons.account_balance_outlined,
            color: AppColors.primary,
            label: 'صافي المبيعات',
            value: money(t?.netPiasters),
            hint: t == null
                ? null
                : 'مبيعات ${Fmt.egp(t.salesPiasters)} − مرتجع ${Fmt.egp(t.refundPiasters)}',
            flex: 3,
          ),
          _Card(
            icon: Icons.receipt_long_outlined,
            color: AppColors.info,
            label: 'عدد الفواتير',
            value: t == null ? '...' : Fmt.number(t.invoices),
            hint: t == null
                ? null
                : 'متوسط الفاتورة ${Fmt.egp(t.averageInvoicePiasters)}',
          ),
          _Card(
            icon: Icons.point_of_sale_outlined,
            color: AppColors.success,
            label: 'النقدية بالدرج',
            value: money(t?.cashInDrawerPiasters),
            hint: t == null
                ? null
                : 'بطاقة ${Fmt.egp(t.cardSalesPiasters)} • محفظة ${Fmt.egp(t.walletSalesPiasters)}',
            flex: 3,
          ),
          _Card(
            icon: Icons.assignment_return_outlined,
            color: AppColors.danger,
            label: 'المرتجعات',
            value: money(t?.refundPiasters),
            hint: t == null
                ? null
                : '${Fmt.number(t.returnsCount)} عملية مرتجع',
          ),
          _Card(
            icon: Icons.local_offer_outlined,
            color: AppColors.warning,
            label: 'الخصومات',
            value: money(t?.discountPiasters),
            hint: t == null || t.grossPiasters == 0
                ? null
                : '${Fmt.percent((t.discountPiasters * 10000 / t.grossPiasters).round())} من الإجمالي',
          ),
          _Card(
            icon: Icons.trending_up,
            color: AppColors.secondary,
            label: 'الربح التقديري',
            value: money(t?.estimatedProfitPiasters),
            hint: profitMargin == null
                ? 'حسب تكلفة التشغيلات'
                : 'هامش $profitMargin',
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.hint,
    this.flex = 2,
    this.isLast = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? hint;
  final int flex;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Container(
        margin: EdgeInsetsDirectional.only(end: isLast ? 0 : 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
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
    );
  }
}
