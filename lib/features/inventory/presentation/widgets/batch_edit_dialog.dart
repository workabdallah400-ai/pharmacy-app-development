import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/inventory_models.dart';
import 'form_fields.dart';
import 'supplier_return_dialog.dart';

/// حوار تعديل تشغيلة + جرد فعلي — يُرجع true عند الحفظ
Future<bool> showBatchEditDialog(
  BuildContext context, {
  required InventoryItem product,
  required BatchInfo batch,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BatchEditDialog(product: product, batch: batch),
  );
  return saved ?? false;
}

class _BatchEditDialog extends ConsumerStatefulWidget {
  const _BatchEditDialog({required this.product, required this.batch});
  final InventoryItem product;
  final BatchInfo batch;

  @override
  ConsumerState<_BatchEditDialog> createState() => _BatchEditDialogState();
}

class _BatchEditDialogState extends ConsumerState<_BatchEditDialog> {
  static const _reasons = [
    'جرد دوري',
    'عجز / فقد',
    'تلف أو كسر',
    'زيادة جرد',
    'تصحيح خطأ إدخال',
  ];

  late final TextEditingController _batchNo = TextEditingController(
    text: widget.batch.batchNumber,
  );
  late final TextEditingController _cost = TextEditingController(
    text: Fmt.editableAmount(widget.batch.costPiasters),
  );
  late final TextEditingController _units = TextEditingController(
    text: '${widget.batch.quantity ~/ widget.product.perUnit}',
  );
  late final TextEditingController _subUnits = TextEditingController(
    text: '${widget.batch.quantity % widget.product.perUnit}',
  );
  final _note = TextEditingController();

  late DateTime _expiry = widget.batch.expiry ?? DateTime.now();
  late int? _supplierId = widget.batch.supplierId;
  String _reason = _reasons.first;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_batchNo, _cost, _units, _subUnits, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _counted => DualQuantityField.total(
    units: _units,
    subUnits: _subUnits,
    perUnit: widget.product.perUnit,
  );
  int get _diff => _counted - widget.batch.quantity;

  bool get _infoChanged =>
      _batchNo.text.trim() != widget.batch.batchNumber ||
      DateFormatIso.of(_expiry) != widget.batch.expiryDate ||
      Fmt.parseEgp(_cost.text) != widget.batch.costPiasters ||
      _supplierId != widget.batch.supplierId;

  Future<void> _save() async {
    if (_saving) return;
    if (_batchNo.text.trim().isEmpty) {
      setState(() => _error = 'رقم التشغيلة مطلوب');
      return;
    }
    if (!_infoChanged && _diff == 0) {
      Navigator.of(context).pop(false);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final actions = ref.read(inventoryActionsProvider);
    try {
      if (_infoChanged) {
        await actions.updateBatchInfo(
          widget.batch.id,
          batchNumber: _batchNo.text,
          expiryDate: _expiry,
          costPiasters: Fmt.parseEgp(_cost.text),
          supplierId: _supplierId,
        );
      }
      if (_diff != 0) {
        final note = _note.text.trim();
        await actions.adjustBatch(
          widget.batch.id,
          newQuantity: _counted,
          reason: note.isEmpty ? _reason : '$_reason — $note',
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on InventoryValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final lookups = ref.watch(inventoryLookupsProvider).value;
    final nearDays = ref.watch(nearExpiryDaysProvider);
    final diff = _diff;
    final diffColor = diff == 0
        ? AppColors.textMuted
        : diff > 0
        ? AppColors.success
        : AppColors.danger;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.fact_check_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('تعديل التشغيلة والجرد'),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              p.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FormSectionTitle('بيانات التشغيلة', icon: Icons.tag),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _batchNo,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'رقم التشغيلة',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MoneyField(
                      controller: _cost,
                      label: 'تكلفة الـ${p.unitName}',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      initialValue: _supplierId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'المورد'),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('غير محدد'),
                        ),
                        for (final s
                            in lookups?.suppliers ?? const <LookupItem>[])
                          DropdownMenuItem<int?>(
                            value: s.id,
                            child: Text(
                              s.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _supplierId = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ExpiryPicker(
                value: _expiry,
                nearDays: nearDays,
                onChanged: (d) => setState(() => _expiry = d),
              ),
              const SizedBox(height: 18),

              const FormSectionTitle(
                'الجرد الفعلي',
                icon: Icons.inventory_2_outlined,
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: DualQuantityField(
                      unitsController: _units,
                      subUnitsController: _subUnits,
                      unitName: p.unitName,
                      subUnitName: p.hasSubUnit ? p.subUnitName : null,
                      perUnit: p.perUnit,
                      unitsLabel: 'الكمية الموجودة فعلياً',
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: diffColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: diffColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            'بالنظام: ${p.formatQuantity(widget.batch.quantity)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            diff == 0
                                ? 'لا يوجد فرق'
                                : '${diff > 0 ? 'زيادة' : 'عجز'} ${p.formatQuantity(diff.abs())}',
                            style: TextStyle(
                              color: diffColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (diff != 0) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in _reasons)
                      ChoiceChip(
                        label: Text(r),
                        selected: _reason == r,
                        onSelected: (_) => setState(() => _reason = r),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة (اختياري)',
                  ),
                ),
              ],
              if (_error != null) FormErrorBox(_error!),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.batch.supplierId != null && widget.batch.quantity > 0)
          TextButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    final done = await showSupplierReturnDialog(
                      context,
                      product: widget.product,
                      batch: widget.batch,
                    );
                    if (done && context.mounted) {
                      Navigator.of(context).pop(true);
                    }
                  },
            icon: const Icon(Icons.undo, size: 18),
            label: const Text('إرجاع للمورد'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(diff != 0 ? 'حفظ وتسجيل التسوية' : 'حفظ'),
        ),
      ],
    );
  }
}
