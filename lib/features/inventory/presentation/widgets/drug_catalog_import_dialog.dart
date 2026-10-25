import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/drug_catalog_provider.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/drug_catalog.dart';

/// يفتح حوار إضافة أصناف الدليل إلى المخزون برصيد صفر.
///
/// يعيد نتيجة الاستيراد أو null عند الإلغاء.
Future<CatalogImportResult?> showDrugCatalogImportDialog(BuildContext context) {
  return showDialog<CatalogImportResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DrugCatalogImportDialog(),
  );
}

class _DrugCatalogImportDialog extends ConsumerStatefulWidget {
  const _DrugCatalogImportDialog();

  @override
  ConsumerState<_DrugCatalogImportDialog> createState() =>
      _DrugCatalogImportDialogState();
}

class _DrugCatalogImportDialogState
    extends ConsumerState<_DrugCatalogImportDialog> {
  String? _category;
  bool _busy = false;
  String? _error;

  Future<void> _import(List<DrugCatalogEntry> entries) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(inventoryActionsProvider)
          .importCatalogEntries(entries);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّرت الإضافة: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(drugCatalogProvider).value;
    final lookups = ref.watch(inventoryLookupsProvider).value;
    final existingNames = ref.watch(allProductNamesProvider).value;

    var entries = const <DrugCatalogEntry>[];
    CatalogImportPlan? plan;
    if (index != null && lookups != null && existingNames != null) {
      entries = index.search('', category: _category, limit: 1000);
      plan = planCatalogImport(
        entries: entries,
        existingProductNames: existingNames,
        categoryIdsByName: {for (final c in lookups.categories) c.name: c.id},
        unitIdsByName: {for (final u in lookups.units) u.name: u.id},
      );
    }
    final p = plan;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      title: Row(
        children: [
          const Icon(Icons.playlist_add, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('إضافة أصناف إلى المخزون'),
          const Spacer(),
          if (index != null)
            Text(
              '${Fmt.number(index.entries.length)} صنفًا في الدليل',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 470,
        child: p == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تُضاف الأصناف برصيد صفر وبدون سعر بيع — استلم الكميات '
                            'وحدّد الأسعار بعد ذلك. الأصناف الموجودة مسبقًا تُتخطى '
                            'تلقائيًا فلا تتكرر.',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.6,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _CategoryChips(
                    categories: index!.categories,
                    selected: _category,
                    onSelected: (c) => setState(() => _category = c),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'سيُضاف ${Fmt.number(p.count)} صنفًا'
                    '${p.skippedExisting > 0 ? ' — ${Fmt.number(p.skippedExisting)} موجود بالفعل وسيُتخطى' : ''}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(child: _PlanList(plan: p)),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
        FilledButton.icon(
          onPressed: (_busy || p == null || p.isEmpty)
              ? null
              : () => _import(entries),
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : const Icon(Icons.playlist_add_check),
          label: Text(
            _busy
                ? 'جارِ الإضافة...'
                : 'إضافة ${p == null ? '' : Fmt.number(p.count)} صنفًا (رصيد صفر)',
          ),
        ),
      ],
    );
  }
}

class _PlanList extends StatelessWidget {
  const _PlanList({required this.plan});

  final CatalogImportPlan plan;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: plan.isEmpty
          ? const Center(
              child: Text(
                'كل أصناف هذا التصنيف مضافة بالفعل',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          : Scrollbar(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: plan.rows.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: AppColors.borderSoft),
                itemBuilder: (context, i) {
                  final row = plan.rows[i];
                  return ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: Text(
                      row['name'] as String,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      (row['generic_name'] as String?) ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: const Text(
                      'رصيد 0',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<String> categories;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: ChoiceChip(
              label: const Text('كل التصنيفات'),
              selected: selected == null,
              onSelected: (_) => onSelected(null),
            ),
          ),
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ChoiceChip(
                label: Text(c),
                selected: selected == c,
                onSelected: (_) => onSelected(selected == c ? null : c),
              ),
            ),
        ],
      ),
    );
  }
}
