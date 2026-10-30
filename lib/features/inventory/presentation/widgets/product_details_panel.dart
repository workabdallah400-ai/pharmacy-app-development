import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/drug_image_resolver.dart';
import '../../../../core/utils/formatters.dart';
import '../../../users/application/users_providers.dart';
import '../../../users/domain/user_models.dart';
import '../../application/inventory_providers.dart';
import '../../domain/inventory_models.dart';
import '../inventory_ui_actions.dart';
import 'label_print_dialog.dart';

/// لوحة تفاصيل الصنف المحدد (التشغيلات + الحركات)
class ProductDetailsPanel extends ConsumerWidget {
  const ProductDetailsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = ref.watch(selectedProductProvider);

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: product.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(
          message: 'خطأ: $e',
          onRetry: () => ref.invalidate(selectedProductProvider),
        ),
        data: (p) => p == null
            ? const Center(child: Text('الصنف غير موجود'))
            : DefaultTabController(
                length: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(product: p),
                    const Divider(height: 1),
                    TabBar(
                      indicatorColor: AppColors.primary,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: AppColors.textSecondary,
                      indicatorSize: TabBarIndicatorSize.tab,
                      labelStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      tabs: [
                        const Tab(
                          icon: Icon(Icons.layers_outlined, size: 20),
                          text: 'التشغيلات (FEFO)',
                        ),
                        const Tab(
                          icon: Icon(Icons.history, size: 20),
                          text: 'سجل الحركات',
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _BatchesTab(product: p),
                          _MovementsTab(product: p),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, color: AppColors.danger, size: 32),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
//  الرأس
// =============================================================================

class _Header extends ConsumerWidget {
  const _Header({required this.product});
  final InventoryItem product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    final days = p.daysToExpiry;
    final imgProvider = DrugImageResolver.resolveImage(
      imagePath: p.imagePath,
      productName: p.name,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                margin: const EdgeInsetsDirectional.only(end: 12),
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
                        size: 26,
                        color: AppColors.textMuted,
                      ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (p.genericName != null &&
                        p.genericName!.trim().isNotEmpty)
                      Text(
                        p.genericName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إغلاق',
                onPressed: ref.read(selectedProductIdProvider.notifier).clear,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Chip(
                label: p.categoryName ?? 'بدون تصنيف',
                color: p.categoryColor,
              ),
              _Chip(label: p.stockLevel.label, color: p.stockLevel.color),
              if (p.requiresPrescription)
                _Chip(label: 'روشتة', color: AppColors.info),
              if (p.barcode != null && p.barcode!.trim().isNotEmpty)
                Tooltip(
                  message: 'انقر لمسح أو تعديل الباركود',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => openQuickBarcode(context, ref, p),
                    child: _Chip(
                      label: '📷 ${p.barcode!}',
                      color: AppColors.primary,
                      ltr: true,
                    ),
                  ),
                )
              else
                Tooltip(
                  message: 'امسح الباركود بجهاز الاسكانر',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => openQuickBarcode(context, ref, p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.qr_code_scanner,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '+ تعيين باركود (F3)',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (p.manufacturer != null && p.manufacturer!.trim().isNotEmpty)
                _Chip(label: p.manufacturer!, color: AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _MiniStat(
                label: 'الرصيد الصالح',
                value: p.sellableQuantity == 0
                    ? 'لا يوجد'
                    : p.formatQuantity(p.sellableQuantity),
                color: p.stockLevel.color,
              ),
              _MiniStat(
                label: 'سعر ${p.unitName}',
                value: Fmt.egp(p.sellPricePiasters),
                hint: p.hasSubUnit && p.allowSubUnitSale
                    ? '${p.subUnitName}: ${Fmt.egp(p.subUnitPricePiasters ?? (p.sellPricePiasters / p.perUnit).round())}'
                    : null,
              ),
              _MiniStat(
                label: 'أقرب انتهاء',
                value: p.nearestExpiry == null
                    ? '—'
                    : Fmt.expiry(p.nearestExpiry!),
                hint: days == null ? null : 'بعد ${Fmt.number(days)} يوم',
                color: days == null
                    ? null
                    : ExpiryStatus.of(
                        days,
                        nearDays: ref.watch(nearExpiryDaysProvider),
                      ).color,
              ),
              _MiniStat(
                label: 'حد الطلب',
                value: p.reorderLevel == 0
                    ? '—'
                    : p.formatQuantity(p.reorderLevel),
                isLast: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => openReceive(context, ref, product: p),
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: const Text('استلام تشغيلة'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => openEditProduct(context, ref, p),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('تعديل'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'مسح / تعيين باركود (F3)',
                onPressed: () => openQuickBarcode(context, ref, p),
                icon: const Icon(Icons.qr_code_scanner),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'طباعة ملصقات',
                onPressed: () => showLabelPrintDialog(context, p),
                icon: const Icon(Icons.qr_code_2),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: p.isActive ? 'إيقاف الصنف' : 'تفعيل الصنف',
                onPressed: () => toggleProductActive(context, ref, p),
                icon: Icon(
                  p.isActive ? Icons.block : Icons.check_circle_outline,
                  color: p.isActive ? AppColors.danger : AppColors.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, this.ltr = false});
  final String label;
  final Color color;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
        style: TextStyle(
          fontSize: 11.5,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.hint,
    this.color,
    this.isLast = false,
  });
  final String label;
  final String value;
  final String? hint;
  final Color? color;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: EdgeInsetsDirectional.only(end: isLast ? 0 : 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: color ?? AppColors.textPrimary,
              ),
            ),
            if (hint != null)
              Text(
                hint!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
//  تبويب التشغيلات
// =============================================================================

class _BatchesTab extends ConsumerStatefulWidget {
  const _BatchesTab({required this.product});
  final InventoryItem product;

  @override
  ConsumerState<_BatchesTab> createState() => _BatchesTabState();
}

class _BatchesTabState extends ConsumerState<_BatchesTab> {
  bool _includeEmpty = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final batches = ref.watch(
      productBatchesProvider((productId: p.id, includeEmpty: _includeEmpty)),
    );
    final nearDays = ref.watch(nearExpiryDaysProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'الكاشير يصرف دائماً من التشغيلة الأقرب انتهاءً',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ),
              FilterChip(
                label: const Text(
                  'عرض المستنفدة',
                  style: TextStyle(fontSize: 12),
                ),
                selected: _includeEmpty,
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _includeEmpty = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: batches.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _ErrorView(
              message: 'خطأ: $e',
              onRetry: () => ref.invalidate(
                productBatchesProvider((
                  productId: p.id,
                  includeEmpty: _includeEmpty,
                )),
              ),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.layers_clear_outlined,
                        size: 44,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _includeEmpty
                            ? 'لا توجد تشغيلات لهذا الصنف'
                            : 'لا توجد تشغيلات بها رصيد',
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: () => openReceive(context, ref, product: p),
                        icon: const Icon(Icons.add),
                        label: const Text('استلام تشغيلة'),
                      ),
                    ],
                  ),
                );
              }
              final orders = <int?>[];
              var next = 0;
              for (final b in list) {
                orders.add(!b.isExpired && b.quantity > 0 ? ++next : null);
              }
              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) => _BatchCard(
                  product: p,
                  batch: list[i],
                  fefoOrder: orders[i],
                  nearDays: nearDays,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BatchCard extends ConsumerWidget {
  const _BatchCard({
    required this.product,
    required this.batch,
    required this.fefoOrder,
    required this.nearDays,
  });

  final InventoryItem product;
  final BatchInfo batch;
  final int? fefoOrder;
  final int nearDays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = batch;
    final status = ExpiryStatus.of(b.daysLeft, nearDays: nearDays);
    final isNext = fefoOrder == 1;
    final empty = b.quantity == 0;
    final canManage = ref.watch(authProvider).can(AppPermission.stocktake);

    final value = (b.costPiasters * b.quantity / product.perUnit).round();

    return Opacity(
      opacity: empty ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: b.isExpired && !empty
              ? AppColors.danger.withValues(alpha: 0.06)
              : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isNext
                ? AppColors.primary
                : b.isExpired && !empty
                ? AppColors.danger.withValues(alpha: 0.5)
                : AppColors.border,
            width: isNext ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fefoOrder == null
                        ? AppColors.background
                        : AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: fefoOrder == null
                      ? Icon(
                          b.isExpired ? Icons.block : Icons.remove,
                          size: 14,
                          color: AppColors.textMuted,
                        )
                      : Text(
                          Fmt.number(fefoOrder!),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b.batchNumber,
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (isNext)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'التالية في الصرف',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (canManage) ...[
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    tooltip: 'إجراءات التشغيلة',
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (v) {
                      if (v == 'edit') {
                        openBatchEdit(context, ref, product, b);
                      } else if (v == 'writeoff') {
                        writeOffBatch(context, ref, product, b);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            const Text('تعديل التشغيلة'),
                          ],
                        ),
                      ),
                      if (!empty)
                        PopupMenuItem(
                          value: 'writeoff',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_forever_outlined,
                                size: 18,
                                color: AppColors.danger,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                b.isExpired
                                    ? 'إعدام (منتهية)'
                                    : 'إعدام (تالفة)',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _kv(
                    'الصلاحية',
                    Fmt.expiry(b.expiryDate),
                    sub: b.isExpired
                        ? 'منتهية منذ ${Fmt.number(-b.daysLeft)} يوم'
                        : 'متبقي ${Fmt.number(b.daysLeft)} يوم',
                    color: status == ExpiryStatus.ok ? null : status.color,
                  ),
                ),
                Expanded(
                  child: _kv(
                    'الرصيد',
                    empty ? 'مستنفدة' : product.formatQuantity(b.quantity),
                    sub: 'من ${product.formatQuantity(b.initialQuantity)}',
                  ),
                ),
                Expanded(
                  child: _kv(
                    'التكلفة',
                    Fmt.egp(b.costPiasters),
                    sub: empty ? null : 'القيمة ${Fmt.egp(value)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: b.remainingRatio,
                minHeight: 5,
                backgroundColor: AppColors.background,
                color: b.isExpired ? AppColors.danger : status.color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${b.supplierName ?? 'مورد غير محدد'} • استلام ${Fmt.date(b.receivedAt)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v, {String? sub, Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        Text(
          v,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: color ?? AppColors.textPrimary,
          ),
        ),
        if (sub != null)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
      ],
    );
  }
}

// =============================================================================
//  تبويب الحركات
// =============================================================================

class _MovementsTab extends ConsumerWidget {
  const _MovementsTab({required this.product});
  final InventoryItem product;

  static final _dateFmt = DateFormat('d MMM y — hh:mm a', 'ar_EG');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movements = ref.watch(productMovementsProvider(product.id));

    return movements.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorView(
        message: 'خطأ: $e',
        onRetry: () => ref.invalidate(productMovementsProvider(product.id)),
      ),
      data: (list) => list.isEmpty
          ? Center(
              child: Text(
                'لا توجد حركات بعد',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final m = list[i];
                final incoming = m.quantity > 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: m.type.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          incoming ? Icons.south_west : Icons.north_east,
                          size: 18,
                          color: m.type.color,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  m.type.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                if (m.batchNumber != null &&
                                    m.batchNumber!.trim().isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      m.batchNumber!,
                                      textDirection: TextDirection.ltr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              [
                                if (m.reference != null &&
                                    m.reference!.trim().isNotEmpty)
                                  m.reference!.trim(),
                                Fmt.digits(_dateFmt.format(m.createdAt)),
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${incoming ? '+' : '−'} ${product.formatQuantity(m.quantity.abs())}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: incoming
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
