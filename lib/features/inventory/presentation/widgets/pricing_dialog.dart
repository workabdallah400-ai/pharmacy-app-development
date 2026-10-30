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
import '../../domain/pricing_models.dart';
import 'form_fields.dart';

/// فتح شاشة التسعير السريع الشامل (سعر البيع + سعر الشراء + الرصيد + الباركود).
/// يعيد عدد الأصناف التي حُفظت (0 عند الإلغاء).
Future<int?> showPricingDialog(BuildContext context) {
  return showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _PricingDialog(),
  );
}

class _PricingDialog extends ConsumerStatefulWidget {
  const _PricingDialog();

  @override
  ConsumerState<_PricingDialog> createState() => _PricingDialogState();
}

class _PricingDialogState extends ConsumerState<_PricingDialog> {
  final _search = TextEditingController();
  final _markup = TextEditingController();
  Timer? _debounce;

  final Map<int, TextEditingController> _priceCtrls = {};
  final Map<int, TextEditingController> _costCtrls = {};
  final Map<int, TextEditingController> _qtyCtrls = {};
  final Map<int, TextEditingController> _barcodeCtrls = {};
  final Map<int, TextEditingController> _stripsCtrls = {};

  List<PricingRow> _rows = const [];
  final Map<int, int> _originalPrice = {};
  final Map<int, int> _originalCost = {};
  final Map<int, int> _originalQty = {};
  final Map<int, int> _originalReorder = {};
  final Map<int, String?> _originalBarcode = {};
  final Map<int, int> _originalStrips = {};

  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _onlyMissingPrice = false;
  bool _onlyMissingCost = false;
  bool _onlyMissingStock = false;
  bool _onlyMissingBarcode = false;
  int? _categoryId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _markup.dispose();
    for (final c in _priceCtrls.values) {
      c.dispose();
    }
    for (final c in _costCtrls.values) {
      c.dispose();
    }
    for (final c in _qtyCtrls.values) {
      c.dispose();
    }
    for (final c in _barcodeCtrls.values) {
      c.dispose();
    }
    for (final c in _stripsCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref
          .read(databaseHelperProvider)
          .getPricingRows(
            search: _search.text,
            categoryId: _categoryId,
            onlyMissingPrice: _onlyMissingPrice,
            onlyMissingBarcode: _onlyMissingBarcode,
            onlyMissingCost: _onlyMissingCost,
            onlyMissingStock: _onlyMissingStock,
          );
      if (!mounted) return;
      final parsed = rows.map(PricingRow.fromRow).toList(growable: false);

      for (final c in _priceCtrls.values) {
        c.dispose();
      }
      for (final c in _costCtrls.values) {
        c.dispose();
      }
      for (final c in _qtyCtrls.values) {
        c.dispose();
      }
      for (final c in _barcodeCtrls.values) {
        c.dispose();
      }
      for (final c in _stripsCtrls.values) {
        c.dispose();
      }

      setState(() {
        _rows = parsed;
        _priceCtrls
          ..clear()
          ..addEntries([
            for (final r in parsed)
              MapEntry(
                r.id,
                TextEditingController(
                  text: r.hasPrice
                      ? Fmt.editableAmount(r.sellPricePiasters)
                      : '',
                ),
              ),
          ]);

        _costCtrls
          ..clear()
          ..addEntries([
            for (final r in parsed)
              MapEntry(
                r.id,
                TextEditingController(
                  text: r.hasCost ? Fmt.editableAmount(r.costPiasters) : '',
                ),
              ),
          ]);

        _qtyCtrls
          ..clear()
          ..addEntries([
            for (final r in parsed)
              MapEntry(
                r.id,
                TextEditingController(
                  text: r.stockQuantity > 0 ? r.stockQuantity.toString() : '0',
                ),
              ),
          ]);

        _barcodeCtrls
          ..clear()
          ..addEntries([
            for (final r in parsed)
              MapEntry(r.id, TextEditingController(text: r.barcode ?? '')),
          ]);

        _stripsCtrls
          ..clear()
          ..addEntries([
            for (final r in parsed)
              MapEntry(r.id, TextEditingController(text: '${r.perUnit}')),
          ]);

        _originalPrice
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.sellPricePiasters)));
        _originalCost
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.costPiasters)));
        _originalQty
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.stockQuantity)));
        _originalReorder
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.reorderLevel)));
        _originalBarcode
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.barcode)));
        _originalStrips
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.perUnit)));

        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الأصناف: $e';
      });
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (mounted) _load();
    });
  }

  int _priceOf(PricingRow row) => Fmt.parseEgp(
    _priceCtrls[row.id]?.text ?? row.sellPricePiasters.toString(),
  );

  int _costOf(PricingRow row) =>
      Fmt.parseEgp(_costCtrls[row.id]?.text ?? row.costPiasters.toString());

  int _qtyOf(PricingRow row) =>
      int.tryParse(_qtyCtrls[row.id]?.text.trim() ?? '') ?? 0;

  String _barcodeOf(PricingRow row) => _barcodeCtrls[row.id]?.text.trim() ?? '';

  int _stripsOf(PricingRow row) =>
      int.tryParse(_stripsCtrls[row.id]?.text.trim() ?? '') ?? row.perUnit;

  List<
    ({
      int id,
      int sellPricePiasters,
      int? costPiasters,
      int? quantity,
      int? stripsPerBox,
      int reorderLevel,
      String? barcode,
      bool updateBarcode,
    })
  >
  _changes() {
    final out =
        <
          ({
            int id,
            int sellPricePiasters,
            int? costPiasters,
            int? quantity,
            int? stripsPerBox,
            int reorderLevel,
            String? barcode,
            bool updateBarcode,
          })
        >[];

    for (final row in _rows) {
      final currentPrice = _priceOf(row);
      final currentCost = _costOf(row);
      final currentQty = _qtyOf(row);
      final currentBarcode = _barcodeOf(row);
      final currentStrips = _stripsOf(row);

      final origPrice = _originalPrice[row.id] ?? row.sellPricePiasters;
      final origCost = _originalCost[row.id] ?? row.costPiasters;
      final origQty = _originalQty[row.id] ?? row.stockQuantity;
      final origBarcode = (_originalBarcode[row.id] ?? row.barcode ?? '')
          .trim();
      final origStrips = _originalStrips[row.id] ?? row.perUnit;
      final reorder = _originalReorder[row.id] ?? row.reorderLevel;

      final priceChanged = currentPrice != origPrice;
      final costChanged = currentCost != origCost;
      final qtyChanged = currentQty != origQty;
      final barcodeChanged = currentBarcode != origBarcode;
      final stripsChanged = currentStrips != origStrips;

      if (priceChanged ||
          costChanged ||
          qtyChanged ||
          barcodeChanged ||
          stripsChanged ||
          reorder != row.reorderLevel) {
        out.add((
          id: row.id,
          sellPricePiasters: currentPrice,
          costPiasters: costChanged ? currentCost : null,
          quantity: qtyChanged ? currentQty : null,
          stripsPerBox: stripsChanged ? currentStrips : null,
          reorderLevel: reorder,
          barcode: barcodeChanged ? currentBarcode : null,
          updateBarcode: barcodeChanged,
        ));
      }
    }
    return out;
  }

  Future<void> _save() async {
    final changes = _changes();
    if (changes.isEmpty) {
      Navigator.of(context).pop(0);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(inventoryActionsProvider)
          .saveQuickPricing(changes);
      if (!mounted) return;
      showAppSnack(
        context,
        'تم حفظ وتحديث $saved صنف (الأسعار، التكلفة، الرصيد، والباركود) بنجاح',
        kind: SnackKind.success,
      );
      Navigator.of(context).pop(saved);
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
        _error = 'تعذّر الحفظ: $e';
      });
    }
  }

  void _applyMarkup() {
    final bp = Fmt.parsePercentBp(_markup.text.trim());
    if (bp <= -10000 || bp > 100000) {
      setState(() => _error = 'أدخل هامشًا بين 0% و 1000%');
      return;
    }
    var applied = 0;
    for (final row in _rows) {
      final cost = _costOf(row);
      if (cost <= 0) continue;
      final price = ceilToQuarterPound(
        priceForMarkup(cost: cost, markupBp: bp),
      );
      _priceCtrls[row.id]?.text = Fmt.editableAmount(price);
      applied++;
    }
    setState(() {
      _error = applied == 0
          ? 'لا يوجد صنف معروض له سعر شراء مسجل — أدخل سعر الشراء أولاً'
          : null;
    });
    if (applied > 0) {
      showAppSnack(
        context,
        'تم تطبيق هامش ${Fmt.percent(bp)} على ${Fmt.number(applied)} صنفًا — راجع ثم احفظ',
        kind: SnackKind.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(inventoryLookupsProvider).value?.categories;
    final changedIds = _loading
        ? const <int>{}
        : {for (final c in _changes()) c.id};
    final changes = changedIds.length;
    final summary = PricingSummary.fromRows(_rows);

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.tune, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'التسعير السريع وضبط الأرصدة والباركود والتكلفة',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                'أدخل أو امسح الباركود، وكمية المخزون، وسعر الشراء، وسعر البيع للعميل مباشرة في جدول واحد',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
          const Spacer(),
          if (changes > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'تم تعديل $changes صنف',
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 1160,
        height: 620,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------------- أدوات التصفية والبحث ----------------
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText:
                          'ابحث باسم الدواء، المادة الفعالة، أو الباركود...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _search.clear();
                                _load();
                              },
                            ),
                    ),
                    onChanged: (v) {
                      setState(() {});
                      _onSearch(v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text('بلا سعر (${summary.withoutPrice})'),
                  selected: _onlyMissingPrice,
                  onSelected: (v) {
                    setState(() => _onlyMissingPrice = v);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: Text('بلا تكلفة (${summary.withoutCost})'),
                  selected: _onlyMissingCost,
                  onSelected: (v) {
                    setState(() => _onlyMissingCost = v);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: Text('رصيد صفر (${summary.withoutStock})'),
                  selected: _onlyMissingStock,
                  onSelected: (v) {
                    setState(() => _onlyMissingStock = v);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: Text('بلا باركود (${summary.withoutBarcode})'),
                  selected: _onlyMissingBarcode,
                  onSelected: (v) {
                    setState(() => _onlyMissingBarcode = v);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey('price-cat-${categories?.length ?? 0}'),
                    initialValue: _categoryId,
                    isExpanded: true,
                    isDense: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('كل التصنيفات'),
                      ),
                      for (final c in categories ?? const <CategoryInfo>[])
                        DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() => _categoryId = v);
                      _load();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // ---------------- تطبيق هامش ربح سريع ----------------
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Row(
                children: [
                  Icon(Icons.percent, size: 18, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'تسعير تلقائي بهامش ربح على سعر الشراء:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 75,
                    child: TextField(
                      controller: _markup,
                      textAlign: TextAlign.center,
                      inputFormatters: moneyInputFormatters,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: '25',
                        suffixText: '%',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: _busy || _loading ? null : _applyMarkup,
                    icon: const Icon(Icons.auto_fix_high, size: 16),
                    label: const Text('تطبيق الهامش على المعروض'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'سعر البيع = سعر الشراء + الهامش (يُقرّب تلقائياً لـ 0.25 ج.م)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            _HeaderRow(),
            const Divider(height: 10),

            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _rows.isEmpty
                  ? Center(
                      child: Text(
                        _error!,
                        style: TextStyle(color: AppColors.danger),
                      ),
                    )
                  : _rows.isEmpty
                  ? Center(
                      child: Text(
                        'لا توجد أصناف مطابقة — جرّب إلغاء بعض الفلاتر',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.builder(
                        itemCount: _rows.length,
                        itemBuilder: (context, i) => _PricingRowTile(
                          row: _rows[i],
                          barcodeController: _barcodeCtrls[_rows[i].id]!,
                          priceController: _priceCtrls[_rows[i].id]!,
                          costController: _costCtrls[_rows[i].id]!,
                          qtyController: _qtyCtrls[_rows[i].id]!,
                          stripsController: _stripsCtrls[_rows[i].id]!,
                          changed: changedIds.contains(_rows[i].id),
                          onRowChanged: () => setState(() {}),
                        ),
                      ),
                    ),
            ),

            if (_error != null && _rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: AppColors.danger, fontSize: 12.5),
                ),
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
          onPressed: _busy || _loading ? null : _save,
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
          label: Text(changes == 0 ? 'حفظ' : 'حفظ $changes صنف معدل'),
        ),
      ],
    );
  }
}

class _HeaderRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('اسم الصنف والتصنيف', style: style)),
          SizedBox(
            width: 130,
            child: Text('الباركود', style: style, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 75,
            child: Text('الكمية', style: style, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 65,
            child: Text('الشرائط', style: style, textAlign: TextAlign.center),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 95,
            child: Text(
              'سعر الشراء',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 120,
            child: Text(
              'سعر البيع (والشريط)',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 75,
            child: Text('الهامش %', style: style, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _PricingRowTile extends StatelessWidget {
  const _PricingRowTile({
    required this.row,
    required this.barcodeController,
    required this.priceController,
    required this.costController,
    required this.qtyController,
    required this.stripsController,
    required this.changed,
    required this.onRowChanged,
  });

  final PricingRow row;
  final TextEditingController barcodeController;
  final TextEditingController priceController;
  final TextEditingController costController;
  final TextEditingController qtyController;
  final TextEditingController stripsController;
  final bool changed;
  final VoidCallback onRowChanged;

  @override
  Widget build(BuildContext context) {
    final price = Fmt.parseEgp(priceController.text);
    final cost = Fmt.parseEgp(costController.text);
    final margin = marginBasisPoints(cost: cost, price: price);
    final marginColor = margin == null
        ? AppColors.textMuted
        : margin < 0
        ? AppColors.danger
        : margin < 1000
        ? AppColors.warning
        : AppColors.success;
    final currentStrips = int.tryParse(stripsController.text) ?? row.perUnit;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: changed
            ? AppColors.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 1),
        ),
      ),
      child: Row(
        children: [
          // ---------------- اسم الصنف والتصنيف ----------------
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [
                    if (row.categoryName != null) row.categoryName!,
                    if (!row.hasPrice) 'بلا سعر بيع',
                    if (!row.hasCost) 'بلا سعر شراء',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: !row.hasPrice || !row.hasCost
                        ? AppColors.warning
                        : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),

          // ---------------- الباركود ----------------
          SizedBox(
            width: 130,
            child: TextField(
              controller: barcodeController,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'امسح أو اكتب',
                hintStyle: TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                  fontStyle: FontStyle.italic,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                fillColor: AppColors.surface,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: AppColors.border),
                ),
              ),
              onChanged: (_) => onRowChanged(),
              onSubmitted: (_) => onRowChanged(),
            ),
          ),
          const SizedBox(width: 8),

          // ---------------- الكمية (الرصيد) ----------------
          SizedBox(
            width: 75,
            child: TextField(
              controller: qtyController,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                isDense: true,
                hintText: '0',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                fillColor: AppColors.surface,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: AppColors.border),
                ),
              ),
              onChanged: (_) => onRowChanged(),
            ),
          ),
          const SizedBox(width: 8),

          // ---------------- الشرائط / العلبة ----------------
          SizedBox(
            width: 65,
            child: TextField(
              controller: stripsController,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: '1',
                suffixText: 'ش',
                suffixStyle: TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 8,
                ),
                fillColor: AppColors.surface,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: AppColors.border),
                ),
              ),
              onChanged: (_) => onRowChanged(),
            ),
          ),
          const SizedBox(width: 8),

          // ---------------- سعر الشراء (التكلفة) ----------------
          SizedBox(
            width: 95,
            child: TextField(
              controller: costController,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: moneyInputFormatters,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                isDense: true,
                hintText: '0.00',
                prefixText: 'ج.م ',
                prefixStyle: TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                fillColor: AppColors.surface,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: AppColors.border),
                ),
              ),
              onChanged: (_) => onRowChanged(),
            ),
          ),
          const SizedBox(width: 8),

          // ---------------- سعر البيع للجمهور/العميل + سعر الشريط ----------------
          SizedBox(
            width: 120,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: priceController,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: moneyInputFormatters,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '0.00',
                    prefixText: 'ج.م ',
                    prefixStyle: TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    fillColor: AppColors.surface,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: AppColors.border),
                    ),
                  ),
                  onChanged: (_) => onRowChanged(),
                ),
                if (row.canSellSubUnit) ...[
                  const SizedBox(height: 2),
                  Text(
                    'الشريط: ${Fmt.egp(row.stripPriceFor(price, currentStrips))}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),

          // ---------------- الهامش ----------------
          SizedBox(
            width: 75,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: marginColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  margin == null ? '—' : Fmt.percent(margin),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: marginColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
