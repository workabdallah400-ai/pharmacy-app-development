import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/shifts_dao.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../inventory/presentation/widgets/form_fields.dart';
import '../../application/shift_providers.dart';
import '../../domain/shift_models.dart';

/// يُستدعى قبل إتمام البيع: إن كان الإعداد يتطلب وردية ولا توجد وردية مفتوحة
/// نعرض فتح وردية فوراً. يُرجع true إذا أمكن المتابعة.
Future<bool> ensureShiftOpen(BuildContext context, WidgetRef ref) async {
  final settings = await ref.read(settingsProvider.future);
  if ((settings['require_open_shift'] ?? '1') != '1') return true;
  final shift = await ref.read(currentShiftProvider.future);
  if (shift != null) return true;
  if (!context.mounted) return false;

  final open = await confirmAction(
    context,
    title: 'لا توجد وردية مفتوحة',
    message:
        'يجب فتح وردية قبل إتمام البيع لضبط حساب النقدية بالدرج.\nهل تريد فتح وردية الآن؟',
    confirmLabel: 'فتح وردية',
  );
  if (!open || !context.mounted) return false;
  return showOpenShiftDialog(context);
}

// =============================================================================
//  فتح وردية
// =============================================================================

Future<bool> showOpenShiftDialog(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _OpenShiftDialog(),
  );
  return ok ?? false;
}

class _OpenShiftDialog extends ConsumerStatefulWidget {
  const _OpenShiftDialog();

  @override
  ConsumerState<_OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends ConsumerState<_OpenShiftDialog> {
  final _name = TextEditingController();
  final _cash = TextEditingController();
  final _notes = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDefaults();
  }

  /// اقتراح آخر اسم كاشير وآخر رصيد افتتاحي
  Future<void> _loadDefaults() async {
    final settings = await ref.read(settingsProvider.future);
    final last = await ref.read(databaseHelperProvider).lastOpeningCash();
    if (!mounted) return;
    setState(() {
      if (_name.text.isEmpty) _name.text = settings['last_cashier_name'] ?? '';
      if (_cash.text.isEmpty && last > 0) _cash.text = Fmt.editableAmount(last);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _cash.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(shiftActionsProvider)
          .open(
            cashierName: _name.text,
            openingCashPiasters: Fmt.parseEgp(_cash.text),
            notes: _notes.text,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ShiftException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر فتح الوردية: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.lock_open, color: AppColors.success),
          const SizedBox(width: 10),
          const Text('فتح وردية جديدة'),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'اسم الكاشير *',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _cash,
              inputFormatters: moneyInputFormatters,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'الرصيد الافتتاحي بالدرج (الفكة)',
                suffixText: 'ج.م',
                hintText: '0',
                helperText: 'المبلغ الموجود فعلياً في الدرج عند بدء الوردية',
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
            ),
            if (_error != null) FormErrorBox(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _submit,
          icon: const Icon(Icons.lock_open),
          label: const Text('فتح الوردية'),
        ),
      ],
    );
  }
}

// =============================================================================
//  إيداع / سحب نقدية
// =============================================================================

Future<bool> showCashMovementDialog(
  BuildContext context, {
  required int shiftId,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _CashMovementDialog(shiftId: shiftId),
  );
  return ok ?? false;
}

class _CashMovementDialog extends ConsumerStatefulWidget {
  const _CashMovementDialog({required this.shiftId});
  final int shiftId;

  @override
  ConsumerState<_CashMovementDialog> createState() =>
      _CashMovementDialogState();
}

class _CashMovementDialogState extends ConsumerState<_CashMovementDialog> {
  bool _isIn = false;
  String _reason = cashOutReasons.first;
  final _amount = TextEditingController();
  final _details = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _details.dispose();
    super.dispose();
  }

  void _setType(bool isIn) => setState(() {
    _isIn = isIn;
    _reason = (isIn ? cashInReasons : cashOutReasons).first;
    _error = null;
  });

  Future<void> _submit() async {
    if (_busy) return;
    final details = _details.text.trim();
    final reason = _reason == 'أخرى'
        ? details
        : (details.isEmpty ? _reason : '$_reason — $details');
    if (reason.isEmpty) {
      setState(() => _error = 'اكتب سبب الحركة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(shiftActionsProvider)
          .addMovement(
            shiftId: widget.shiftId,
            isIn: _isIn,
            amountPiasters: Fmt.parseEgp(_amount.text),
            reason: reason,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ShiftException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تسجيل الحركة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reasons = _isIn ? cashInReasons : cashOutReasons;
    final color = _isIn ? AppColors.success : AppColors.warning;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.swap_vert, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('إيداع أو سحب نقدية من الدرج'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.north_east),
                  label: Text('سحب / مصروف'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.south_west),
                  label: Text('إيداع'),
                ),
              ],
              selected: {_isIn},
              onSelectionChanged: (s) => _setType(s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              autofocus: true,
              inputFormatters: moneyInputFormatters,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: color,
              ),
              decoration: const InputDecoration(
                labelText: 'المبلغ',
                suffixText: 'ج.م',
                hintText: '0',
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in reasons)
                  ChoiceChip(
                    label: Text(r),
                    selected: _reason == r,
                    onSelected: (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _details,
              decoration: InputDecoration(
                labelText: _reason == 'أخرى' ? 'السبب *' : 'تفاصيل (اختياري)',
                hintText: _isIn
                    ? 'مثال: فكة من الخزنة'
                    : 'مثال: فاتورة المورد رقم 125',
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) FormErrorBox(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _submit,
          icon: Icon(_isIn ? Icons.south_west : Icons.north_east),
          label: Text(_isIn ? 'تسجيل الإيداع' : 'تسجيل السحب'),
        ),
      ],
    );
  }
}
