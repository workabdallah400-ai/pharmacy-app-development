import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/inventory_models.dart';
import '../../domain/purchase_models.dart';
import 'form_fields.dart';
import 'product_picker_dialog.dart';

/// فتح نموذج فاتورة مشتريات جديدة (عدة أصناف من مورد واحد).
/// يعيد معرّف الفاتورة أو null عند الإلغاء.
Future<int?> showPurchaseInvoiceDialog(
  BuildContext context, {
  int? initialSupplierId,
}) {
  return showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _PurchaseInvoiceDialog(initialSupplierId: initialSupplierId),
  );
}

class _PurchaseInvoiceDialog extends ConsumerStatefulWidget {
  const _PurchaseInvoiceDialog({this.initialSupplierId});
  final int? initialSupplierId;

  @override
  ConsumerState<_PurchaseInvoiceDialog> createState() =>
      _PurchaseInvoiceDialogState();
}

class _LineDraft {
  _LineDraft({required this.product, required this.lastCost})
    : cost = TextEditingController(
        text: lastCost > 0 ? Fmt.editableAmount(lastCost) : '',
      ),
      expiry = TextEditingController(
        text: formatExpiryInput(
          DateTime(DateTime.now().year + 1, DateTime.now().month + 1, 0),
        ),
      );

  final InventoryItem product;
  final int lastCost;
  final TextEditingController batch = TextEditingController();
  final TextEditingController quantity = TextEditingController(text: '1');
  final TextEditingController bonus = TextEditingController();
  final TextEditingController cost;
  final TextEditingController expiry;

  int get qtySubUnits {
    final q = Fmt.parseInt(quantity.text) ?? 0;
    return q * product.perUnit;
  }

  int get bonusSubUnits => (Fmt.parseInt(bonus.text) ?? 0) * product.perUnit;

  int get lineTotal => purchaseLineTotal(
    costPiasters: Fmt.parseEgp(cost.text),
    quantitySubUnits: qtySubUnits,
    perUnit: product.perUnit,
  );

  void dispose() {
    batch.dispose();
    quantity.dispose();
    bonus.dispose();
    cost.dispose();
    expiry.dispose();
  }
}

class _PurchaseInvoiceDialogState
    extends ConsumerState<_PurchaseInvoiceDialog> {
  final _invoiceNumber = TextEditingController();
  final _notes = TextEditingController();
  final _paid = TextEditingController();

  final List<_LineDraft> _lines = [];
  int? _supplierId;
  late DateTime _date = DateTime.now();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _supplierId = widget.initialSupplierId;
    _invoiceNumber.text = _suggestedNumber();
  }

  String _suggestedNumber() {
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    return 'P-$stamp-$time';
  }

  @override
  void dispose() {
    _invoiceNumber.dispose();
    _notes.dispose();
    _paid.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  int get _total => _lines.fold(0, (s, l) => s + l.lineTotal);

  Future<void> _addProduct() async {
    final product = await showProductPickerDialog(
      context,
      title: 'إضافة صنف للفاتورة',
    );
    if (product == null || !mounted) return;
    if (_lines.any((l) => l.product.id == product.id)) {
      showAppSnack(
        context,
        'الصنف مضاف بالفعل في الفاتورة',
        kind: SnackKind.warning,
      );
      return;
    }
    final cost = await ref
        .read(databaseHelperProvider)
        .lastCostForProduct(product.id);
    if (!mounted) return;
    setState(() => _lines.add(_LineDraft(product: product, lastCost: cost)));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'تاريخ فاتورة المورد',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final lines = <PurchaseLineInput>[];
    for (final l in _lines) {
      final expiry = parseExpiryInput(l.expiry.text);
      final error = validatePurchaseLine(
        productId: l.product.id,
        batchNumber: l.batch.text,
        expiryText: l.expiry.text,
        quantity: l.qtySubUnits,
        costPiasters: Fmt.parseEgp(l.cost.text),
      );
      if (error != null || expiry == null) {
        setState(
          () => _error = '${l.product.name}: ${error ?? 'صلاحية غير صحيحة'}',
        );
        return;
      }
      lines.add(
        PurchaseLineInput(
          productId: l.product.id,
          batchNumber: l.batch.text,
          expiryDate: expiry,
          quantity: l.qtySubUnits,
          bonusQuantity: l.bonusSubUnits,
          costPiasters: Fmt.parseEgp(l.cost.text),
        ),
      );
    }
    if (_invoiceNumber.text.trim().isEmpty) {
      setState(() => _error = 'رقم فاتورة المورد مطلوب');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(inventoryActionsProvider)
          .createPurchaseInvoice(
            invoiceNumber: _invoiceNumber.text,
            invoiceDate: _date,
            lines: lines,
            supplierId: _supplierId,
            paidPiasters: Fmt.parseEgp(_paid.text),
            notes: _notes.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(id);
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
        _error = 'تعذّر حفظ الفاتورة: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final suppliers =
        ref.watch(inventoryLookupsProvider).value?.suppliers ??
        const <LookupItem>[];

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      title: Row(
        children: [
          const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('فاتورة مشتريات جديدة'),
          const Spacer(),
          Text(
            '${Fmt.number(_lines.length)} صنف • ${Fmt.egp(_total)}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 1100,
        height: 660,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<int?>(
                    initialValue: _supplierId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المورد',
                      prefixIcon: Icon(Icons.local_shipping_outlined, size: 20),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('بدون مورد'),
                      ),
                      for (final s in suppliers)
                        DropdownMenuItem<int?>(
                          value: s.id,
                          child: Text(s.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => _supplierId = v),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _invoiceNumber,
                    decoration: const InputDecoration(
                      labelText: 'رقم فاتورة المورد *',
                      prefixIcon: Icon(Icons.tag, size: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(Fmt.date(DateFormatIso.of(_date))),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 168,
                  child: MoneyField(
                    controller: _paid,
                    label: 'مدفوع الآن',
                    helper: _total > 0
                        ? 'المتبقي ${Fmt.egp((_total - Fmt.parseEgp(_paid.text)).clamp(0, _total))}'
                        : null,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _notes,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _addProduct,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة صنف'),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'التشغيلة والصلاحية إلزاميتان. البونص يُضاف للمخزون بلا تكلفة.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _ItemHeader(),
            const Divider(height: 10),
            Expanded(
              child: _lines.isEmpty
                  ? const Center(
                      child: Text(
                        'أضف أصناف الفاتورة — يمكنك مسح باركود الصنف مباشرة',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.builder(
                        itemCount: _lines.length,
                        itemBuilder: (context, i) => _LineRow(
                          line: _lines[i],
                          onChanged: () => setState(() {}),
                          onRemove: () {
                            setState(() => _lines.removeAt(i).dispose());
                          },
                        ),
                      ),
                    ),
            ),
            const Divider(height: 14),
            Row(
              children: [
                Text(
                  'الإجمالي: ${Fmt.egp(_total)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  'المدفوع: ${Fmt.egp(Fmt.parseEgp(_paid.text))}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  'المتبقي: ${Fmt.egp((_total - Fmt.parseEgp(_paid.text)).clamp(0, _total))}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                if (_error != null)
                  Flexible(
                    child: Text(
                      _error!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _busy || _lines.isEmpty ? null : _save,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : const Icon(Icons.save_outlined),
          label: Text(
            _busy ? 'جارِ الحفظ...' : 'حفظ الفاتورة (${Fmt.egp(_total)})',
          ),
        ),
      ],
    );
  }
}

class _ItemHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: AppColors.textMuted,
    );
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('الصنف', style: style)),
          SizedBox(width: 116, child: Text('التشغيلة *', style: style)),
          SizedBox(
            width: 106,
            child: Text('الصلاحية', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 64,
            child: Text('كمية', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 58,
            child: Text('بونص', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 92,
            child: Text(
              'سعر الشراء',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 84,
            child: Text('الإجمالي', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(width: 40),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    required this.line,
    required this.onChanged,
    required this.onRemove,
  });

  final _LineDraft line;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final cost = Fmt.parseEgp(line.cost.text);
    final qty = Fmt.parseInt(line.quantity.text) ?? 0;
    final total = line.lineTotal;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                Text(
                  '${line.product.unitName} = ${Fmt.number(line.product.perUnit)} '
                  '${line.product.subUnitName ?? 'وحدة'} • '
                  'رصيد ${Fmt.number(line.product.sellableQuantity)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 116,
            child: TextField(
              controller: line.batch,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'B123',
              ),
            ),
          ),
          SizedBox(
            width: 106,
            child: TextField(
              controller: line.expiry,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'MM/YYYY',
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: TextField(
              controller: line.quantity,
              textAlign: TextAlign.center,
              inputFormatters: intInputFormatters,
              decoration: const InputDecoration(isDense: true),
              onChanged: (_) => onChanged(),
            ),
          ),
          SizedBox(
            width: 58,
            child: TextField(
              controller: line.bonus,
              textAlign: TextAlign.center,
              inputFormatters: intInputFormatters,
              decoration: const InputDecoration(isDense: true, hintText: '0'),
            ),
          ),
          SizedBox(
            width: 92,
            child: TextField(
              controller: line.cost,
              textAlign: TextAlign.center,
              inputFormatters: moneyInputFormatters,
              decoration: const InputDecoration(
                isDense: true,
                hintText: '0.00',
              ),
              onChanged: (_) => onChanged(),
            ),
          ),
          SizedBox(
            width: 84,
            child: Text(
              Fmt.egp(total),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cost <= 0 || qty <= 0
                    ? AppColors.textMuted
                    : AppColors.textPrimary,
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: IconButton(
              tooltip: 'حذف البند',
              onPressed: onRemove,
              icon: const Icon(
                Icons.delete_outline,
                size: 18,
                color: AppColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
