import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/inventory_models.dart';
import 'form_fields.dart';

/// إدارة التصنيفات الدوائية: إضافة، إعادة تسمية، تغيير اللون، ترتيب، حذف
Future<void> showCategoriesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _CategoriesDialog(),
  );
}

class _CategoriesDialog extends ConsumerStatefulWidget {
  const _CategoriesDialog();

  @override
  ConsumerState<_CategoriesDialog> createState() => _CategoriesDialogState();
}

class _CategoriesDialogState extends ConsumerState<_CategoriesDialog> {
  final _name = TextEditingController();
  int _colorIndex = 0;
  int? _editingId; // null = إضافة جديد
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _startEdit(CategoryInfo c) {
    setState(() {
      _editingId = c.id;
      _name.text = c.name;
      _colorIndex = c.colorIndex % AppColors.categoryPalette.length;
      _error = null;
    });
  }

  void _resetForm(List<CategoryInfo> categories) {
    setState(() {
      _editingId = null;
      _name.clear();
      _colorIndex = categories.length % AppColors.categoryPalette.length;
      _error = null;
    });
  }

  Future<void> _submit(List<CategoryInfo> categories) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(inventoryActionsProvider)
          .saveCategory(
            id: _editingId,
            name: _name.text,
            colorIndex: _colorIndex,
          );
      if (!mounted) return;
      showAppSnack(
        context,
        _editingId == null ? 'تمت إضافة التصنيف' : 'تم تحديث التصنيف',
        kind: SnackKind.success,
      );
      _resetForm(categories);
    } on InventoryValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(CategoryInfo c, List<CategoryInfo> categories) async {
    final ok = await confirmAction(
      context,
      title: 'حذف التصنيف',
      message: c.productsCount == 0
          ? 'هل تريد حذف التصنيف "${c.name}"؟'
          : 'التصنيف "${c.name}" يحتوي على ${Fmt.number(c.productsCount)} صنف.\n'
                'عند الحذف ستصبح هذه الأصناف "بدون تصنيف" ولن تُحذف.',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!ok || !mounted) return;
    await ref.read(inventoryActionsProvider).deleteCategory(c.id);
    // إن كان الفلتر الحالي على هذا التصنيف نلغيه
    if (ref.read(inventoryQueryProvider).categoryId == c.id) {
      ref.read(inventoryQueryProvider.notifier).setCategory(null);
    }
    if (_editingId == c.id) _resetForm(categories);
  }

  Future<void> _move(
    List<CategoryInfo> categories,
    int oldIndex,
    int newIndex,
  ) async {
    final ids = categories.map((c) => c.id).toList();
    final id = ids.removeAt(oldIndex);
    ids.insert(newIndex, id);
    await ref.read(inventoryActionsProvider).reorderCategories(ids);
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(inventoryLookupsProvider).value?.categories ??
        const <CategoryInfo>[];
    final editing = _editingId != null;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.category_outlined, color: AppColors.primary),
          SizedBox(width: 10),
          Text('التصنيفات الدوائية'),
        ],
      ),
      content: SizedBox(
        width: 620,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------------- نموذج الإضافة / التعديل ----------------
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: editing ? AppColors.primarySoft : AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: editing
                      ? AppColors.primary.withValues(alpha: 0.5)
                      : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    editing ? 'تعديل التصنيف' : 'إضافة تصنيف جديد',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _name,
                          autofocus: true,
                          decoration: InputDecoration(
                            labelText: 'اسم التصنيف',
                            hintText: 'مثال: أدوية الحساسية',
                            errorText: _error,
                          ),
                          onSubmitted: (_) => _submit(categories),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (editing)
                        TextButton(
                          onPressed: () => _resetForm(categories),
                          child: const Text('إلغاء'),
                        ),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _submit(categories),
                        icon: Icon(editing ? Icons.check : Icons.add),
                        label: Text(editing ? 'حفظ' : 'إضافة'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < AppColors.categoryPalette.length; i++)
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _colorIndex = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: AppColors.categoryPalette[i],
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _colorIndex == i
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            child: _colorIndex == i
                                ? const Icon(
                                    Icons.check,
                                    size: 16,
                                    color: AppColors.background,
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '${Fmt.number(categories.length)} تصنيف',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                const Text(
                  'اسحب ⠿ لإعادة الترتيب (يظهر بنفس الترتيب في الكاشير)',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // ---------------- القائمة ----------------
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: categories.length,
                onReorderItem: (o, n) => _move(categories, o, n),
                itemBuilder: (context, i) {
                  final c = categories[i];
                  final isEditing = c.id == _editingId;
                  return Container(
                    key: ValueKey(c.id),
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: isEditing
                          ? AppColors.primarySoft
                          : AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.borderSoft),
                    ),
                    child: ListTile(
                      dense: true,
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: const Icon(
                          Icons.drag_indicator,
                          color: AppColors.textMuted,
                        ),
                      ),
                      title: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: c.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              c.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text('${Fmt.number(c.productsCount)} صنف نشط'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'تعديل',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () => _startEdit(c),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            hoverColor: AppColors.danger.withValues(
                              alpha: 0.12,
                            ),
                            onPressed: () => _delete(c, categories),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('تم'),
        ),
      ],
    );
  }
}
