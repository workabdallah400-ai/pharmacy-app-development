import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/database/sales_dao.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/money_math.dart';
import '../../application/sales_actions.dart';
import '../../application/sales_providers.dart';
import '../../domain/sales_models.dart';
import 'sales_badges.dart';

/// حوار المرتجع — يُرجع نتيجة المرتجع أو null عند الإلغاء
Future<ReturnResult?> showReturnDialog(BuildContext context, SaleDetails sale) {
  return showDialog<ReturnResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ReturnDialog(sale: sale),
  );
}

class _ReturnDialog extends ConsumerStatefulWidget {
  const _ReturnDialog({required this.sale});
  final SaleDetails sale;

  @override
  ConsumerState<_ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends ConsumerState<_ReturnDialog> {
  static const _reasons = [
    'تغيير العلاج من الطبيب',
    'خطأ في الصرف',
    'حساسية أو آثار جانبية',
    'العميل لم يعد يحتاجه',
    'عبوة تالفة',
    'أخرى',
  ];

  SaleDetails get sale => widget.sale;

  /// الكمية المرتجعة لكل بند (بالوحدة الصغرى)
  late final Map<int, int> _qty = {for (final l in sale.lines) l.id: 0};

  /// إعادة للمخزون؟ — افتراضياً لا للتشغيلات المنتهية
  late final Map<int, bool> _restock = {
    for (final l in sale.lines) l.id: !l.isBatchExpired,
  };

  late PaymentMethod _method = sale.paymentMethod;
  String _reason = _reasons.first;
  final _notes = TextEditingController();
  bool _override = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  int _refundOf(SaleLine l) => MoneyMath.refundFor(
    paid: l.paidPiasters,
    totalQty: l.quantity,
    alreadyReturned: l.returnedQuantity,
    quantity: _qty[l.id] ?? 0,
  );

  int get _totalRefund => sale.lines.fold(0, (s, l) => s + _refundOf(l));
  int get _selectedLines => _qty.values.where((q) => q > 0).length;

  void _setQty(SaleLine l, int q) => setState(() {
    _qty[l.id] = q.clamp(0, l.remainingQuantity).toInt();
    _error = null;
  });

  void _selectAll() => setState(() {
    for (final l in sale.lines) {
      _qty[l.id] = l.remainingQuantity;
    }
    _error = null;
  });

  void _clearAll() => setState(() {
    for (final l in sale.lines) {
      _qty[l.id] = 0;
    }
  });

  Future<void> _submit() async {
    if (_busy) return;
    if (_selectedLines == 0) {
      setState(() => _error = 'حدد الكمية المرتجعة لصنف واحد على الأقل');
      return;
    }
    final window = ref.read(returnWindowDaysProvider);
    if (sale.daysSinceSale > window && !_override) {
      setState(
        () =>
            _error = 'الفاتورة تجاوزت مهلة الاسترجاع — فعّل الاستثناء للمتابعة',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final note = _notes.text.trim();
      final result = await ref
          .read(salesActionsProvider)
          .processReturn(
            saleId: sale.id,
            lines: [
              for (final l in sale.lines)
                if ((_qty[l.id] ?? 0) > 0)
                  ReturnLineInput(
                    saleItemId: l.id,
                    quantity: _qty[l.id]!,
                    restock: _restock[l.id] ?? true,
                  ),
            ],
            refundMethod: _method,
            reason: _reason,
            notes: [
              if (note.isNotEmpty) note,
              if (_override)
                'استثناء من مهلة الاسترجاع (${Fmt.number(sale.daysSinceSale)} يوم)',
            ].join(' — '),
          );
      if (mounted) Navigator.of(context).pop(result);
    } on ReturnException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تسجيل المرتجع: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final window = ref.watch(returnWindowDaysProvider);
    final outOfWindow = sale.daysSinceSale > window;
    final total = _totalRefund;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _submit,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_busy) Navigator.of(context).pop();
        },
      },
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.assignment_return_outlined,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
            const Text('مرتجع من الفاتورة'),
            const SizedBox(width: 10),
            DocNumber(
              sale.invoiceNumber,
              style: const TextStyle(
                fontSize: 15,
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _busy ? null : _selectAll,
              icon: const Icon(Icons.select_all, size: 18),
              label: const Text('إرجاع الفاتورة كاملة'),
            ),
            if (_selectedLines > 0)
              TextButton(
                onPressed: _busy ? null : _clearAll,
                child: const Text('إلغاء التحديد'),
              ),
          ],
        ),
        content: SizedBox(
          width: 880,
          height: 600,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SaleInfo(sale: sale),
              if (outOfWindow) ...[
                const SizedBox(height: 10),
                _PolicyWarning(
                  days: sale.daysSinceSale,
                  window: window,
                  allowOverride: _override,
                  onChanged: (v) => setState(() {
                    _override = v;
                    _error = null;
                  }),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: [for (final l in sale.lines) _lineRow(l)],
                ),
              ),
              const Divider(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'سبب المرتجع',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final r in _reasons)
                              ChoiceChip(
                                label: Text(
                                  r,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                selected: _reason == r,
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => setState(() => _reason = r),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _notes,
                          decoration: const InputDecoration(
                            labelText: 'ملاحظات (اختياري)',
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  SizedBox(
                    width: 300,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'طريقة رد المبلغ',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SegmentedButton<PaymentMethod>(
                          showSelectedIcon: false,
                          segments: [
                            for (final m in PaymentMethod.values)
                              ButtonSegment(
                                value: m,
                                icon: Icon(m.icon, size: 18),
                                label: Text(m.shortLabel),
                              ),
                          ],
                          selected: {_method},
                          onSelectionChanged: (s) =>
                              setState(() => _method = s.first),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                'المبلغ المسترد للعميل',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                Fmt.egp(total),
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              Text(
                                '${Fmt.number(_selectedLines)} بند • المتاح للرد ${Fmt.egp(sale.refundablePiasters)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء (Esc)'),
          ),
          FilledButton.icon(
            onPressed: _busy || _selectedLines == 0 ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: AppColors.background,
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.assignment_return),
            label: Text('تأكيد المرتجع ورد ${Fmt.egp(total)} (Ctrl+Enter)'),
          ),
        ],
      ),
    );
  }

  Widget _lineRow(SaleLine l) {
    final q = _qty[l.id] ?? 0;
    final done = l.isFullyReturned;
    final restock = _restock[l.id] ?? true;
    final refund = _refundOf(l);

    return Opacity(
      opacity: done ? 0.45 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: q > 0 ? AppColors.primarySoft : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: q > 0
                ? AppColors.primary.withValues(alpha: 0.6)
                : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.productName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Text(
                        'تشغيلة ',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      DocNumber(
                        l.batchNumber,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '  •  صلاحية ${Fmt.expiry(l.expiryDate)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: l.isBatchExpired
                              ? AppColors.danger
                              : AppColors.textSecondary,
                        ),
                      ),
                      if (l.isBatchExpired)
                        const Text(
                          ' (منتهية)',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.danger,
                          ),
                        ),
                    ],
                  ),
                  Text(
                    'مباع ${l.formatQuantity(l.quantity)} بـ ${Fmt.egp(l.paidPiasters)}'
                    '${l.returnedQuantity > 0 ? '  •  مرتجع سابقاً ${l.formatQuantity(l.returnedQuantity)}' : ''}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (done)
              const Expanded(
                flex: 4,
                child: Text(
                  'تم إرجاعه بالكامل',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else ...[
              _Stepper(
                label: q == 0 ? '0' : l.formatQuantity(q),
                canAdd: q < l.remainingQuantity,
                canRemove: q > 0,
                onAdd: () => _setQty(l, q + 1),
                onRemove: () => _setQty(l, q - 1),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: q == l.remainingQuantity
                    ? null
                    : () => _setQty(l, l.remainingQuantity),
                child: const Text('الكل'),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 112,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: restock,
                      onChanged: (v) => setState(() => _restock[l.id] = v),
                    ),
                    Text(
                      restock ? 'يعاد للمخزون' : 'تالف — لا يعاد',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: restock ? AppColors.success : AppColors.danger,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(
              width: 110,
              child: Text(
                refund > 0 ? Fmt.egp(refund) : '—',
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: refund > 0 ? AppColors.primary : AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.canAdd,
    required this.canRemove,
    required this.onAdd,
    required this.onRemove,
  });

  final String label;
  final bool canAdd;
  final bool canRemove;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: canAdd ? onAdd : null,
            icon: const Icon(Icons.add),
          ),
          SizedBox(
            width: 118,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: canRemove ? onRemove : null,
            icon: const Icon(Icons.remove),
          ),
        ],
      ),
    );
  }
}

class _SaleInfo extends StatelessWidget {
  const _SaleInfo({required this.sale});
  final SaleDetails sale;

  @override
  Widget build(BuildContext context) {
    Widget item(String k, String v, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            k,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          Text(
            v,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          item(
            'تاريخ البيع',
            '${Fmt.date(DateUtils.dateOnly(sale.createdAt).toIso8601String())} (منذ ${Fmt.number(sale.daysSinceSale)} يوم)',
          ),
          item('العميل', sale.customerName ?? '—'),
          item('طريقة الدفع', sale.paymentMethod.label),
          item('إجمالي الفاتورة', Fmt.egp(sale.totalPiasters)),
          item(
            'مرتجع سابقاً',
            sale.returnedPiasters > 0 ? Fmt.egp(sale.returnedPiasters) : '—',
            color: sale.returnedPiasters > 0 ? AppColors.danger : null,
          ),
        ],
      ),
    );
  }
}

class _PolicyWarning extends StatelessWidget {
  const _PolicyWarning({
    required this.days,
    required this.window,
    required this.allowOverride,
    required this.onChanged,
  });
  final int days;
  final int window;
  final bool allowOverride;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: CheckboxListTile(
        value: allowOverride,
        onChanged: (v) => onChanged(v ?? false),
        activeColor: AppColors.warning,
        controlAffinity: ListTileControlAffinity.leading,
        dense: true,
        title: Text(
          'مرّ ${Fmt.number(days)} يوم على البيع — تتجاوز مهلة الاسترجاع (${Fmt.number(window)} يوم)',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'السماح بالمرتجع كاستثناء بموافقة الصيدلي المسؤول (يُسجل في ملاحظات المرتجع)',
        ),
      ),
    );
  }
}
