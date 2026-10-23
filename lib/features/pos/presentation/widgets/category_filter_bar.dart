import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/pos_providers.dart';

/// شريط فلترة الأصناف حسب التصنيف الدوائي
class CategoryFilterBar extends ConsumerWidget {
  const CategoryFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(posCategoriesProvider).value ?? const [];
    final selected = ref.watch(posCategoryFilterProvider);
    final notifier = ref.read(posCategoryFilterProvider.notifier);

    Widget chip({required String label, required int? id, Color? color}) {
      final isSelected = selected == id;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          showCheckmark: false,
          selected: isSelected,
          avatar: color == null
              ? const Icon(Icons.apps, size: 16)
              : Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
          label: Text(label),
          labelStyle: TextStyle(
            color: isSelected ? AppColors.primary : AppColors.textPrimary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
          side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.border,
          ),
          onSelected: (_) {
            notifier.select(id);
            ref.read(posSearchFocusProvider).requestFocus();
          },
        ),
      );
    }

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(label: 'كل الأصناف', id: null),
          for (final c in categories)
            chip(
              label: c.name,
              id: c.id,
              color:
                  AppColors.categoryPalette[c.colorIndex %
                      AppColors.categoryPalette.length],
            ),
        ],
      ),
    );
  }
}
