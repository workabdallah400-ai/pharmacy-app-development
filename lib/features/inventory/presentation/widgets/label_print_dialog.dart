import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../sales/printing/print_preview_dialog.dart';
import '../../domain/inventory_models.dart';
import '../../printing/barcode_labels.dart';

/// حوار اختيار عدد الملصقات ومقاسها ثم المعاينة والطباعة.
Future<void> showLabelPrintDialog(BuildContext context, InventoryItem product) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LabelPrintDialog(product: product),
  );
}

class _LabelPrintDialog extends ConsumerStatefulWidget {
  const _LabelPrintDialog({required this.product});

  final InventoryItem product;

  @override
  ConsumerState<_LabelPrintDialog> createState() => _LabelPrintDialogState();
}

class _LabelPrintDialogState extends ConsumerState<_LabelPrintDialog> {
  LabelSize _size = LabelSize.medium;
  int _copies = 4;
  bool _showPrice = true;
  bool _showPharmacy = true;
  bool _busy = false;

  bool get _hasBarcode => (widget.product.barcode ?? '').trim().isNotEmpty;

  Future<void> _print() async {
    if (_busy || !_hasBarcode) return;
    setState(() => _busy = true);
    try {
      final settings = await ref.read(settingsProvider.future);
      final pharmacy = (settings['pharmacy_name'] ?? '').trim();
      final item = LabelItem(
        name: widget.product.name,
        barcode: widget.product.barcode!.trim(),
        pricePiasters: widget.product.sellPricePiasters,
        unitName: widget.product.unitName,
      );
      if (!mounted) return;
      await showPrintPreviewDialog(
        context,
        title: 'ملصقات — ${widget.product.name}',
        fileName: 'labels_${widget.product.id}_$_copies.pdf',
        initialFormat: 'a4',
        build: (_) => buildLabelsPdf(
          items: List<LabelItem>.filled(_copies, item),
          pharmacyName: pharmacy.isEmpty ? 'صيدليتي' : pharmacy,
          options: LabelSheetOptions(
            size: _size,
            showPrice: _showPrice,
            showPharmacyName: _showPharmacy,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.qr_code_2, color: AppColors.primary),
          SizedBox(width: 8),
          Text('طباعة ملصقات'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '${Fmt.egp(p.sellPricePiasters)} / ${p.unitName} · '
              '${Fmt.quantity(p.sellableQuantity, perUnit: p.perUnit, unitName: p.unitName, subUnitName: p.subUnitName)}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            if (!_hasBarcode) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  'هذا الصنف بدون باركود. أضف باركود (أو ولّد باركود داخلي) من '
                  'نموذج تعديل الصنف أولًا.',
                  style: TextStyle(fontSize: 12, color: AppColors.danger),
                ),
              ),
              const SizedBox(height: 16),
            ],
            DropdownButtonFormField<LabelSize>(
              initialValue: _size,
              decoration: const InputDecoration(
                labelText: 'مقاس الملصق',
                prefixIcon: Icon(Icons.straighten),
              ),
              items: [
                for (final s in LabelSize.values)
                  DropdownMenuItem(
                    value: s,
                    child: Text('${s.label} — ${s.description}'),
                  ),
              ],
              onChanged: (v) => setState(() => _size = v ?? _size),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'عدد الملصقات: ${Fmt.number(_copies)}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                IconButton.outlined(
                  onPressed: _copies > 1
                      ? () => setState(() => _copies--)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  onPressed: _copies < 200
                      ? () => setState(() => _copies++)
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _showPrice,
              title: const Text('إظهار السعر على الملصق'),
              onChanged: (v) => setState(() => _showPrice = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _showPharmacy,
              title: const Text('إظهار اسم الصيدلية'),
              onChanged: (v) => setState(() => _showPharmacy = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _hasBarcode && !_busy ? _print : null,
          icon: const Icon(Icons.print_outlined),
          label: const Text('معاينة وطباعة'),
        ),
      ],
    );
  }
}
