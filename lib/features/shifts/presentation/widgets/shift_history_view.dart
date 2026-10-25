import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../sales/printing/receipt_printer.dart';
import '../../application/shift_providers.dart';
import '../../domain/shift_models.dart';

/// سجل الورديات: الإجماليات والفروقات (عجز / زيادة) وإعادة طباعة تقرير Z
class ShiftHistoryView extends ConsumerWidget {
  const ShiftHistoryView({super.key});

  static final _fmt = DateFormat('d MMM y — hh:mm a', 'ar_EG');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(shiftsHistoryProvider);
    final list = async.value ?? const <Shift>[];
    final closed = list.where((s) => !s.isOpen).toList();
    final sales = closed.fold<int>(0, (s, x) => s + (x.salesPiasters ?? 0));
    final shortage = closed.fold<int>(
      0,
      (s, x) =>
          s + ((x.differencePiasters ?? 0) < 0 ? x.differencePiasters! : 0),
    );
    final overage = closed.fold<int>(
      0,
      (s, x) =>
          s + ((x.differencePiasters ?? 0) > 0 ? x.differencePiasters! : 0),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: KpiTile(
                icon: Icons.history,
                color: AppColors.info,
                label: 'عدد الورديات المغلقة',
                value: Fmt.number(closed.length),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.payments_outlined,
                color: AppColors.primary,
                label: 'إجمالي مبيعات الورديات',
                value: Fmt.egp(sales),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.trending_down,
                color: AppColors.danger,
                label: 'إجمالي العجز',
                value: Fmt.egp(shortage.abs()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.trending_up,
                color: AppColors.info,
                label: 'إجمالي الزيادة',
                value: Fmt.egp(overage),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.history,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'سجل الورديات',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      ExportExcelButton(
                        onPressed: list.isEmpty
                            ? null
                            : () => exportExcel(
                                context,
                                fileName: 'سجل_الورديات',
                                headers: const [
                                  'رقم الوردية',
                                  'الكاشير',
                                  'الفتح',
                                  'الإغلاق',
                                  'عدد الفواتير',
                                  'المبيعات',
                                  'المرتجعات',
                                  'الافتتاحي',
                                  'المتوقع',
                                  'الفعلي',
                                  'الفرق',
                                  'ملاحظات',
                                ],
                                rows: [
                                  for (final s in list)
                                    [
                                      s.number,
                                      s.cashierName,
                                      s.openedAt.toString().substring(0, 16),
                                      s.closedAt?.toString().substring(0, 16) ??
                                          'مفتوحة',
                                      s.invoicesCount ?? '',
                                      s.salesPiasters == null
                                          ? ''
                                          : XlsxExport.money(s.salesPiasters!),
                                      s.refundsPiasters == null
                                          ? ''
                                          : XlsxExport.money(
                                              s.refundsPiasters!,
                                            ),
                                      XlsxExport.money(s.openingCashPiasters),
                                      s.expectedCashPiasters == null
                                          ? ''
                                          : XlsxExport.money(
                                              s.expectedCashPiasters!,
                                            ),
                                      s.countedCashPiasters == null
                                          ? ''
                                          : XlsxExport.money(
                                              s.countedCashPiasters!,
                                            ),
                                      s.differencePiasters == null
                                          ? ''
                                          : XlsxExport.money(
                                              s.differencePiasters!,
                                            ),
                                      s.notes ?? '',
                                    ],
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                const _Header(),
                const Divider(),
                Expanded(
                  child: async.isLoading && list.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : list.isEmpty
                      ? const Center(
                          child: Text(
                            'لا توجد ورديات بعد',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        )
                      : ListView.builder(
                          itemCount: list.length,
                          itemExtent: 58,
                          itemBuilder: (context, i) =>
                              _Row(shift: list[i], fmt: _fmt),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

abstract final class _C {
  static const number = 3;
  static const cashier = 3;
  static const opened = 4;
  static const duration = 3;
  static const sales = 3;
  static const expected = 3;
  static const counted = 3;
  static const diff = 3;
  static const actions = 2;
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          h('رقم الوردية', _C.number),
          h('الكاشير', _C.cashier),
          h('الفتح', _C.opened),
          h('المدة', _C.duration),
          h('المبيعات', _C.sales),
          h('المتوقع', _C.expected),
          h('الفعلي', _C.counted),
          h('الفرق', _C.diff),
          h('', _C.actions),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.shift, required this.fmt});
  final Shift shift;
  final DateFormat fmt;

  @override
  Widget build(BuildContext context) {
    final s = shift;
    final diff = s.differencePiasters ?? 0;
    final diffColor = diff == 0
        ? AppColors.success
        : diff > 0
        ? AppColors.info
        : AppColors.danger;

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
            flex: _C.number,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                s.number,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Expanded(
            flex: _C.cashier,
            child: Text(
              s.cashierName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: _C.opened,
            child: Text(
              Fmt.digits(fmt.format(s.openedAt)),
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Expanded(
            flex: _C.duration,
            child: Text(
              s.durationLabel,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: _C.sales,
            child: Text(
              s.salesPiasters == null ? '—' : Fmt.egp(s.salesPiasters!),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            flex: _C.expected,
            child: Text(
              s.expectedCashPiasters == null
                  ? '—'
                  : Fmt.egp(s.expectedCashPiasters!),
            ),
          ),
          Expanded(
            flex: _C.counted,
            child: Text(
              s.countedCashPiasters == null
                  ? '—'
                  : Fmt.egp(s.countedCashPiasters!),
            ),
          ),
          Expanded(
            flex: _C.diff,
            child: s.isOpen
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'مفتوحة',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                : Tooltip(
                    message: s.notes ?? '',
                    child: Text(
                      diff == 0
                          ? 'مطابق'
                          : '${differenceLabelOf(diff)} ${Fmt.egp(diff.abs())}',
                      style: TextStyle(
                        color: diffColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
          ),
          Expanded(
            flex: _C.actions,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                tooltip: s.isOpen
                    ? 'تقرير مرحلي (X)'
                    : 'طباعة تقرير الإغلاق (Z)',
                icon: const Icon(Icons.print_outlined, size: 20),
                onPressed: () => printShiftReport(context, s.id),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
