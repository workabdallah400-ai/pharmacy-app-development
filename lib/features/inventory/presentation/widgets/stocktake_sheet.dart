import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../domain/stocktake_models.dart';

/// ورقة الجرد الشامل: كل التشغيلات برصيد، إدخال الجرد الفعلي لكل تشغيلة،
/// فروق فورية، وحفظ الجميع في Transaction واحدة.
Future<bool> showStocktakeSheet(BuildContext context) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _StocktakeDialog(),
  );
  return saved ?? false;
}

class _StocktakeDialog extends ConsumerStatefulWidget {
  const _StocktakeDialog();

  @override
  ConsumerState<_StocktakeDialog> createState() => _StocktakeDialogState();
}

class _CountCtrl {
  _CountCtrl(StocktakeLine line)
    : units = TextEditingController(
        text: '${line.systemQuantity ~/ line.perUnit}',
      ),
      subs = TextEditingController(
        text: '${line.systemQuantity % line.perUnit}',
      );

  final TextEditingController units;
  final TextEditingController subs;

  int counted(int perUnit) =>
      _parseCount(units.text) * perUnit + _parseCount(subs.text);

  void dispose() {
    units.dispose();
    subs.dispose();
  }
}

int _parseCount(String raw) {
  const arabic = {
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
  };
  final buffer = StringBuffer();
  for (final ch in raw.split('')) {
    final mapped = arabic[ch];
    if (mapped != null) {
      buffer.write(mapped);
    } else if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
      buffer.write(ch);
    }
  }
  return int.tryParse(buffer.toString()) ?? 0;
}

class _StocktakeDialogState extends ConsumerState<_StocktakeDialog> {
  final _search = TextEditingController();
  final _reason = TextEditingController(text: 'جرد دوري');
  final Map<int, _CountCtrl> _counts = {};
  List<StocktakeLine> _all = const [];
  Set<int>? _diffFilter;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _reason.dispose();
    for (final c in _counts.values) {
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
      final rows = await ref.read(databaseHelperProvider).getStocktakeSheet();
      if (!mounted) return;
      for (final c in _counts.values) {
        c.dispose();
      }
      _counts.clear();
      _diffFilter = null;
      setState(() {
        _all = rows.map(StocktakeLine.fromRow).toList(growable: false);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  int _countedOf(StocktakeLine line) {
    final c = _counts[line.batchId];
    return c == null ? line.systemQuantity : c.counted(line.perUnit);
  }

  int _diffOf(StocktakeLine line) => _countedOf(line) - line.systemQuantity;

  List<StocktakeLine> get _visible {
    final q = _search.text.trim().toLowerCase();
    final diffFilter = _diffFilter;
    return [
      for (final l in _all)
        if ((q.isEmpty ||
                l.productName.toLowerCase().contains(q) ||
                (l.genericName?.toLowerCase().contains(q) ?? false) ||
                (l.barcode?.contains(q) ?? false) ||
                l.batchNumber.toLowerCase().contains(q)) &&
            (diffFilter == null || diffFilter.contains(l.batchId)))
          l,
    ];
  }

  void _toggleDiffFilter() {
    setState(() {
      if (_diffFilter != null) {
        _diffFilter = null;
      } else {
        _diffFilter = {
          for (final l in _all)
            if (_diffOf(l) != 0) l.batchId,
        };
      }
    });
  }

  Future<void> _save() async {
    final changes = <int, int>{};
    for (final l in _all) {
      final c = _counts[l.batchId];
      if (c == null) continue; // صف لم يُفتح/يُجرَد — يبقى كما هو
      final counted = c.counted(l.perUnit);
      if (counted != l.systemQuantity) changes[l.batchId] = counted;
    }
    if (changes.isEmpty) {
      showAppSnack(context, 'لا توجد فروق لحفظها', kind: SnackKind.info);
      return;
    }

    final increases = <StocktakeLine>[];
    final decreases = <StocktakeLine>[];
    for (final l in _all) {
      final counted = changes[l.batchId];
      if (counted == null) continue;
      (counted > l.systemQuantity ? increases : decreases).add(l);
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد حفظ الجرد'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'سيتم تعديل ${Fmt.number(changes.length)} تشغيلة: '
                '${Fmt.number(increases.length)} زيادة و'
                '${Fmt.number(decreases.length)} عجز.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              const Text(
                'كل فرق يُسجَّل كحركة «تسوية جرد» في سجل المخزون باسم السبب.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _reason,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'سبب التسوية',
                  prefixIcon: Icon(Icons.notes),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('مراجعة'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ الجرد'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(databaseHelperProvider)
          .applyStocktake(counts: changes, reason: _reason.text);
      ref.read(stockRevisionProvider.notifier).bump();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showAppSnack(
        context,
        'تم حفظ الجرد — ${Fmt.number(result.changed)} تشغيلة '
        '(${Fmt.number(result.increases)} زيادة / '
        '${Fmt.number(result.decreases)} عجز)',
        kind: SnackKind.success,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'تعذر حفظ الجرد: $e';
      });
    }
  }

  Future<void> _export() async {
    final rows = _all;
    await exportExcel(
      context,
      fileName: 'جرد_${DateTime.now().toIso8601String().substring(0, 10)}',
      headers: const [
        'الصنف',
        'المادة الفعالة',
        'الباركود',
        'التشغيلة',
        'الصلاحية',
        'بالنظام',
        'الجرد الفعلي',
        'الفرق',
      ],
      rows: [
        for (final l in rows)
          [
            l.productName,
            l.genericName ?? '',
            l.barcode ?? '',
            l.batchNumber,
            l.expiryDate ?? '',
            l.systemQuantity,
            _countedOf(l),
            _diffOf(l),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    var diffCount = 0;
    for (final l in _all) {
      if (_diffOf(l) != 0) diffCount++;
    }

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: Row(
        children: [
          const Icon(Icons.fact_check_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('الجرد الشامل'),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              '${Fmt.number(_all.length)} تشغيلة برصيد • '
              '${Fmt.number(diffCount)} بها فرق',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'تحديث من قاعدة البيانات',
            onPressed: _saving || _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      content: SizedBox(
        width: 1020,
        height: 600,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'بحث بالاسم أو الباركود أو رقم التشغيلة...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilterChip(
                  label: const Text('بها فرق فقط'),
                  selected: _diffFilter != null,
                  onSelected: (_) => _toggleDiffFilter(),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _loading ? null : _export,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('تصدير Excel'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const _Header(),
            const Divider(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Text(
                        'تعذّر تحميل الجرد: $_error',
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    )
                  : visible.isEmpty
                  ? Center(
                      child: Text(
                        _all.isEmpty
                            ? 'لا توجد تشغيلات برصيد — استلم بضاعة أولًا'
                            : 'لا توجد صفوف مطابقة',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.separated(
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          color: AppColors.borderSoft,
                        ),
                        itemBuilder: (_, i) => _StocktakeRow(
                          line: visible[i],
                          controller: _counts.putIfAbsent(
                            visible[i].batchId,
                            () => _CountCtrl(visible[i]),
                          ),
                          onChanged: () => setState(() {}),
                          enabled: !_saving,
                        ),
                      ),
                    ),
            ),
            if (_error != null && !_loading) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _saving || _loading ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'جارِ الحفظ...' : 'حفظ الجرد'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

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
          SizedBox(width: 120, child: Text('التشغيلة', style: style)),
          SizedBox(width: 95, child: Text('الصلاحية', style: style)),
          SizedBox(
            width: 110,
            child: Text('بالنظام', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 170,
            child: Text(
              'الجرد الفعلي',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 110,
            child: Text('الفرق', style: style, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _StocktakeRow extends StatelessWidget {
  const _StocktakeRow({
    required this.line,
    required this.controller,
    required this.onChanged,
    required this.enabled,
  });

  final StocktakeLine line;
  final _CountCtrl controller;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final counted = controller.counted(line.perUnit);
    final diff = counted - line.systemQuantity;
    final color = diff == 0
        ? AppColors.textMuted
        : diff > 0
        ? AppColors.success
        : AppColors.danger;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        line.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (line.isExpired) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Text(
                          'منتهي',
                          style: TextStyle(
                            fontSize: 9.5,
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (line.genericName != null)
                  Text(
                    line.genericName!,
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
            width: 120,
            child: Text(
              line.batchNumber,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 95,
            child: Text(
              line.expiryDate == null ? '—' : Fmt.expiry(line.expiryDate!),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 110,
            child: Text(
              line.hasSubUnit
                  ? '${line.systemQuantity ~/ line.perUnit} + '
                        '${line.systemQuantity % line.perUnit}'
                  : '${line.systemQuantity}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          SizedBox(
            width: 170,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _QtyField(
                  controller: controller.units,
                  enabled: enabled,
                  hint: line.unitName,
                  onChanged: onChanged,
                ),
                if (line.hasSubUnit) ...[
                  const SizedBox(width: 6),
                  _QtyField(
                    controller: controller.subs,
                    enabled: enabled,
                    hint: line.subUnitName ?? 'صغرى',
                    onChanged: onChanged,
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            width: 110,
            child: Text(
              diff == 0 ? '—' : (diff > 0 ? '+$diff' : '$diff'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QtyField extends StatelessWidget {
  const _QtyField({
    required this.controller,
    required this.enabled,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool enabled;
  final String hint;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: TextField(
        controller: controller,
        enabled: enabled,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩]')),
        ],
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 10),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 8,
          ),
        ),
        onChanged: (_) => onChanged(),
        onTap: () {
          controller.selection = TextSelection(
            baseOffset: 0,
            extentOffset: controller.text.length,
          );
        },
      ),
    );
  }
}
