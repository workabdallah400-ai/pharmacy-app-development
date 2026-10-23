import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/inventory_models.dart';
import '../../domain/inventory_utils.dart';

/// فلاتر إدخال مشتركة
final moneyInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩٫]')),
];
final intInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩]')),
];

/// عنوان قسم داخل نموذج
class FormSectionTitle extends StatelessWidget {
  const FormSectionTitle(this.title, {super.key, this.icon, this.trailing});
  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
          ],
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider()),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// حقل مبلغ بالجنيه المصري
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.validator,
    this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      inputFormatters: moneyInputFormatters,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        suffixText: 'ج.م',
      ),
      validator: validator,
      onChanged: onChanged,
    );
  }
}

/// اختيار الصلاحية بالشهر والسنة (كما هي مطبوعة على العبوة)
/// القيمة المخزنة = آخر يوم في الشهر المختار
class ExpiryPicker extends StatelessWidget {
  const ExpiryPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.nearDays = 90,
  });

  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final int nearDays;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final years = [for (var y = now.year - 1; y <= now.year + 10; y++) y];
    if (!years.contains(value.year)) years.add(value.year);
    years.sort();

    final days = Fmt.daysUntil(DateFormatIso.of(value));
    final status = ExpiryStatus.of(days, nearDays: nearDays);

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: DropdownButtonFormField<int>(
            // initialValue لا يتحدث عند تغيّر القيمة من الخارج (مثل اكتشاف تشغيلة موجودة)
            // ← المفتاح يعيد بناء الحقل بالقيمة الجديدة
            key: ValueKey('expiry-m-${value.year}-${value.month}'),
            initialValue: value.month,
            decoration: const InputDecoration(labelText: 'شهر الانتهاء'),
            items: [
              for (var m = 1; m <= 12; m++)
                DropdownMenuItem(
                  value: m,
                  child: Text(
                    '${Fmt.digits(m.toString().padLeft(2, '0'))} — ${InventoryUtils.arabicMonths[m - 1]}',
                  ),
                ),
            ],
            onChanged: (m) {
              if (m != null) {
                onChanged(InventoryUtils.endOfMonth(value.year, m));
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: DropdownButtonFormField<int>(
            key: ValueKey('expiry-y-${value.year}-${value.month}'),
            initialValue: value.year,
            decoration: const InputDecoration(labelText: 'السنة'),
            items: [
              for (final y in years)
                DropdownMenuItem(value: y, child: Text(Fmt.digits('$y'))),
            ],
            onChanged: (y) {
              if (y != null) {
                onChanged(InventoryUtils.endOfMonth(y, value.month));
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 128,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: status.color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: status.color.withValues(alpha: 0.4)),
          ),
          child: Column(
            children: [
              Text(
                status.label,
                style: TextStyle(
                  color: status.color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              Text(
                days < 0
                    ? 'منذ ${Fmt.number(-days)} يوم'
                    : 'بعد ${Fmt.number(days)} يوم',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// تحويل تاريخ إلى YYYY-MM-DD
abstract final class DateFormatIso {
  static String of(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// إدخال كمية بالوحدتين (علب + شرائط) ← يُرجع الإجمالي بالوحدة الصغرى
class DualQuantityField extends StatelessWidget {
  const DualQuantityField({
    super.key,
    required this.unitsController,
    required this.subUnitsController,
    required this.unitName,
    required this.perUnit,
    this.subUnitName,
    this.onChanged,
    this.unitsLabel,
  });

  final TextEditingController unitsController;
  final TextEditingController subUnitsController;
  final String unitName;
  final String? subUnitName;
  final int perUnit;
  final VoidCallback? onChanged;
  final String? unitsLabel;

  bool get _hasSub => perUnit > 1 && subUnitName != null;

  /// الإجمالي بالوحدة الصغرى
  static int total({
    required TextEditingController units,
    required TextEditingController subUnits,
    required int perUnit,
  }) {
    final u = Fmt.parseInt(units.text) ?? 0;
    final s = Fmt.parseInt(subUnits.text) ?? 0;
    return u * perUnit + s;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: unitsController,
            inputFormatters: intInputFormatters,
            decoration: InputDecoration(
              labelText: unitsLabel ?? 'الكمية',
              suffixText: unitName,
            ),
            onChanged: (_) => onChanged?.call(),
          ),
        ),
        if (_hasSub) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '+',
              style: TextStyle(fontSize: 18, color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: TextFormField(
              controller: subUnitsController,
              inputFormatters: intInputFormatters,
              decoration: InputDecoration(
                labelText: 'فرط',
                suffixText: subUnitName,
                helperText: '$unitName = ${Fmt.number(perUnit)} $subUnitName',
              ),
              onChanged: (_) => onChanged?.call(),
            ),
          ),
        ],
      ],
    );
  }
}

/// حوار تأكيد عام
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'تأكيد',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Text(message, style: const TextStyle(height: 1.6)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          autofocus: true,
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// رسالة خطأ داخل نموذج
class FormErrorBox extends StatelessWidget {
  const FormErrorBox(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}
