import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/discount.dart';

/// حوار الخصم (لصنف أو للفاتورة)
/// يُرجع:
///   Discount     → تم التطبيق (Discount.none() = إزالة الخصم)
///   null         → إلغاء
Future<Discount?> showDiscountDialog(
  BuildContext context, {
  required String title,
  required int basePiasters,
  required Discount current,
  String? subtitle,
}) {
  return showDialog<Discount>(
    context: context,
    builder: (_) => _DiscountDialog(
      title: title,
      subtitle: subtitle,
      basePiasters: basePiasters,
      current: current,
    ),
  );
}

class _DiscountDialog extends StatefulWidget {
  const _DiscountDialog({
    required this.title,
    required this.basePiasters,
    required this.current,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final int basePiasters;
  final Discount current;

  @override
  State<_DiscountDialog> createState() => _DiscountDialogState();
}

class _DiscountDialogState extends State<_DiscountDialog> {
  late DiscountType _type;
  late final TextEditingController _controller;

  static const _quickPercents = [5, 10, 15, 20, 25];

  @override
  void initState() {
    super.initState();
    _type = widget.current.isNone ? DiscountType.percent : widget.current.type;
    _controller = TextEditingController(
      text: widget.current.isNone
          ? ''
          : Fmt.editableAmount(widget.current.value),
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Discount get _draft {
    final raw = Fmt.parseEgp(
      _controller.text,
    ); // ×100 للنوعين (قرش أو نقاط أساس)
    if (raw <= 0) return const Discount.none();
    return _type == DiscountType.amount
        ? Discount.amount(raw)
        : Discount.percent(raw);
  }

  String? get _error {
    if (_controller.text.trim().isEmpty) return null;
    final d = _draft;
    if (_type == DiscountType.percent && d.value > Discount.maxBasisPoints) {
      return 'النسبة لا يمكن أن تتجاوز 100%';
    }
    if (_type == DiscountType.amount && d.value > widget.basePiasters) {
      return 'الخصم أكبر من القيمة (${Fmt.egp(widget.basePiasters)})';
    }
    return null;
  }

  void _apply() {
    if (_error != null) return;
    Navigator.of(context).pop(_draft);
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final discountValue = draft.applyTo(widget.basePiasters);
    final error = _error;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.discount_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(widget.title)),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.subtitle != null) ...[
              Text(
                widget.subtitle!,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'القيمة قبل الخصم: ${Fmt.egp(widget.basePiasters)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            SegmentedButton<DiscountType>(
              showSelectedIcon: false,
              segments: [
                for (final t in DiscountType.values)
                  ButtonSegment(value: t, label: Text(t.label)),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩٫]')),
              ],
              decoration: InputDecoration(
                hintText: '0',
                suffixText: _type == DiscountType.amount ? 'ج.م' : '%',
                errorText: error,
              ),
              onSubmitted: (_) => _apply(),
            ),
            if (_type == DiscountType.percent) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in _quickPercents)
                    ActionChip(
                      label: Text(Fmt.percent(p * 100)),
                      onPressed: () => _controller.text = '$p',
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _previewRow(
                    'قيمة الخصم',
                    '− ${Fmt.egp(discountValue)}',
                    AppColors.warning,
                  ),
                  const SizedBox(height: 6),
                  _previewRow(
                    'الصافي بعد الخصم',
                    Fmt.egp(widget.basePiasters - discountValue),
                    AppColors.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        if (!widget.current.isNone)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(const Discount.none()),
            child: const Text('إزالة الخصم'),
          ),
        FilledButton(
          onPressed: error == null ? _apply : null,
          child: const Text('تطبيق الخصم'),
        ),
      ],
    );
  }

  Widget _previewRow(String label, String value, Color color) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: AppColors.textSecondary)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ],
    );
  }
}
