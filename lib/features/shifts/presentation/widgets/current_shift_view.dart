import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/database/shifts_dao.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../inventory/presentation/widgets/form_fields.dart';
import '../../../sales/printing/receipt_printer.dart';
import '../../application/shift_providers.dart';
import '../../domain/shift_models.dart';
import 'close_shift_dialog.dart';
import 'shift_dialogs.dart';

/// الوردية الحالية: الحالة الحية + حساب الدرج + الإيداعات والمسحوبات + الإغلاق
class CurrentShiftView extends ConsumerWidget {
  const CurrentShiftView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(currentShiftProvider)
        .when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('خطأ: $e')),
          data: (shift) =>
              shift == null ? const _NoShift() : _OpenShift(shift: shift),
        );
  }
}

class _NoShift extends ConsumerWidget {
  const _NoShift();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final required = ref.watch(requireOpenShiftProvider);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_clock,
                      size: 40,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'لا توجد وردية مفتوحة',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    required
                        ? 'إتمام البيع في الكاشير يتطلب وردية مفتوحة.\nيمكن تغيير ذلك من «البيع والطباعة والمخزون».'
                        : 'الورديات اختيارية حالياً — ويُنصح بها لضبط حساب النقدية بالدرج.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: () async {
                      final ok = await showOpenShiftDialog(context);
                      if (ok && context.mounted) {
                        showAppSnack(
                          context,
                          'تم فتح الوردية — بالتوفيق',
                          kind: SnackKind.success,
                        );
                      }
                    },
                    icon: const Icon(Icons.lock_open),
                    label: const Text('فتح وردية جديدة'),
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

class _OpenShift extends ConsumerWidget {
  const _OpenShift({required this.shift});
  final Shift shift;

  static final _time = DateFormat('EEEE d MMMM — hh:mm a', 'ar_EG');

  Future<void> _close(BuildContext context) async {
    final totals = await showCloseShiftDialog(context, shift);
    if (totals == null || !context.mounted) return;
    showAppSnack(
      context,
      'تم إغلاق الوردية ${shift.number}',
      kind: SnackKind.success,
    );
    final print = await confirmAction(
      context,
      title: 'طباعة تقرير الإغلاق',
      message: 'هل تريد طباعة تقرير إغلاق الوردية (Z) الآن؟',
      confirmLabel: 'طباعة',
    );
    if (print && context.mounted) await printShiftReport(context, shift.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(shiftTotalsProvider(shift.id)).value;
    final moves =
        ref.watch(cashMovementsProvider(shift.id)).value ??
        const <CashMovement>[];
    String money(int? v) => v == null ? '...' : Fmt.egp(v);

    return ListView(
      children: [
        // ---------------- الرأس ----------------
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.lock_open,
                    color: AppColors.success,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'الوردية',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            shift.number,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'مفتوحة',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.success,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'الكاشير: ${shift.cashierName}  •  بدأت ${Fmt.digits(_time.format(shift.openedAt))}',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      _DurationText(shift: shift),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      showCashMovementDialog(context, shiftId: shift.id),
                  icon: const Icon(Icons.swap_vert),
                  label: const Text('إيداع / سحب'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => printShiftReport(context, shift.id),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('تقرير مرحلي (X)'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _close(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('إغلاق الوردية'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ---------------- المؤشرات ----------------
        Row(
          children: [
            Expanded(
              child: KpiTile(
                icon: Icons.account_balance_outlined,
                color: AppColors.primary,
                label: 'صافي مبيعات الوردية',
                value: money(t?.netSalesPiasters),
                hint: t == null ? null : '${Fmt.number(t.invoices)} فاتورة',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.point_of_sale,
                color: AppColors.success,
                label: 'النقدية المتوقعة بالدرج',
                value: money(t?.expectedCashPiasters),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.credit_card,
                color: AppColors.info,
                label: 'صافي البطاقات',
                value: money(t?.netCardPiasters),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.account_balance_wallet_outlined,
                color: const Color(0xFFA78BFA),
                label: 'صافي المحافظ',
                value: money(t?.netWalletPiasters),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.assignment_return_outlined,
                color: AppColors.danger,
                label: 'المرتجعات',
                value: money(t?.refundPiasters),
                hint: t == null ? null : '${Fmt.number(t.returnsCount)} عملية',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ---------------- الدرج + الحركات ----------------
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _DrawerCard(totals: t)),
            const SizedBox(width: 16),
            Expanded(
              child: _MovementsCard(shift: shift, moves: moves),
            ),
          ],
        ),
      ],
    );
  }
}

class _DurationText extends ConsumerWidget {
  const _DurationText({required this.shift});
  final Shift shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(clockProvider); // تحديث المدة كل ثانية
    return Text(
      'المدة: ${shift.durationLabel}',
      style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
    );
  }
}

class _DrawerCard extends StatelessWidget {
  const _DrawerCard({required this.totals});
  final ShiftTotals? totals;

  @override
  Widget build(BuildContext context) {
    final t = totals;
    Widget row(String label, int? value, {Color? color, bool big = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: big
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontWeight: big ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              Text(
                value == null ? '...' : Fmt.egp(value),
                style: TextStyle(
                  color: color ?? AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: big ? 19 : 14,
                ),
              ),
            ],
          ),
        );

    return SectionCard(
      title: 'حساب النقدية بالدرج',
      icon: Icons.point_of_sale_outlined,
      subtitle: 'يتحدث تلقائياً مع كل فاتورة أو مرتجع',
      child: Column(
        children: [
          row('الرصيد الافتتاحي', t?.openingCashPiasters),
          row('+ مبيعات نقدية', t?.cashSalesPiasters, color: AppColors.success),
          row(
            '− مرتجعات نقدية',
            t?.cashRefundPiasters,
            color: AppColors.danger,
          ),
          row('+ إيداعات', t?.cashInPiasters, color: AppColors.success),
          row(
            '− مسحوبات ومصروفات',
            t?.cashOutPiasters,
            color: AppColors.danger,
          ),
          const Divider(height: 20),
          row(
            'النقدية المتوقعة',
            t?.expectedCashPiasters,
            color: AppColors.primary,
            big: true,
          ),
        ],
      ),
    );
  }
}

class _MovementsCard extends StatelessWidget {
  const _MovementsCard({required this.shift, required this.moves});
  final Shift shift;
  final List<CashMovement> moves;

  static final _fmt = DateFormat('hh:mm a', 'ar_EG');

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'الإيداعات والمسحوبات',
      icon: Icons.swap_vert,
      actions: [
        TextButton.icon(
          onPressed: () => showCashMovementDialog(context, shiftId: shift.id),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('إضافة'),
        ),
      ],
      child: moves.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'لا توجد حركات نقدية في هذه الوردية',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            )
          : Column(
              children: [
                for (final m in moves)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color:
                                (m.isIn ? AppColors.success : AppColors.danger)
                                    .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            m.isIn ? Icons.south_west : Icons.north_east,
                            size: 17,
                            color: m.isIn
                                ? AppColors.success
                                : AppColors.danger,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.reason,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                Fmt.digits(_fmt.format(m.createdAt)),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${m.isIn ? '+' : '−'} ${Fmt.egp(m.amountPiasters)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: m.isIn
                                ? AppColors.success
                                : AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
