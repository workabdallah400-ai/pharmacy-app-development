import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/inventory_models.dart';
import '../../domain/inventory_utils.dart';
import 'form_fields.dart';

/// حوار استلام بضاعة — يُرجع عدد التشغيلات المستلمة (0 = إلغاء)
Future<int> showReceiveBatchDialog(
  BuildContext context, {
  InventoryItem? product,
}) async {
  final count = await showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ReceiveBatchDialog(initialProduct: product),
  );
  return count ?? 0;
}

class _ReceiveBatchDialog extends ConsumerStatefulWidget {
  const _ReceiveBatchDialog({this.initialProduct});
  final InventoryItem? initialProduct;

  @override
  ConsumerState<_ReceiveBatchDialog> createState() =>
      _ReceiveBatchDialogState();
}

class _ReceiveBatchDialogState extends ConsumerState<_ReceiveBatchDialog> {
  final _formKey = GlobalKey<FormState>();
  final _batchNo = TextEditingController();
  final _units = TextEditingController();
  final _subUnits = TextEditingController();
  final _bonus = TextEditingController();
  final _cost = TextEditingController();
  final _reference = TextEditingController();
  final _batchFocus = FocusNode();

  InventoryItem? _product;
  List<InventoryItem> _allProducts = const [];
  int? _supplierId;
  DateTime _expiry = InventoryUtils.endOfMonth(
    DateTime.now().year + 2,
    DateTime.now().month,
  );

  BatchInfo? _existingBatch;
  Timer? _batchLookup;

  bool _saving = false;
  String? _error;
  int _receivedCount = 0;
  int _pickerResetKey = 0;

  @override
  void initState() {
    super.initState();
    _product = widget.initialProduct;
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    final rows = await ref.read(databaseHelperProvider).getInventory();
    if (mounted) {
      setState(() => _allProducts = rows.map(InventoryItem.fromRow).toList());
    }
  }

  @override
  void dispose() {
    _batchLookup?.cancel();
    for (final c in [_batchNo, _units, _subUnits, _bonus, _cost, _reference]) {
      c.dispose();
    }
    _batchFocus.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  //  الحسابات
  // ---------------------------------------------------------------------------

  int get _per => _product?.perUnit ?? 1;

  /// الكمية المدفوعة بالوحدة الصغرى
  int get _paidQty => DualQuantityField.total(
    units: _units,
    subUnits: _subUnits,
    perUnit: _per,
  );

  /// البونص (هدية الموزع) بالوحدة الكبرى
  int get _bonusQty => (Fmt.parseInt(_bonus.text) ?? 0) * _per;

  int get _totalQty => _paidQty + _bonusQty;

  int get _costPerUnit => Fmt.parseEgp(_cost.text);

  /// التكلفة الفعلية للوحدة الكبرى بعد توزيع البونص
  int get _effectiveCost => _totalQty == 0
      ? _costPerUnit
      : (_costPerUnit * _paidQty / _totalQty).round();

  /// إجمالي قيمة البند في فاتورة المورد
  int get _lineValue => (_costPerUnit * _paidQty / _per).round();

  // ---------------------------------------------------------------------------
  //  التشغيلة الموجودة
  // ---------------------------------------------------------------------------

  void _onBatchChanged(String value) {
    _batchLookup?.cancel();
    _batchLookup = Timer(const Duration(milliseconds: 300), () async {
      final p = _product;
      if (p == null || value.trim().isEmpty) {
        if (mounted) setState(() => _existingBatch = null);
        return;
      }
      final row = await ref.read(databaseHelperProvider).findBatch(p.id, value);
      if (!mounted) return;
      setState(() {
        _existingBatch = row == null ? null : BatchInfo.fromRow(row);
        final exp = _existingBatch?.expiry;
        if (exp != null) _expiry = exp; // نفس التشغيلة = نفس الصلاحية عادةً
        if (_existingBatch != null && _cost.text.isEmpty) {
          _cost.text = Fmt.editableAmount(_existingBatch!.costPiasters);
        }
      });
    });
  }

  // ---------------------------------------------------------------------------
  //  الحفظ
  // ---------------------------------------------------------------------------

  Future<void> _save({required bool another}) async {
    if (_saving) return;
    setState(() => _error = null);

    final p = _product;
    if (p == null) {
      setState(() => _error = 'اختر الصنف أولاً');
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_paidQty <= 0) {
      setState(() => _error = 'أدخل الكمية المستلمة');
      return;
    }

    final days = Fmt.daysUntil(DateFormatIso.of(_expiry));
    if (days < 0) {
      setState(() => _error = 'لا يمكن استلام تشغيلة منتهية الصلاحية');
      return;
    }
    final nearDays = ref.read(nearExpiryDaysProvider);
    if (days <= nearDays) {
      final ok = await confirmAction(
        context,
        title: 'صلاحية قصيرة',
        message:
            'هذه التشغيلة تنتهي بعد ${Fmt.number(days)} يوم فقط.\n'
            'هل تريد استلامها رغم ذلك؟ (يُنصح بالتأكد من سياسة المرتجعات مع المورد)',
        confirmLabel: 'استلام على أي حال',
      );
      if (!ok || !mounted) return;
    }

    setState(() => _saving = true);
    try {
      final ref0 = _reference.text.trim();
      final bonusNote = _bonusQty > 0
          ? ' (بونص ${p.formatQuantity(_bonusQty)})'
          : '';
      await ref
          .read(inventoryActionsProvider)
          .receiveBatch(
            productId: p.id,
            batchNumber: _batchNo.text,
            expiryDate: _expiry,
            quantity: _totalQty,
            costPiasters: _effectiveCost,
            supplierId: _supplierId,
            reference: ref0.isEmpty
                ? 'استلام تشغيلة ${_batchNo.text.trim()}$bonusNote'
                : 'فاتورة مورد $ref0$bonusNote',
          );
      _receivedCount++;
      if (!mounted) return;

      if (another) {
        showAppSnack(
          context,
          'تم استلام ${p.formatQuantity(_totalQty)} من "${p.name}" — أدخل الصنف التالي',
          kind: SnackKind.success,
        );
        // نحتفظ بالمورد ورقم الفاتورة — ونمسح بيانات الصنف
        setState(() {
          _product = widget.initialProduct;
          _existingBatch = null;
          _pickerResetKey++;
          for (final c in [_batchNo, _units, _subUnits, _bonus, _cost]) {
            c.clear();
          }
        });
        _loadProducts();
      } else {
        Navigator.of(context).pop(_receivedCount);
      }
    } on InventoryValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر الاستلام: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addSupplier() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة مورد جديد'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'اسم المورد / شركة التوزيع',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                textDirection: TextDirection.ltr,
                inputFormatters: intInputFormatters,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف (اختياري)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    final phone = phoneCtrl.text;
    nameCtrl.dispose();
    phoneCtrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final id = await ref
          .read(inventoryActionsProvider)
          .addSupplier(name, phone: phone);
      await ref.read(inventoryLookupsProvider.future);
      if (mounted) setState(() => _supplierId = id);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  // ---------------------------------------------------------------------------
  //  الواجهة
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final lookups = ref.watch(inventoryLookupsProvider).value;
    final nearDays = ref.watch(nearExpiryDaysProvider);
    final p = _product;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _save(another: false),
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
            _save(another: true),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_saving) Navigator.of(context).pop(_receivedCount);
        },
      },
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.local_shipping_outlined, color: AppColors.primary),
            const SizedBox(width: 10),
            const Text('استلام بضاعة'),
            const Spacer(),
            if (_receivedCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'تم استلام ${Fmt.number(_receivedCount)} بند',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        content: SizedBox(
          width: 760,
          child: lookups == null
              ? const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                )
              : Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ---------------- فاتورة المورد ----------------
                        const FormSectionTitle(
                          'بيانات فاتورة المورد',
                          icon: Icons.receipt_outlined,
                        ),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<int?>(
                                key: ValueKey(
                                  'supplier-$_supplierId-${lookups.suppliers.length}',
                                ),
                                initialValue: _supplierId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'المورد / شركة التوزيع',
                                ),
                                items: [
                                  const DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text('غير محدد'),
                                  ),
                                  for (final s in lookups.suppliers)
                                    DropdownMenuItem<int?>(
                                      value: s.id,
                                      child: Text(
                                        s.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _supplierId = v),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton.filledTonal(
                              tooltip: 'إضافة مورد جديد',
                              onPressed: _addSupplier,
                              icon: const Icon(Icons.person_add_alt_1_outlined),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _reference,
                                decoration: const InputDecoration(
                                  labelText: 'رقم فاتورة المورد',
                                  hintText: 'اختياري',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // ---------------- الصنف ----------------
                        const FormSectionTitle(
                          'الصنف والتشغيلة',
                          icon: Icons.medication_outlined,
                        ),
                        if (widget.initialProduct != null)
                          _SelectedProductCard(product: widget.initialProduct!)
                        else
                          _ProductPicker(
                            key: ValueKey(_pickerResetKey),
                            products: _allProducts,
                            selected: p,
                            onSelected: (item) {
                              setState(() {
                                _product = item;
                                _existingBatch = null;
                              });
                              _batchFocus.requestFocus();
                              if (_batchNo.text.isNotEmpty) {
                                _onBatchChanged(_batchNo.text);
                              }
                            },
                          ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _batchNo,
                          focusNode: _batchFocus,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'رقم التشغيلة (Batch / Lot) *',
                            prefixIcon: Icon(Icons.tag),
                          ),
                          validator: (v) => (v?.trim().isEmpty ?? true)
                              ? 'رقم التشغيلة مطلوب'
                              : null,
                          onChanged: _onBatchChanged,
                        ),
                        if (_existingBatch != null && p != null)
                          _ExistingBatchNote(
                            batch: _existingBatch!,
                            product: p,
                          ),
                        const SizedBox(height: 12),
                        ExpiryPicker(
                          value: _expiry,
                          nearDays: nearDays,
                          onChanged: (d) => setState(() => _expiry = d),
                        ),
                        const SizedBox(height: 18),

                        // ---------------- الكمية والتكلفة ----------------
                        const FormSectionTitle(
                          'الكمية والتكلفة',
                          icon: Icons.calculate_outlined,
                        ),
                        if (p == null)
                          const Text(
                            'اختر الصنف لإدخال الكمية',
                            style: TextStyle(color: AppColors.textMuted),
                          )
                        else ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 3,
                                child: DualQuantityField(
                                  unitsController: _units,
                                  subUnitsController: _subUnits,
                                  unitName: p.unitName,
                                  subUnitName: p.hasSubUnit
                                      ? p.subUnitName
                                      : null,
                                  perUnit: p.perUnit,
                                  unitsLabel: 'الكمية المدفوعة',
                                  onChanged: () => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                  controller: _bonus,
                                  inputFormatters: intInputFormatters,
                                  decoration: InputDecoration(
                                    labelText: 'بونص',
                                    suffixText: p.unitName,
                                    helperText: 'هدية الموزع',
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: MoneyField(
                                  controller: _cost,
                                  label: 'سعر الشراء للـ${p.unitName}',
                                  validator: (v) => Fmt.parseEgp(v ?? '') <= 0
                                      ? 'أدخل التكلفة'
                                      : null,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _CostSummary(
                            product: p,
                            totalQty: _totalQty,
                            bonusQty: _bonusQty,
                            effectiveCost: _effectiveCost,
                            lineValue: _lineValue,
                          ),
                        ],
                        if (_error != null) FormErrorBox(_error!),
                      ],
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: _saving
                ? null
                : () => Navigator.of(context).pop(_receivedCount),
            child: Text(_receivedCount > 0 ? 'إنهاء (Esc)' : 'إلغاء (Esc)'),
          ),
          if (widget.initialProduct == null)
            OutlinedButton.icon(
              onPressed: _saving ? null : () => _save(another: true),
              icon: const Icon(Icons.playlist_add),
              label: const Text('حفظ واستلام صنف آخر (Ctrl+Enter)'),
            ),
          FilledButton.icon(
            onPressed: _saving ? null : () => _save(another: false),
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.onPrimary,
                    ),
                  )
                : const Icon(Icons.download_done),
            label: const Text('استلام (Ctrl+S)'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
//  مكونات داخلية
// =============================================================================

class _ProductPicker extends StatelessWidget {
  const _ProductPicker({
    super.key,
    required this.products,
    required this.selected,
    required this.onSelected,
  });

  final List<InventoryItem> products;
  final InventoryItem? selected;
  final ValueChanged<InventoryItem> onSelected;

  @override
  Widget build(BuildContext context) {
    return Autocomplete<InventoryItem>(
      displayStringForOption: (p) => p.name,
      optionsBuilder: (value) {
        final q = value.text.trim();
        if (q.isEmpty) return products.take(20);
        return products.where(
          (p) =>
              p.name.contains(q) ||
              (p.genericName?.contains(q) ?? false) ||
              p.barcode == q,
        );
      },
      onSelected: onSelected,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) {
        return TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'الصنف *',
            hintText: 'ابحث بالاسم أو المادة الفعالة أو امسح الباركود',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: selected == null
                ? null
                : const Icon(Icons.check_circle, color: AppColors.success),
          ),
          onSubmitted: (_) => onSubmit(),
        );
      },
      optionsViewBuilder: (context, onSelect, options) {
        return Align(
          alignment: AlignmentDirectional.topStart,
          child: Material(
            color: AppColors.surfaceAlt,
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, maxWidth: 712),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, i) {
                  final p = options.elementAt(i);
                  return ListTile(
                    dense: true,
                    onTap: () => onSelect(p),
                    leading: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: p.categoryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    title: Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(p.genericName ?? p.categoryName ?? ''),
                    trailing: Text(
                      p.formatQuantity(p.sellableQuantity),
                      style: TextStyle(color: p.stockLevel.color, fontSize: 12),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SelectedProductCard extends StatelessWidget {
  const _SelectedProductCard({required this.product});
  final InventoryItem product;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.medication, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'الرصيد الحالي: ${product.formatQuantity(product.sellableQuantity)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            Fmt.egp(product.sellPricePiasters),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _ExistingBatchNote extends StatelessWidget {
  const _ExistingBatchNote({required this.batch, required this.product});
  final BatchInfo batch;
  final InventoryItem product;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.merge_type, color: AppColors.info),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'التشغيلة موجودة مسبقاً (الرصيد ${product.formatQuantity(batch.quantity)} — '
              'صلاحية ${Fmt.expiry(batch.expiryDate)}). '
              'سيتم دمج الكمية الجديدة معها وتحديث الصلاحية والتكلفة.',
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _CostSummary extends StatelessWidget {
  const _CostSummary({
    required this.product,
    required this.totalQty,
    required this.bonusQty,
    required this.effectiveCost,
    required this.lineValue,
  });

  final InventoryItem product;
  final int totalQty;
  final int bonusQty;
  final int effectiveCost;
  final int lineValue;

  @override
  Widget build(BuildContext context) {
    final price = product.sellPricePiasters;
    final margin = InventoryUtils.marginBasisPoints(
      cost: effectiveCost,
      price: price,
    );
    final marginColor = effectiveCost <= 0
        ? AppColors.textMuted
        : margin < 0
        ? AppColors.danger
        : margin < 1000
        ? AppColors.warning
        : AppColors.success;

    Widget tile(String label, String value, {Color? color}) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          tile(
            'إجمالي الوارد',
            totalQty > 0 ? product.formatQuantity(totalQty) : '—',
            color: AppColors.primary,
          ),
          tile(
            'التكلفة الفعلية',
            effectiveCost > 0 ? Fmt.egp(effectiveCost) : '—',
            color: bonusQty > 0 ? AppColors.secondary : null,
          ),
          tile('سعر الجمهور', Fmt.egp(price)),
          tile(
            'هامش الربح',
            effectiveCost > 0 ? Fmt.percent(margin) : '—',
            color: marginColor,
          ),
          tile('قيمة البند', lineValue > 0 ? Fmt.egp(lineValue) : '—'),
        ],
      ),
    );
  }
}
