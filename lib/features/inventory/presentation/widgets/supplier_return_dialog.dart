import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../domain/inventory_models.dart';
import 'form_fields.dart';

/// إرجاع كمية من تشغيلة إلى المورد (منتهية/تالفة/زيادة) — تُخصم من المخزون
/// ومن مستحقات المورد.
Future<bool> showSupplierReturnDialog(
  BuildContext context, {
  required InventoryItem product,
  required BatchInfo batch,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SupplierReturnDialog(product: product, batch: batch),
  );
  return result ?? false;
}

class _SupplierReturnDialog extends ConsumerStatefulWidget {
  const _SupplierReturnDialog({required this.product, required this.batch});
  final InventoryItem product;
  final BatchInfo batch;

  @override
  ConsumerState<_SupplierReturnDialog> createState() =>
      _SupplierReturnDialogState();
}

class _SupplierReturnDialogState extends ConsumerState<_SupplierReturnDialog> {
  final _units = TextEditingController();
  final _subUnits = TextEditingController();
  final _reason = TextEditingController();
  late final TextEditingController _amount = TextEditingController(
    text: Fmt.editableAmount(widget.batch.costPiasters),
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _units.dispose();
    _subUnits.dispose();
    _reason.dispose();
    _amount.dispose();
    super.dispose();
  }

  int get _quantity => DualQuantityField.total(
    units: _units,
    subUnits: _subUnits,
    perUnit: widget.product.perUnit,
  );

  void _syncAmount() {
    final per = widget.product.perUnit;
    final value = per <= 0
        ? 0
        : (widget.batch.costPiasters * _quantity / per).round();
    _amount.text = Fmt.editableAmount(value);
  }

  Future<void> _submit() async {
    final quantity = _quantity;
    if (quantity <= 0) {
      setState(() => _error = 'أدخل الكمية المرتجعة');
      return;
    }
    if (quantity > widget.batch.quantity) {
      setState(() => _error = 'الكمية أكبر من المتاح في التشغيلة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(inventoryActionsProvider)
          .returnToSupplier(
            batchId: widget.batch.id,
            quantity: quantity,
            amountPiasters: Fmt.parseEgp(_amount.text),
            reason: _reason.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showAppSnack(
        context,
        'تم إرجاع ${Fmt.number(quantity)} وحدة للمورد وخصمها من المخزون',
        kind: SnackKind.success,
      );
    } on InventoryValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّر تسجيل المرتجع: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final batch = widget.batch;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.undo, color: AppColors.warning),
          SizedBox(width: 10),
          Text('إرجاع للمورد'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${product.name} — تشغيلة ${batch.batchNumber}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'المورد: ${batch.supplierName ?? 'غير محدد'} • المتاح ${Fmt.number(batch.quantity)} ${product.subUnitName ?? product.unitName}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            DualQuantityField(
              unitsController: _units,
              subUnitsController: _subUnits,
              unitName: product.unitName,
              subUnitName: product.subUnitName,
              perUnit: product.perUnit,
              unitsLabel: 'الكمية المرتجعة',
              onChanged: () {
                setState(_syncAmount);
              },
            ),
            const SizedBox(height: 12),
            MoneyField(
              controller: _amount,
              label: 'قيمة المرتجع (تُخصم من حساب المورد)',
              helper:
                  'محسوبة من سعر شراء التشغيلة — عدّلها إن اتفقت مع المورد على غير ذلك',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(
                labelText: 'السبب',
                hintText: 'منتهي الصلاحية / تالف / زيادة عن الحاجة',
              ),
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
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.undo),
          label: const Text('تأكيد الإرجاع'),
        ),
      ],
    );
  }
}
