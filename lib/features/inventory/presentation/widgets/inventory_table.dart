import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/inventory_providers.dart';
import '../../domain/inventory_models.dart';
import '../inventory_ui_actions.dart';
import 'label_print_dialog.dart';

/// جدول الأصناف — قائمة افتراضية سريعة حتى مع آلاف الأصناف
class InventoryTable extends ConsumerWidget {
  const InventoryTable({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(inventoryListProvider);
    final selectedId = ref.watch(selectedProductIdProvider);
    final nearDays = ref.watch(nearExpiryDaysProvider);
    final query = ref.watch(inventoryQueryProvider);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 860;
          return Column(
            children: [
              _HeaderRow(compact: compact),
              const Divider(height: 1),
              Expanded(
                child: list.when(
                  skipLoadingOnReload: true,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Text(
                      'تعذر تحميل المخزون: $e',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                  data: (items) => items.isEmpty
                      ? _EmptyState(filtered: query.hasActiveFilters)
                      : ListView.builder(
                          itemCount: items.length,
                          itemExtent: 68,
                          itemBuilder: (context, i) => _ProductRow(
                            item: items[i],
                            compact: compact,
                            nearDays: nearDays,
                            selected: items[i].id == selectedId,
                            striped: i.isOdd,
                          ),
                        ),
                ),
              ),
              const Divider(height: 1),
              _Footer(count: list.value?.length),
            ],
          );
        },
      ),
    );
  }
}

/// أعمدة الجدول (flex) — مشتركة بين الرأس والصفوف
abstract final class _Cols {
  static const name = 5;
  static const barcode = 3;
  static const category = 3;
  static const price = 2;
  static const stock = 3;
  static const expiry = 3;
  static const status = 2;
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Widget h(String t, int flex) => Expanded(
      flex: flex,
      child: Text(
        t,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );

    return Container(
      color: AppColors.surfaceAlt,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          h('الصنف', _Cols.name),
          if (!compact) h('الباركود', _Cols.barcode),
          if (!compact) h('التصنيف', _Cols.category),
          h('سعر الجمهور', _Cols.price),
          h('الرصيد الصالح', _Cols.stock),
          h('أقرب انتهاء', _Cols.expiry),
          h('الحالة', _Cols.status),
        ],
      ),
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({
    required this.item,
    required this.compact,
    required this.nearDays,
    required this.selected,
    required this.striped,
  });

  final InventoryItem item;
  final bool compact;
  final int nearDays;
  final bool selected;
  final bool striped;

  Future<void> _showContextMenu(
    BuildContext context,
    WidgetRef ref,
    Offset position,
  ) async {
    ref.read(selectedProductIdProvider.notifier).select(item.id);
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        const PopupMenuItem(
          value: 'edit',
          child: ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('تعديل الصنف'),
            dense: true,
          ),
        ),
        const PopupMenuItem(
          value: 'receive',
          child: ListTile(
            leading: Icon(Icons.local_shipping_outlined),
            title: Text('استلام تشغيلة'),
            dense: true,
          ),
        ),
        const PopupMenuItem(
          value: 'labels',
          child: ListTile(
            leading: Icon(Icons.qr_code_2),
            title: Text('طباعة ملصقات'),
            dense: true,
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'toggle',
          child: ListTile(
            leading: Icon(
              item.isActive ? Icons.block : Icons.check_circle_outline,
            ),
            title: Text(item.isActive ? 'إيقاف الصنف' : 'تفعيل الصنف'),
            dense: true,
          ),
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'edit':
        await openEditProduct(context, ref, item);
      case 'receive':
        await openReceive(context, ref, product: item);
      case 'labels':
        await showLabelPrintDialog(context, item);
      case 'toggle':
        await toggleProductActive(context, ref, item);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = item.stockLevel;
    final days = item.daysToExpiry;
    final expiryStatus = days == null
        ? null
        : ExpiryStatus.of(days, nearDays: nearDays);

    final bg = selected
        ? AppColors.primarySoft
        : striped
        ? AppColors.background.withValues(alpha: 0.35)
        : Colors.transparent;

    return GestureDetector(
      onSecondaryTapDown: (d) =>
          _showContextMenu(context, ref, d.globalPosition),
      child: Material(
        color: bg,
        child: InkWell(
          onTap: () =>
              ref.read(selectedProductIdProvider.notifier).select(item.id),
          onDoubleTap: () => openEditProduct(context, ref, item),
          hoverColor: AppColors.surfaceHover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: selected ? AppColors.primary : Colors.transparent,
                  width: 3,
                ),
                bottom: BorderSide(color: AppColors.borderSoft, width: 0.6),
              ),
            ),
            child: Opacity(
              opacity: item.isActive ? 1 : 0.5,
              child: Row(
                children: [
                  // ---------------- الصنف ----------------
                  Expanded(
                    flex: _Cols.name,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (item.requiresPrescription) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: 'يُصرف بروشتة',
                                child: Icon(
                                  Icons.description_outlined,
                                  size: 15,
                                  color: AppColors.info,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          [
                            item.genericName,
                            if (compact) item.categoryName,
                          ].whereType<String>().join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ---------------- الباركود ----------------
                  if (!compact)
                    Expanded(
                      flex: _Cols.barcode,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          item.barcode ?? '—',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),

                  // ---------------- التصنيف ----------------
                  if (!compact)
                    Expanded(
                      flex: _Cols.category,
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: item.categoryColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              item.categoryName ?? 'بدون تصنيف',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // ---------------- السعر ----------------
                  Expanded(
                    flex: _Cols.price,
                    child: Text(
                      Fmt.egp(item.sellPricePiasters),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),

                  // ---------------- الرصيد ----------------
                  Expanded(
                    flex: _Cols.stock,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.sellableQuantity == 0
                              ? 'لا يوجد'
                              : item.formatQuantity(item.sellableQuantity),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: level.color,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        if (item.expiredQuantity > 0)
                          Text(
                            '+ ${item.formatQuantity(item.expiredQuantity)} منتهي',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.danger,
                            ),
                          ),
                      ],
                    ),
                  ),

                  // ---------------- الصلاحية ----------------
                  Expanded(
                    flex: _Cols.expiry,
                    child: days == null
                        ? Text(
                            '—',
                            style: TextStyle(color: AppColors.textMuted),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                Fmt.expiry(item.nearestExpiry!),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: expiryStatus == ExpiryStatus.ok
                                      ? AppColors.textPrimary
                                      : expiryStatus!.color,
                                ),
                              ),
                              Text(
                                'بعد ${Fmt.number(days)} يوم',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                  ),

                  // ---------------- الحالة ----------------
                  Expanded(
                    flex: _Cols.status,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: level.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          level.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: level.color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends ConsumerWidget {
  const _EmptyState({required this.filtered});
  final bool filtered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            filtered
                ? Icons.filter_alt_off_outlined
                : Icons.inventory_2_outlined,
            size: 56,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(
            filtered ? 'لا توجد أصناف مطابقة للفلاتر' : 'لا توجد أصناف بعد',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (filtered)
            TextButton(
              onPressed: ref.read(inventoryQueryProvider.notifier).reset,
              child: const Text('مسح الفلاتر'),
            )
          else
            FilledButton.icon(
              onPressed: () => openAddProduct(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('أضف أول صنف'),
            ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.count});
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Text(
            count == null ? '...' : '${Fmt.number(count!)} صنف',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Text(
            'نقرة: التفاصيل • نقرتان: تعديل • زر الفأرة الأيمن: المزيد',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
