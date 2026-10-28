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
import 'quick_barcode_dialog.dart';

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
      discount = TextEditingController(),
      expiry = TextEditingController(
        text: formatExpiryInput(
          DateTime(DateTime.now().year + 1, DateTime.now().month + 1, 0),
        ),
      );

  InventoryItem product;
  final int lastCost;
  final TextEditingController batch = TextEditingController();
  final TextEditingController quantity = TextEditingController(text: '1');
  final TextEditingController bonus = TextEditingController();
  final TextEditingController cost;
  final TextEditingController discount;
  final TextEditingController expiry;

  int get qtySubUnits {
    final q = Fmt.parseInt(quantity.text) ?? 0;
    return q * product.perUnit;
  }

  int get bonusSubUnits => (Fmt.parseInt(bonus.text) ?? 0) * product.perUnit;

  double get discountPercent =>
      double.tryParse(discount.text.trim())?.clamp(0.0, 100.0) ?? 0.0;

  int get lineGrossTotal => purchaseLineGrossTotal(
    costPiasters: Fmt.parseEgp(cost.text),
    quantitySubUnits: qtySubUnits,
    perUnit: product.perUnit,
  );

  int get lineDiscountAmount => purchaseLineDiscountAmount(
    costPiasters: Fmt.parseEgp(cost.text),
    quantitySubUnits: qtySubUnits,
    perUnit: product.perUnit,
    discountPercent: discountPercent,
  );

  int get lineTotal => purchaseLineTotal(
    costPiasters: Fmt.parseEgp(cost.text),
    quantitySubUnits: qtySubUnits,
    perUnit: product.perUnit,
    discountPercent: discountPercent,
  );

  void dispose() {
    batch.dispose();
    quantity.dispose();
    bonus.dispose();
    cost.dispose();
    discount.dispose();
    expiry.dispose();
  }
}

class _PurchaseInvoiceDialogState
    extends ConsumerState<_PurchaseInvoiceDialog> {
  final _invoiceNumber = TextEditingController();
  final _notes = TextEditingController();
  final _paid = TextEditingController();
  final _invoiceDiscount = TextEditingController();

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
    _invoiceDiscount.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  int get _linesGross => _lines.fold(0, (s, l) => s + l.lineGrossTotal);
  int get _linesDiscount => _lines.fold(0, (s, l) => s + l.lineDiscountAmount);
  int get _linesSubtotal => _lines.fold(0, (s, l) => s + l.lineTotal);
  int get _invoiceDiscountPiasters => Fmt.parseEgp(_invoiceDiscount.text);
  int get _total =>
      (_linesSubtotal - _invoiceDiscountPiasters).clamp(0, 1 << 50);
  int get _paidPiasters => Fmt.parseEgp(_paid.text);
  int get _remaining => (_total - _paidPiasters).clamp(0, _total);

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

  Future<void> _editBarcode(_LineDraft line) async {
    final newCode = await showQuickBarcodeDialog(
      context,
      productId: line.product.id,
      productName: line.product.name,
      currentBarcode: line.product.barcode,
    );
    if (newCode != null && mounted) {
      setState(() {
        line.product = line.product.copyWith(
          barcode: newCode.isEmpty ? null : newCode,
        );
      });
    }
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
          discountPercent: l.discountPercent,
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
            discountPiasters: _invoiceDiscountPiasters,
            paidPiasters: _paidPiasters,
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
          Icon(Icons.receipt_long_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('فاتورة مشتريات جديدة'),
          const Spacer(),
          Text(
            '${Fmt.number(_lines.length)} صنف • ${Fmt.egp(_total)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 1140,
        height: 670,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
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
                SizedBox(
                  width: 190,
                  child: TextField(
                    controller: _invoiceNumber,
                    decoration: const InputDecoration(
                      labelText: 'رقم فاتورة المورد *',
                      prefixIcon: Icon(Icons.tag, size: 20),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(Fmt.date(DateFormatIso.of(_date))),
                ),
                SizedBox(
                  width: 150,
                  child: MoneyField(
                    controller: _invoiceDiscount,
                    label: 'خصم الفاتورة (ج.م)',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: MoneyField(
                    controller: _paid,
                    label: 'مدفوع الآن',
                    helper: _total > 0
                        ? 'المتبقي ${Fmt.egp(_remaining)}'
                        : null,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(
                  width: 200,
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
                Expanded(
                  child: Text(
                    'يدعم النظام: بونص مجاني (يُضاف للمخزون) • خصم % على الصنف • خصم إجمالي على الفاتورة • تعيين الباركود فوريًا.',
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
                  ? Center(
                      child: Text(
                        'أضف أصناف الفاتورة — يمكنك مسح باركود كل صنف مباشرة بجهاز الاسكانر',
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
                          onEditBarcode: () => _editBarcode(_lines[i]),
                        ),
                      ),
                    ),
            ),
            const Divider(height: 14),
            Row(
              children: [
                Text(
                  'إجمالي الأصناف: ${Fmt.egp(_linesGross)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (_linesDiscount > 0 || _invoiceDiscountPiasters > 0) ...[
                  const SizedBox(width: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'وفرت: ${Fmt.egp(_linesDiscount + _invoiceDiscountPiasters)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 14),
                Text(
                  'الصافي: ${Fmt.egp(_total)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'المدفوع: ${Fmt.egp(_paidPiasters)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'المتبقي: ${Fmt.egp(_remaining)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: _remaining > 0
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: _remaining > 0
                        ? AppColors.warning
                        : AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                if (_error != null)
                  Flexible(
                    child: Text(
                      _error!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.danger, fontSize: 12.5),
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
              ? SizedBox(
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
    final style = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: AppColors.textMuted,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('الصنف', style: style)),
          SizedBox(
            width: 80,
            child: Text('الباركود', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 104,
            child: Text(
              'التشغيلة *',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 96,
            child: Text('الصلاحية', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 58,
            child: Text('كمية', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 54,
            child: Text('بونص', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 84,
            child: Text(
              'سعر الشراء',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 62,
            child: Text('خصم %', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 84,
            child: Text('الصافي', style: style, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 36),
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
    required this.onEditBarcode,
  });

  final _LineDraft line;
  final VoidCallback onChanged;
  final VoidCallback onRemove;
  final VoidCallback onEditBarcode;

  @override
  Widget build(BuildContext context) {
    final cost = Fmt.parseEgp(line.cost.text);
    final qty = Fmt.parseInt(line.quantity.text) ?? 0;
    final total = line.lineTotal;
    final hasBarcode =
        line.product.barcode != null && line.product.barcode!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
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
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${line.product.unitName} = ${Fmt.number(line.product.perUnit)} '
                  '${line.product.subUnitName ?? 'وحدة'} • '
                  'رصيد ${Fmt.number(line.product.sellableQuantity)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 80,
            child: Center(
              child: hasBarcode
                  ? Tooltip(
                      message: 'تعديل الباركود: ${line.product.barcode}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: onEditBarcode,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            line.product.barcode!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontFamily: 'monospace',
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    )
                  : Tooltip(
                      message: 'مسح أو إدخال باركود العلبة',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(64, 28),
                        ),
                        onPressed: onEditBarcode,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.qr_code_scanner, size: 12),
                            SizedBox(width: 2),
                            Text('+ كود', style: TextStyle(fontSize: 10)),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          SizedBox(
            width: 104,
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
            width: 96,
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
            width: 58,
            child: TextField(
              controller: line.quantity,
              textAlign: TextAlign.center,
              inputFormatters: intInputFormatters,
              decoration: const InputDecoration(isDense: true),
              onChanged: (_) => onChanged(),
            ),
          ),
          SizedBox(
            width: 54,
            child: Tooltip(
              message: 'علب بونص مجانية تُضاف للمخزون بلا تكلفة',
              child: TextField(
                controller: line.bonus,
                textAlign: TextAlign.center,
                inputFormatters: intInputFormatters,
                decoration: const InputDecoration(isDense: true, hintText: '0'),
                onChanged: (_) => onChanged(),
              ),
            ),
          ),
          SizedBox(
            width: 84,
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
            width: 62,
            child: Tooltip(
              message: 'نسبة الخصم % على الصنف',
              child: TextField(
                controller: line.discount,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: '0%',
                  suffixText: '%',
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
          ),
          SizedBox(
            width: 84,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  Fmt.egp(total),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: cost <= 0 || qty <= 0
                        ? AppColors.textMuted
                        : AppColors.textPrimary,
                  ),
                ),
                if (line.discountPercent > 0)
                  Text(
                    'وفر ${Fmt.egp(line.lineDiscountAmount)}',
                    style: TextStyle(
                      fontSize: 9.5,
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 36,
            child: IconButton(
              tooltip: 'حذف البند',
              onPressed: onRemove,
              icon: Icon(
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
