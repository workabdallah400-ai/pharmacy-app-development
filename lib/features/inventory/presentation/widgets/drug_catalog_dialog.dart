import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/drug_catalog_provider.dart';
import '../../domain/drug_catalog.dart';

/// يفتح دليل الأدوية الشائع في مصر ويُرجع الصنف المختار أو null.
Future<DrugCatalogEntry?> showDrugCatalogDialog(BuildContext context) {
  return showDialog<DrugCatalogEntry>(
    context: context,
    builder: (_) => const _DrugCatalogDialog(),
  );
}

class _DrugCatalogDialog extends ConsumerStatefulWidget {
  const _DrugCatalogDialog();

  @override
  ConsumerState<_DrugCatalogDialog> createState() => _DrugCatalogDialogState();
}

class _DrugCatalogDialogState extends ConsumerState<_DrugCatalogDialog> {
  final _search = TextEditingController();
  String _query = '';
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(drugCatalogProvider);

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      title: Row(
        children: [
          const Icon(Icons.local_pharmacy_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('دليل الأدوية'),
          const SizedBox(width: 10),
          if (catalog.value != null)
            Text(
              '${catalog.value!.entries.length} صنفًا شائعًا',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 520,
        child: catalog.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _ErrorState(message: 'تعذّر تحميل الدليل: $e'),
          data: (index) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _search,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText:
                      'ابحث بالعربي أو الإنجليزي — مثال: بنادول / panadol / باراسيتامول',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
              const SizedBox(height: 12),
              _CategoryChips(
                categories: index.categories,
                selected: _category,
                onSelected: (c) => setState(() => _category = c),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _ResultList(
                  index: index,
                  query: _query,
                  category: _category,
                  onPick: (entry) => Navigator.of(context).pop(entry),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'الدليل يحتوي الأسماء التجارية الشائعة والمادة الفعالة فقط — '
                'أكمل السعر والكمية والصلاحية بنفسك.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
      ],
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
              label: const Text('الكل'),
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

class _ResultList extends StatelessWidget {
  const _ResultList({
    required this.index,
    required this.query,
    required this.category,
    required this.onPick,
  });

  final DrugCatalogIndex index;
  final String query;
  final String? category;
  final ValueChanged<DrugCatalogEntry> onPick;

  @override
  Widget build(BuildContext context) {
    final results = index.search(query, category: category);
    if (results.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 40, color: AppColors.textMuted),
            SizedBox(height: 10),
            Text(
              'لا توجد نتائج مطابقة — جرّب كلمة أقصر أو ابحث بالإنجليزية',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return Scrollbar(
      child: ListView.separated(
        itemCount: results.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: AppColors.border),
        itemBuilder: (context, i) {
          final e = results[i];
          return ListTile(
            dense: true,
            leading: const Icon(
              Icons.medication_outlined,
              color: AppColors.primary,
            ),
            title: Text(
              e.arabicName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              e.englishName,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            trailing: SizedBox(
              width: 260,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      e.summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.add_circle_outline, size: 20),
                ],
              ),
            ),
            onTap: () => onPick(e),
          );
        },
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.danger),
        ),
      ),
    );
  }
}
