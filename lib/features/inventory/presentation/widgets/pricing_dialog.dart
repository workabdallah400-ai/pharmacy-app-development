import 'dart:async';

import 'package:flutter/material.dart';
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

/// فتح شاشة التسعير السريع. يعيد عدد الأصناف التي حُفظت (0 عند الإلغاء).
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
  List<PricingRow> _rows = const [];
  final Map<int, int> _originalPrice = {};
  final Map<int, int> _originalReorder = {};

  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _onlyMissingPrice = true;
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
          );
      if (!mounted) return;
      final parsed = rows.map(PricingRow.fromRow).toList(growable: false);
      for (final c in _priceCtrls.values) {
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
        _originalPrice
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.sellPricePiasters)));
        _originalReorder
          ..clear()
          ..addEntries(parsed.map((r) => MapEntry(r.id, r.reorderLevel)));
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

  List<({int id, int sellPricePiasters, int reorderLevel})> _changes() {
    final out = <({int id, int sellPricePiasters, int reorderLevel})>[];
    for (final row in _rows) {
      final price = _priceOf(row);
      final reorder = _originalReorder[row.id] ?? row.reorderLevel;
      if (price != (_originalPrice[row.id] ?? row.sellPricePiasters) ||
          reorder != row.reorderLevel) {
        out.add((id: row.id, sellPricePiasters: price, reorderLevel: reorder));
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
          .savePrices(changes);
      if (!mounted) return;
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

  Future<void> _generateBarcodes() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final added = await ref
          .read(inventoryActionsProvider)
          .fillMissingBarcodes();
      if (!mounted) return;
      showAppSnack(
        context,
        added == 0
            ? 'كل الأصناف المعروضة لها باركود بالفعل'
            : 'تم توليد ${Fmt.number(added)} باركود داخلي',
        kind: added == 0 ? SnackKind.info : SnackKind.success,
      );
      await _load();
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّر توليد الباركود: $e';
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
      if (!row.hasCost) continue;
      final price = ceilToQuarterPound(
        priceForMarkup(cost: row.costPiasters, markupBp: bp),
      );
      _priceCtrls[row.id]?.text = Fmt.editableAmount(price);
      applied++;
    }
    setState(() {
      _error = applied == 0
          ? 'لا يوجد صنف معروض له سعر شراء مسجل — استلم بضاعة أولاً'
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
          const Icon(Icons.sell_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('التسعير السريع'),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              summary.isEmpty
                  ? ''
                  : 'معروض ${Fmt.number(summary.total)} • بلا سعر ${Fmt.number(summary.withoutPrice)} • بلا باركود ${Fmt.number(summary.withoutBarcode)}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 1040,
        height: 590,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------------- أدوات التصفية ----------------
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'ابحث بالاسم أو الباركود...',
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
                const SizedBox(width: 10),
                FilterChip(
                  label: const Text('بلا سعر'),
                  selected: _onlyMissingPrice,
                  onSelected: (v) {
                    setState(() => _onlyMissingPrice = v);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('بلا باركود'),
                  selected: _onlyMissingBarcode,
                  onSelected: (v) {
                    setState(() => _onlyMissingBarcode = v);
                    _load();
                  },
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 190,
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

            // ---------------- تسعير بهامش ----------------
            Row(
              children: [
                const Icon(
                  Icons.percent,
                  size: 17,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                const Text(
                  'تسعير بهامش',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 84,
                  child: TextField(
                    controller: _markup,
                    textAlign: TextAlign.center,
                    inputFormatters: moneyInputFormatters,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '20',
                      suffixText: '%',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _busy || _loading ? null : _applyMarkup,
                  icon: const Icon(Icons.calculate_outlined, size: 18),
                  label: const Text('تطبيق على المعروض'),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'السعر = آخر سعر شراء + الهامش (يُقرَّب لأقرب 0.25 ج.م)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            _HeaderRow(),
            const Divider(height: 12),

            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _rows.isEmpty
                  ? Center(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    )
                  : _rows.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد أصناف مطابقة — جرّب إلغاء الفلاتر',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.builder(
                        itemCount: _rows.length,
                        itemBuilder: (context, i) => _PricingRowTile(
                          row: _rows[i],
                          priceController: _priceCtrls[_rows[i].id]!,
                          changed: changedIds.contains(_rows[i].id),
                          onPriceChanged: () => setState(() {}),
                          onGenerateBarcode: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  await ref
                                      .read(inventoryActionsProvider)
                                      .fillMissingBarcodes(
                                        productId: _rows[i].id,
                                      );
                                  await _load();
                                  if (mounted) setState(() => _busy = false);
                                },
                        ),
                      ),
                    ),
            ),

            if (_error != null && _rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _busy || _loading ? null : _generateBarcodes,
          icon: const Icon(Icons.qr_code_2, size: 18),
          label: const Text('باركود للناقص'),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _busy || _loading ? null : _save,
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
            changes == 0 ? 'حفظ' : 'حفظ ${Fmt.number(changes)} تغيير',
          ),
        ),
      ],
    );
  }
}

class _HeaderRow extends StatelessWidget {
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
          SizedBox(width: 118, child: Text('الباركود', style: style)),
          SizedBox(
            width: 58,
            child: Text('الرصيد', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 78,
            child: Text('آخر تكلفة', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 112,
            child: Text('سعر البيع', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 78,
            child: Text('الهامش', style: style, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _PricingRowTile extends StatelessWidget {
  const _PricingRowTile({
    required this.row,
    required this.priceController,
    required this.changed,
    required this.onPriceChanged,
    required this.onGenerateBarcode,
  });

  final PricingRow row;
  final TextEditingController priceController;
  final bool changed;
  final VoidCallback onPriceChanged;
  final VoidCallback? onGenerateBarcode;

  @override
  Widget build(BuildContext context) {
    final price = Fmt.parseEgp(priceController.text);
    final margin = marginBasisPoints(cost: row.costPiasters, price: price);
    final marginColor = margin == null
        ? AppColors.textMuted
        : margin < 0
        ? AppColors.danger
        : margin < 1000
        ? AppColors.warning
        : AppColors.success;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: changed
            ? AppColors.primary.withValues(alpha: 0.06)
            : Colors.transparent,
        border: const Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
                Text(
                  [
                    if (row.categoryName != null) row.categoryName!,
                    if (!row.hasPrice) 'بلا سعر',
                    if (!row.hasCost) 'بلا تكلفة',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: !row.hasPrice
                        ? AppColors.warning
                        : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 118,
            child: row.hasBarcode
                ? Text(
                    row.barcode!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  )
                : TextButton(
                    onPressed: onGenerateBarcode,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'توليد',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
          ),
          SizedBox(
            width: 58,
            child: Text(
              Fmt.number(row.stockQuantity),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: row.stockQuantity == 0
                    ? AppColors.danger
                    : AppColors.textPrimary,
              ),
            ),
          ),
          SizedBox(
            width: 78,
            child: Text(
              row.hasCost ? Fmt.egp(row.costPiasters) : '—',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            width: 112,
            child: TextField(
              controller: priceController,
              textAlign: TextAlign.center,
              inputFormatters: moneyInputFormatters,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '0.00',
                prefixText: 'ج.م ',
                prefixStyle: TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
              onChanged: (_) => onPriceChanged(),
            ),
          ),
          SizedBox(
            width: 78,
            child: Text(
              margin == null ? '—' : Fmt.percent(margin),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: marginColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
