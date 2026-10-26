import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_helper.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../users/application/users_providers.dart';
import '../../../users/domain/user_models.dart';
import '../../application/inventory_providers.dart';
import '../inventory_ui_actions.dart';

/// شريط الأدوات: البحث + الفلاتر + الترتيب + الأزرار الرئيسية
class InventoryToolbar extends ConsumerStatefulWidget {
  const InventoryToolbar({super.key});

  @override
  ConsumerState<InventoryToolbar> createState() => _InventoryToolbarState();
}

class _InventoryToolbarState extends ConsumerState<InventoryToolbar> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) ref.read(inventoryQueryProvider.notifier).setSearch(v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(inventoryQueryProvider);
    final notifier = ref.read(inventoryQueryProvider.notifier);
    final categories =
        ref.watch(inventoryLookupsProvider).value?.categories ?? const [];
    final focus = ref.watch(inventorySearchFocusProvider);
    final auth = ref.watch(authProvider);
    final canPurchase = auth.can(AppPermission.purchasing);
    final canPrice = auth.can(AppPermission.pricing);
    final canStocktake = auth.can(AppPermission.stocktake);

    // عند "مسح الفلاتر" من مكان آخر نمسح نص البحث أيضاً
    ref.listen(inventoryQueryProvider.select((q) => q.search), (_, next) {
      if (next.isEmpty && _search.text.isNotEmpty) _search.clear();
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------------- الصف الأول ----------------
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                focusNode: focus,
                decoration: InputDecoration(
                  hintText:
                      'بحث بالاسم أو المادة الفعالة أو الباركود أو الشركة...  (Ctrl+F)',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _onSearch('');
                          },
                        ),
                ),
                onChanged: _onSearch,
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => openCategories(context),
              icon: const Icon(Icons.category_outlined),
              label: const Text('التصنيفات'),
            ),
            if (canPurchase) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => openSuppliers(context),
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('الموردون'),
              ),
            ],
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => openCatalogImport(context, ref),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('دليل الأدوية'),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () => openExcelImport(context),
              tooltip: 'استيراد أصناف من Excel',
              icon: const Icon(Icons.upload_file_outlined),
            ),
            if (canPurchase) ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => openPurchaseInvoices(context),
                tooltip: 'فواتير المشتريات',
                icon: const Icon(Icons.receipt_long_outlined),
              ),
            ],
            if (canPrice) ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => openPricing(context),
                tooltip: 'تسعير سريع (Ctrl+Shift+P)',
                icon: const Icon(Icons.sell_outlined),
              ),
            ],
            if (canStocktake) ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => openStocktake(context),
                tooltip: 'الجرد الشامل (Ctrl+Shift+J)',
                icon: const Icon(Icons.fact_check_outlined),
              ),
            ],
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => openReceive(context, ref),
              icon: const Icon(Icons.add_box_outlined),
              label: const Text('استلام بضاعة (Ctrl+R)'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => openAddProduct(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('صنف جديد (Ctrl+N)'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ---------------- الصف الثاني: فلاتر سريعة + التصنيف + الترتيب ----------------
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final f in InventoryFilter.values)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          showCheckmark: false,
                          label: Text(f.label),
                          selected: query.filter == f,
                          labelStyle: TextStyle(
                            color: query.filter == f
                                ? AppColors.primary
                                : AppColors.textPrimary,
                            fontWeight: query.filter == f
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          side: BorderSide(
                            color: query.filter == f
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                          onSelected: (_) => notifier.setFilter(f),
                        ),
                      ),
                    FilterChip(
                      label: const Text('عرض الموقوف'),
                      selected: query.showInactive,
                      onSelected: (_) => notifier.toggleInactive(),
                    ),
                    if (query.hasActiveFilters) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: notifier.reset,
                        icon: const Icon(
                          Icons.filter_alt_off_outlined,
                          size: 18,
                        ),
                        label: const Text('مسح الفلاتر'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<int?>(
                key: ValueKey('cat-${query.categoryId}-${categories.length}'),
                initialValue: query.categoryId,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.category_outlined, size: 20),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('كل التصنيفات'),
                  ),
                  for (final c in categories)
                    DropdownMenuItem<int?>(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: notifier.setCategory,
              ),
            ),
            const SizedBox(width: 10),
            PopupMenuButton<InventorySort>(
              tooltip: 'ترتيب',
              initialValue: query.sort,
              onSelected: notifier.setSort,
              itemBuilder: (_) => [
                for (final s in InventorySort.values)
                  CheckedPopupMenuItem(
                    value: s,
                    checked: s == query.sort,
                    child: Text(s.label),
                  ),
              ],
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.sort,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      query.sort.label,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
