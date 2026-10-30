import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/drug_image_resolver.dart';
import '../../../../core/utils/formatters.dart';
import '../../../users/application/users_providers.dart';
import '../../../users/domain/user_models.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/drug_catalog.dart';
import '../../domain/inventory_models.dart';
import '../../domain/inventory_utils.dart';
import 'drug_catalog_dialog.dart';
import 'form_fields.dart';

/// حوار إضافة / تعديل صنف — يُرجع معرّف الصنف المحفوظ أو null عند الإلغاء
Future<int?> showProductFormDialog(
  BuildContext context, {
  InventoryItem? product,
}) {
  return showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProductFormDialog(product: product),
  );
}

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({this.product});
  final InventoryItem? product;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _name;
  late final TextEditingController _generic;
  late final TextEditingController _manufacturer;
  late final TextEditingController _barcode;
  late final TextEditingController _perUnit;
  late final TextEditingController _price;
  late final TextEditingController _subUnitPrice;
  late final TextEditingController _reorder;
  String? _imagePath;

  int? _categoryId;
  int? _unitId;
  int? _subUnitId;
  bool _allowSubSale = true;
  bool _rx = false;
  bool _active = true;

  // ---------------- الرصيد الافتتاحي (للأصناف الجديدة فقط) ----------------
  bool _withOpening = false;
  final _openBatch = TextEditingController(
    text: InventoryUtils.openingBatchNumber(),
  );
  final _openUnits = TextEditingController();
  final _openSubUnits = TextEditingController();
  final _openCost = TextEditingController();
  DateTime _openExpiry = InventoryUtils.endOfMonth(
    DateTime.now().year + 2,
    DateTime.now().month,
  );
  int? _openSupplierId;

  bool _saving = false;
  String? _error;

  bool get _isNew => widget.product == null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _generic = TextEditingController(text: p?.genericName ?? '');
    _manufacturer = TextEditingController(text: p?.manufacturer ?? '');
    _barcode = TextEditingController(text: p?.barcode ?? '');
    _perUnit = TextEditingController(text: '${p?.perUnit ?? 1}');
    _price = TextEditingController(
      text: p == null ? '' : Fmt.editableAmount(p.sellPricePiasters),
    );
    final initialSub =
        p?.subUnitPricePiasters ??
        (p != null && p.perUnit > 1
            ? (p.sellPricePiasters / p.perUnit).round()
            : null);
    _subUnitPrice = TextEditingController(
      text: initialSub != null && initialSub > 0
          ? Fmt.editableAmount(initialSub)
          : '',
    );
    _reorder = TextEditingController(
      text: p == null ? '0' : '${(p.reorderLevel / p.perUnit).ceil()}',
    );
    _imagePath = p?.imagePath;
    _categoryId = p?.categoryId;
    _unitId = p?.unitId;
    _subUnitId = p?.hasSubUnit == true ? p!.subUnitId : null;
    _allowSubSale = p?.allowSubUnitSale ?? true;
    _rx = p?.requiresPrescription ?? false;
    _active = p?.isActive ?? true;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _generic,
      _manufacturer,
      _barcode,
      _perUnit,
      _price,
      _subUnitPrice,
      _reorder,
      _openBatch,
      _openUnits,
      _openSubUnits,
      _openCost,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  //  قيم محسوبة
  // ---------------------------------------------------------------------------

  int get _perUnitValue =>
      _subUnitId == null ? 1 : (Fmt.parseInt(_perUnit.text) ?? 1);
  int get _pricePiasters => Fmt.parseEgp(_price.text);

  String _unitName(InventoryLookups l, int? id) =>
      l.units.where((u) => u.id == id).map((u) => u.name).firstOrNull ?? 'وحدة';

  void _onBoxPriceChanged(String v) {
    final boxPiasters = Fmt.parseEgp(v);
    final per = _perUnitValue;
    if (_subUnitId != null && per > 1 && boxPiasters > 0) {
      final stripPiasters = (boxPiasters / per).round();
      _subUnitPrice.text = Fmt.editableAmount(stripPiasters);
    }
    setState(() {});
  }

  void _onStripPriceChanged(String v) {
    final stripPiasters = Fmt.parseEgp(v);
    final per = _perUnitValue;
    if (_subUnitId != null && per > 1 && stripPiasters > 0) {
      final boxPiasters = stripPiasters * per;
      _price.text = Fmt.editableAmount(boxPiasters);
    }
    setState(() {});
  }

  void _onPerUnitChanged(String v) {
    final per = Fmt.parseInt(v) ?? 1;
    final boxPiasters = Fmt.parseEgp(_price.text);
    if (_subUnitId != null && per > 1 && boxPiasters > 0) {
      final stripPiasters = (boxPiasters / per).round();
      _subUnitPrice.text = Fmt.editableAmount(stripPiasters);
    }
    setState(() {});
  }

  Future<void> _pickImage() async {
    try {
      const typeGroup = XTypeGroup(
        label: 'images',
        extensions: ['jpg', 'png', 'jpeg', 'webp'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file != null && mounted) {
        setState(() => _imagePath = file.path);
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  //  دليل الأدوية
  // ---------------------------------------------------------------------------

  /// اقتراح الوحدة المناسبة حسب شكل الدواء (للأصناف الجديدة فقط).

  Future<void> _pickFromCatalog() async {
    final entry = await showDrugCatalogDialog(context);
    if (entry == null || !mounted) return;
    final lookups = ref.read(inventoryLookupsProvider).value;

    setState(() {
      _name.text = entry.arabicName;
      _generic.text = entry.genericLine;

      final category = lookups?.categories
          .where((c) => c.name == entry.category)
          .firstOrNull;
      if (category != null) _categoryId = category.id;

      if (_isNew && _unitId == null) {
        final suggested = suggestedUnitName(entry.form);
        if (suggested != null) {
          _unitId = lookups?.units
              .where((u) => u.name == suggested)
              .map((u) => u.id)
              .firstOrNull;
        }
      }
      final isBox = lookups != null && _unitName(lookups, _unitId) == 'علبة';
      if (isBox) {
        final stripId = lookups.units
            .where((u) => u.name == 'شريط')
            .map((u) => u.id)
            .firstOrNull;
        if (stripId != null) _subUnitId = stripId;
        _perUnit.text = '${detectStripsPerBox(entry.arabicName)}';
        _allowSubSale = true;
      }
    });
  }

  // ---------------------------------------------------------------------------
  //  الحفظ
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final per = _perUnitValue;
    final hasSub = _subUnitId != null && per > 1;
    final subUnitPrice =
        (hasSub && _allowSubSale && _subUnitPrice.text.trim().isNotEmpty)
        ? Fmt.parseEgp(_subUnitPrice.text)
        : (hasSub && _allowSubSale && _pricePiasters > 0
              ? (_pricePiasters / per).round()
              : null);

    final draft = ProductDraft(
      id: widget.product?.id,
      name: _name.text,
      genericName: _generic.text,
      manufacturer: _manufacturer.text,
      barcode: _barcode.text,
      categoryId: _categoryId,
      unitId: _unitId!,
      subUnitId: _subUnitId,
      perUnit: per,
      sellPricePiasters: _pricePiasters,
      subUnitPricePiasters: subUnitPrice,
      imagePath: _imagePath,
      allowSubUnitSale: _allowSubSale,
      reorderLevel: (Fmt.parseInt(_reorder.text) ?? 0) * per,
      requiresPrescription: _rx,
      isActive: _active,
    );

    OpeningBatch? opening;
    if (_isNew && _withOpening) {
      final qty = DualQuantityField.total(
        units: _openUnits,
        subUnits: _openSubUnits,
        perUnit: per,
      );
      if (qty <= 0) {
        setState(() => _error = 'أدخل كمية الرصيد الافتتاحي أو ألغِ تفعيله');
        return;
      }
      if (Fmt.daysUntil(DateFormatIso.of(_openExpiry)) < 0) {
        setState(() => _error = 'لا يمكن إدخال رصيد افتتاحي منتهي الصلاحية');
        return;
      }
      opening = OpeningBatch(
        batchNumber: _openBatch.text.trim(),
        expiryDate: _openExpiry,
        quantity: qty,
        costPiasters: Fmt.parseEgp(_openCost.text),
        supplierId: _openSupplierId,
      );
    }

    setState(() => _saving = true);
    try {
      final id = await ref
          .read(inventoryActionsProvider)
          .saveProduct(draft, openingBatch: opening);
      if (mounted) Navigator.of(context).pop(id);
    } on InventoryValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ الصنف: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------------
  //  الواجهة
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final lookups = ref.watch(inventoryLookupsProvider).value;
    final nearDays = ref.watch(nearExpiryDaysProvider);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_saving) Navigator.of(context).pop();
        },
      },
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        title: Row(
          children: [
            Icon(
              _isNew ? Icons.add_box_outlined : Icons.edit_note,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
            Text(_isNew ? 'إضافة صنف جديد' : 'تعديل صنف'),
            if (!_isNew) ...[
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  widget.product!.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
        content: SizedBox(
          width: 780,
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
                        ..._basicSection(lookups),
                        ..._unitsSection(lookups),
                        ..._alertsSection(lookups),
                        if (_isNew) ..._openingSection(lookups, nearDays),
                        if (_error != null) FormErrorBox(_error!),
                      ],
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء (Esc)'),
          ),
          FilledButton.icon(
            onPressed: _saving || lookups == null ? null : _save,
            icon: _saving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.onPrimary,
                    ),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? 'جارِ الحفظ...' : 'حفظ الصنف (Ctrl+S)'),
          ),
        ],
      ),
    );
  }

  // ---------------- البيانات الأساسية ----------------
  List<Widget> _basicSection(InventoryLookups l) => [
    const FormSectionTitle(
      'البيانات الأساسية',
      icon: Icons.medication_outlined,
    ),
    Row(
      children: [
        Expanded(
          child: Text(
            'اكتب البيانات يدويًا، أو اختر صنفًا جاهزًا من دليل الأدوية '
            'الشائع في مصر (عربي + إنجليزي).',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: _saving ? null : _pickFromCatalog,
          icon: const Icon(Icons.menu_book_outlined, size: 18),
          label: const Text('اختيار من دليل الأدوية'),
        ),
      ],
    ),
    const SizedBox(height: 10),
    // معاينة وتعديل صورة الدواء (أوفلاين)
    Builder(
      builder: (context) {
        final imgProvider = DrugImageResolver.resolveImage(
          imagePath: _imagePath,
          productName: _name.text,
        );
        final hasCustom = _imagePath != null && _imagePath!.trim().isNotEmpty;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: imgProvider != null
                    ? Image(image: imgProvider, fit: BoxFit.contain)
                    : Icon(
                        Icons.medication_outlined,
                        size: 30,
                        color: AppColors.textMuted,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      imgProvider != null
                          ? (hasCustom
                                ? 'صورة مخصصة من الجهاز'
                                : 'صورة الدواء مدمجة أوفلاين في التطبيق')
                          : 'لا توجد صورة محددة',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'تظهر صورة العلبة في شاشة البيع وتعمل أوفلاين بالكامل داخل الصيدلية',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickImage,
                icon: const Icon(Icons.photo_library_outlined, size: 16),
                label: Text(
                  imgProvider != null ? 'تغيير الصورة' : 'إضافة صورة',
                ),
              ),
              if (hasCustom) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'إزالة الصورة المخصصة',
                  onPressed: _saving
                      ? null
                      : () => setState(() => _imagePath = ''),
                  icon: Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                    size: 20,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    ),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: TextFormField(
            controller: _name,
            autofocus: _isNew,
            decoration: const InputDecoration(
              labelText: 'الاسم التجاري *',
              hintText: 'مثال: بانادول اكسترا 24 قرص',
            ),
            validator: (v) =>
                (v?.trim().isEmpty ?? true) ? 'اسم الصنف مطلوب' : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: TextFormField(
            controller: _generic,
            decoration: const InputDecoration(
              labelText: 'المادة الفعالة',
              hintText: 'مثال: باراسيتامول',
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            controller: _barcode,
            textDirection: TextDirection.ltr,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Za-z\-]')),
            ],
            decoration: const InputDecoration(
              labelText: 'الباركود',
              hintText: 'امسح بجهاز القارئ أو اكتب يدويًا',
              prefixIcon: Icon(Icons.qr_code_2),
            ),
            onFieldSubmitted:
                (_) {}, // قارئ الباركود يرسل Enter — لا نحفظ تلقائياً
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextFormField(
            controller: _manufacturer,
            decoration: const InputDecoration(labelText: 'الشركة المنتجة'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<int?>(
            // إعادة البناء عند تغيير القيمة برمجيًا (اختيار من دليل الأدوية)
            key: ValueKey('category-$_categoryId'),
            initialValue: _categoryId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'التصنيف'),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('بدون تصنيف'),
              ),
              for (final c in l.categories)
                DropdownMenuItem<int?>(
                  value: c.id,
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: c.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _categoryId = v),
          ),
        ),
      ],
    ),
    const SizedBox(height: 18),
  ];

  // ---------------- الوحدات والتسعير ----------------
  List<Widget> _unitsSection(InventoryLookups l) {
    if (_unitId == null && _isNew) {
      final boxUnit = l.units.where((u) => u.name == 'علبة').firstOrNull;
      if (boxUnit != null) _unitId = boxUnit.id;
    }
    final isBox = _unitName(l, _unitId) == 'علبة';
    if (isBox && _subUnitId == null) {
      final strip = l.units.where((u) => u.name == 'شريط').firstOrNull;
      if (strip != null) {
        _subUnitId = strip.id;
        if ((Fmt.parseInt(_perUnit.text) ?? 1) < 2) {
          _perUnit.text = '${detectStripsPerBox(_name.text)}';
        }
        _allowSubSale = true;
      }
    }

    final per = _perUnitValue;
    final price = _pricePiasters;
    final hasSub = _subUnitId != null;
    final canPrice = ref.watch(authProvider).can(AppPermission.pricing);

    return [
      const FormSectionTitle('الوحدات والتسعير', icon: Icons.sell_outlined),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              // إعادة البناء عند الاقتراح التلقائي من دليل الأدوية
              key: ValueKey('unit-$_unitId'),
              initialValue: _unitId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الوحدة الكبرى *',
                hintText: 'علبة',
              ),
              items: [
                for (final u in l.units)
                  DropdownMenuItem(value: u.id, child: Text(u.name)),
              ],
              validator: (v) => v == null ? 'اختر الوحدة' : null,
              onChanged: (v) => setState(() {
                _unitId = v;
                final isBox = _unitName(l, v) == 'علبة';
                if (isBox) {
                  final strip = l.units
                      .where((u) => u.name == 'شريط')
                      .firstOrNull;
                  if (strip != null) _subUnitId = strip.id;
                  if ((Fmt.parseInt(_perUnit.text) ?? 1) < 2) {
                    _perUnit.text = '${detectStripsPerBox(_name.text)}';
                  }
                  _allowSubSale = true;
                  final pVal = _perUnitValue;
                  if (pVal > 1 && _pricePiasters > 0) {
                    _subUnitPrice.text = Fmt.editableAmount(
                      (_pricePiasters / pVal).round(),
                    );
                  }
                }
              }),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<int?>(
              key: ValueKey('sub-unit-$_subUnitId'),
              initialValue: _subUnitId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الوحدة الصغرى (تجزئة)',
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('بدون تجزئة', overflow: TextOverflow.ellipsis),
                ),
                for (final u in l.units)
                  DropdownMenuItem<int?>(
                    value: u.id,
                    child: Text(u.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              validator: (v) =>
                  v != null && v == _unitId ? 'يجب أن تختلف عن الكبرى' : null,
              onChanged: (v) => setState(() {
                _subUnitId = v;
                if (v != null && (Fmt.parseInt(_perUnit.text) ?? 1) < 2) {
                  _perUnit.text = '${detectStripsPerBox(_name.text)}';
                }
                final per = _perUnitValue;
                if (v != null && per > 1 && _pricePiasters > 0) {
                  _subUnitPrice.text = Fmt.editableAmount(
                    (_pricePiasters / per).round(),
                  );
                }
              }),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _perUnit,
              enabled: hasSub,
              inputFormatters: intInputFormatters,
              decoration: InputDecoration(
                labelText: isBox
                    ? 'عدد الشرائط في العلبة *'
                    : 'عدد الصغرى في الكبرى',
                suffixText: hasSub ? _unitName(l, _subUnitId) : null,
                helperText: isBox ? 'متاح بيع كل شريط منفرداً' : null,
              ),
              validator: (v) {
                if (!hasSub) return null;
                final n = Fmt.parseInt(v ?? '') ?? 0;
                return n < 2 ? 'يجب أن يكون 2 أو أكثر' : null;
              },
              onChanged: _onPerUnitChanged,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: canPrice
                ? MoneyField(
                    controller: _price,
                    label: 'سعر الجمهور للـ${_unitName(l, _unitId)} *',
                    validator: (v) =>
                        Fmt.parseEgp(v ?? '') <= 0 ? 'أدخل سعر البيع' : null,
                    onChanged: _onBoxPriceChanged,
                  )
                : InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'سعر الجمهور للـ${_unitName(l, _unitId)}',
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                      helperText: _isNew
                          ? 'يحدده المدير قبل البيع'
                          : 'تعديل السعر متاح للمدير فقط',
                    ),
                    child: Text(
                      _isNew ? '—' : Fmt.egp(price),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: hasSub && canPrice
                ? MoneyField(
                    controller: _subUnitPrice,
                    label: 'سعر الـ${_unitName(l, _subUnitId)}',
                    helper: per > 1 && price > 0 ? 'سعر العلبة ÷ $per' : null,
                    onChanged: _onStripPriceChanged,
                  )
                : _InfoTile(
                    label: hasSub
                        ? 'سعر الـ${_unitName(l, _subUnitId)}'
                        : 'سعر التجزئة',
                    value: hasSub && price > 0
                        ? (_subUnitPrice.text.trim().isNotEmpty
                              ? '${_subUnitPrice.text} ج.م'
                              : Fmt.egp((price / per).round()))
                        : '—',
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SwitchListTile(
              value: hasSub && _allowSubSale,
              onChanged: hasSub
                  ? (v) => setState(() => _allowSubSale = v)
                  : null,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text(
                'السماح بالبيع بالتجزئة',
                style: TextStyle(fontSize: 13.5),
              ),
              subtitle: Text(
                hasSub
                    ? 'بيع ${_unitName(l, _subUnitId)} منفرد'
                    : 'اختر وحدة صغرى أولاً',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
    ];
  }

  // ---------------- التنبيهات والصرف ----------------
  List<Widget> _alertsSection(InventoryLookups l) => [
    const FormSectionTitle(
      'التنبيهات والصرف',
      icon: Icons.notifications_active_outlined,
    ),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            controller: _reorder,
            inputFormatters: intInputFormatters,
            decoration: InputDecoration(
              labelText: 'حد إعادة الطلب',
              suffixText: _unitName(l, _unitId),
              helperText: 'تنبيه "رصيد منخفض" عند الوصول لهذا الحد',
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SwitchListTile(
            value: _rx,
            onChanged: (v) => setState(() => _rx = v),
            activeThumbColor: AppColors.info,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            title: const Text(
              'يُصرف بروشتة طبية',
              style: TextStyle(fontSize: 13.5),
            ),
            subtitle: const Text(
              'يطلب الكاشير تأكيد الروشتة',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
        if (!_isNew) ...[
          const SizedBox(width: 12),
          Expanded(
            child: SwitchListTile(
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text('الصنف نشط', style: TextStyle(fontSize: 13.5)),
              subtitle: const Text(
                'الموقوف لا يظهر في الكاشير',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ],
    ),
    const SizedBox(height: 18),
  ];

  // ---------------- الرصيد الافتتاحي ----------------
  List<Widget> _openingSection(InventoryLookups l, int nearDays) {
    final per = _perUnitValue;
    final cost = Fmt.parseEgp(_openCost.text);
    final price = _pricePiasters;
    final margin = InventoryUtils.marginBasisPoints(cost: cost, price: price);

    return [
      FormSectionTitle(
        'رصيد افتتاحي (اختياري)',
        icon: Icons.inventory_outlined,
        trailing: Switch(
          value: _withOpening,
          onChanged: (v) => setState(() => _withOpening = v),
        ),
      ),
      if (_withOpening) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _openBatch,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم التشغيلة *'),
                validator: (v) => _withOpening && (v?.trim().isEmpty ?? true)
                    ? 'رقم التشغيلة مطلوب'
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int?>(
                initialValue: _openSupplierId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المورد'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('غير محدد'),
                  ),
                  for (final s in l.suppliers)
                    DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text(s.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _openSupplierId = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExpiryPicker(
          value: _openExpiry,
          nearDays: nearDays,
          onChanged: (d) => setState(() => _openExpiry = d),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: DualQuantityField(
                unitsController: _openUnits,
                subUnitsController: _openSubUnits,
                unitName: _unitName(l, _unitId),
                subUnitName: _subUnitId == null
                    ? null
                    : _unitName(l, _subUnitId),
                perUnit: per,
                onChanged: () => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: MoneyField(
                controller: _openCost,
                label: 'تكلفة الـ${_unitName(l, _unitId)}',
                helper: cost > 0 && price > 0
                    ? 'هامش الربح ${Fmt.percent(margin)}'
                    : null,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
      ],
    ];
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
