import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/shifts_dao.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../inventory/presentation/widgets/form_fields.dart';
import '../../application/shift_providers.dart';
import '../../domain/shift_models.dart';

/// إغلاق الوردية مع جرد الدرج بالفئات النقدية المصرية
/// يُرجع إجماليات الوردية عند النجاح أو null عند الإلغاء
Future<ShiftTotals?> showCloseShiftDialog(BuildContext context, Shift shift) {
  return showDialog<ShiftTotals>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CloseShiftDialog(shift: shift),
  );
}

class _CloseShiftDialog extends ConsumerStatefulWidget {
  const _CloseShiftDialog({required this.shift});
  final Shift shift;

  @override
  ConsumerState<_CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends ConsumerState<_CloseShiftDialog> {
  bool _byDenominations = true;
  late final Map<int, TextEditingController> _counts = {
    for (final d in egyptianDenominations) d.piasters: TextEditingController(),
  };
  final _direct = TextEditingController();
  final _notes = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _counts.values) {
      c.dispose();
    }
    _direct.dispose();
    _notes.dispose();
    super.dispose();
  }

  int _countOf(int piasters) => Fmt.parseInt(_counts[piasters]!.text) ?? 0;

  int get _counted => _byDenominations
      ? denominationsTotal({
          for (final d in egyptianDenominations)
            d.piasters: _countOf(d.piasters),
        })
      : Fmt.parseEgp(_direct.text);

  Future<void> _submit(int expected) async {
    if (_busy) return;
    final counted = _counted;
    final diff = counted - expected;
    if (diff != 0 && _notes.text.trim().isEmpty) {
      setState(
        () => _error =
            'يوجد ${differenceLabelOf(diff)} ${Fmt.egp(diff.abs())} — اكتب السبب في الملاحظات',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final totals = await ref
          .read(shiftActionsProvider)
          .close(
            shiftId: widget.shift.id,
            countedCashPiasters: counted,
            notes: _notes.text,
          );
      if (mounted) Navigator.of(context).pop(totals);
    } on ShiftException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر إغلاق الوردية: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = ref.watch(shiftTotalsProvider(widget.shift.id)).value;
    final expected = totals?.expectedCashPiasters ?? 0;
    final counted = _counted;
    final diff = counted - expected;
    final diffColor = diff == 0
        ? AppColors.success
        : diff > 0
        ? AppColors.info
        : AppColors.danger;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.lock_outline, color: AppColors.danger),
          const SizedBox(width: 10),
          const Text('إغلاق الوردية'),
          const SizedBox(width: 10),
          Text(
            widget.shift.number,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 15,
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Text(
            'الكاشير: ${widget.shift.cashierName}',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 860,
        height: 580,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 310, child: _ExpectedSummary(totals: totals)),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        'جرد النقدية الفعلية بالدرج',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(value: true, label: Text('عدّ الفئات')),
                          ButtonSegment(
                            value: false,
                            label: Text('إدخال الإجمالي'),
                          ),
                        ],
                        selected: {_byDenominations},
                        onSelectionChanged: (s) =>
                            setState(() => _byDenominations = s.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _byDenominations
                        ? ListView(
                            children: [
                              for (final d in egyptianDenominations)
                                _denominationRow(d),
                            ],
                          )
                        : Align(
                            alignment: Alignment.topCenter,
                            child: TextField(
                              controller: _direct,
                              autofocus: true,
                              inputFormatters: moneyInputFormatters,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'إجمالي النقدية المعدودة',
                                suffixText: 'ج.م',
                                hintText: '0',
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: diffColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: diffColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'النقدية الفعلية',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                Fmt.egp(counted),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              differenceLabelOf(diff),
                              style: TextStyle(
                                fontSize: 12,
                                color: diffColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              Fmt.egp(diff.abs()),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: diffColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notes,
                    decoration: InputDecoration(
                      labelText: diff == 0
                          ? 'ملاحظات الإغلاق (اختياري)'
                          : 'سبب الفرق *',
                      isDense: true,
                    ),
                  ),
                  if (_error != null) FormErrorBox(_error!),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('رجوع'),
        ),
        FilledButton.icon(
          onPressed: _busy || totals == null ? null : () => _submit(expected),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.lock_outline),
          label: const Text('تأكيد إغلاق الوردية'),
        ),
      ],
    );
  }

  Widget _denominationRow(Denomination d) {
    final count = _countOf(d.piasters);
    final color = d.isCoin ? AppColors.warning : AppColors.success;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 96,
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(d.isCoin ? 999 : 8),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Text(
              Fmt.digits(d.label),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: color,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            '×',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            child: TextField(
              controller: _counts[d.piasters],
              inputFormatters: intInputFormatters,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(hintText: '0', isDense: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            '=',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
          ),
          const Spacer(),
          Text(
            count == 0 ? '—' : Fmt.egp(d.piasters * count),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: count == 0 ? AppColors.textMuted : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpectedSummary extends StatelessWidget {
  const _ExpectedSummary({required this.totals});
  final ShiftTotals? totals;

  @override
  Widget build(BuildContext context) {
    final t = totals;
    if (t == null) return const Center(child: CircularProgressIndicator());

    Widget row(String label, String value, {Color? color, bool big = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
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
                    fontSize: big ? 14 : 13,
                  ),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: color ?? AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: big ? 18 : 13.5,
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ملخص الوردية',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            row('عدد الفواتير', Fmt.number(t.invoices)),
            row('إجمالي المبيعات', Fmt.egp(t.salesPiasters)),
            row(
              'المرتجعات (${Fmt.number(t.returnsCount)})',
              '− ${Fmt.egp(t.refundPiasters)}',
              color: AppColors.danger,
            ),
            row('صافي المبيعات', Fmt.egp(t.netSalesPiasters), big: true),
            const Divider(height: 22),
            const Text(
              'حساب الدرج',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            row('الرصيد الافتتاحي', Fmt.egp(t.openingCashPiasters)),
            row(
              '+ مبيعات نقدية',
              Fmt.egp(t.cashSalesPiasters),
              color: AppColors.success,
            ),
            row(
              '− مرتجعات نقدية',
              Fmt.egp(t.cashRefundPiasters),
              color: AppColors.danger,
            ),
            row(
              '+ إيداعات',
              Fmt.egp(t.cashInPiasters),
              color: AppColors.success,
            ),
            row(
              '− مسحوبات ومصروفات',
              Fmt.egp(t.cashOutPiasters),
              color: AppColors.danger,
            ),
            const Divider(height: 22),
            row(
              'النقدية المتوقعة',
              Fmt.egp(t.expectedCashPiasters),
              big: true,
              color: AppColors.primary,
            ),
            const Divider(height: 22),
            const Text(
              'للمطابقة مع الماكينة والمحفظة',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            row(
              'صافي البطاقات',
              Fmt.egp(t.netCardPiasters),
              color: AppColors.info,
            ),
            row(
              'صافي المحافظ الإلكترونية',
              Fmt.egp(t.netWalletPiasters),
              color: const Color(0xFFA78BFA),
            ),
          ],
        ),
      ),
    );
  }
}
