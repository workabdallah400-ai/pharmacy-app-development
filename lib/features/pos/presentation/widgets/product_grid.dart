import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/drug_image_resolver.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/cart_notifier.dart';
import '../../application/pos_providers.dart';
import '../../domain/pos_product.dart';
import '../pos_actions.dart';

/// شبكة الأصناف (نتائج البحث)
class ProductGrid extends ConsumerWidget {
  const ProductGrid({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(posSearchResultsProvider);
    final cart = ref.watch(cartProvider);

    return results.when(
      skipLoadingOnReload: true, // لا وميض أثناء الكتابة
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          'تعذر تحميل الأصناف: $e',
          style: TextStyle(color: AppColors.danger),
        ),
      ),
      data: (products) {
        if (products.isEmpty) {
          return const _EmptyResults();
        }
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final cardHeight = (275.0 * textScale).clamp(265.0, 315.0);
        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 12),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisExtent: cardHeight,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: products.length,
          itemBuilder: (context, i) {
            final p = products[i];
            final available =
                p.sellableQuantity - cart.reservedSubQuantity(p.id);
            return ProductCard(
              product: p,
              availableSubUnits: available,
              onAdd: ({bool bySubUnit = false}) {
                final error = ref
                    .read(cartProvider.notifier)
                    .addProduct(p, bySubUnit: bySubUnit);
                reportCartResult(context, error);
                focusPosSearch(ref);
              },
            );
          },
        );
      },
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 56, color: AppColors.textMuted),
          const SizedBox(height: 12),
          const Text(
            'لا توجد أصناف مطابقة',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'جرّب البحث بالمادة الفعالة أو اختر تصنيفاً آخر',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

typedef AddCallback = void Function({bool bySubUnit});

/// بطاقة صنف
class ProductCard extends StatefulWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.availableSubUnits,
    required this.onAdd,
  });

  final PosProduct product;

  /// المتاح بعد خصم ما في السلة (بالوحدة الصغرى)
  final int availableSubUnits;
  final AddCallback onAdd;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final available = widget.availableSubUnits;
    final out = available <= 0;
    final low = !out && available <= p.reorderLevel;
    final days = p.daysToNearestExpiry;
    final nearExpiry = days != null && days <= 60;

    final stockColor = out
        ? AppColors.danger
        : low
        ? AppColors.warning
        : AppColors.success;

    final imgProvider = DrugImageResolver.resolveImage(
      imagePath: p.imagePath,
      productName: p.name,
    );

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: out ? 0.6 : 1,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: _hover && !out ? AppColors.surfaceHover : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hover && !out
                  ? AppColors.primary.withValues(alpha: 0.6)
                  : AppColors.border,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: out ? null : () => widget.onAdd(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ---------------- صورة الصنف المدمجة + الشارات ----------------
                  Stack(
                    children: [
                      Container(
                        height: 80,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHover.withValues(alpha: 0.4),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(13),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: imgProvider != null
                            ? Padding(
                                padding: const EdgeInsets.all(4),
                                child: Image(
                                  image: imgProvider,
                                  fit: BoxFit.contain,
                                ),
                              )
                            : Center(
                                child: Icon(
                                  Icons.medication_outlined,
                                  size: 38,
                                  color: AppColors.textMuted.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                              ),
                      ),
                      PositionedDirectional(
                        top: 6,
                        start: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.border.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: p.categoryColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 80),
                                child: Text(
                                  p.categoryName ?? 'بدون تصنيف',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 6,
                        end: 6,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (nearExpiry)
                              Tooltip(
                                message:
                                    'أقرب صلاحية: ${Fmt.expiry(p.nearestExpiry!)} (${Fmt.number(days)} يوم)',
                                child: Container(
                                  margin: const EdgeInsetsDirectional.only(
                                    end: 4,
                                  ),
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface.withValues(
                                      alpha: 0.9,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.hourglass_bottom,
                                    size: 13,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            if (p.requiresPrescription) const _RxBadge(),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // ---------------- تفاصيل الصنف وأزرار البيع ----------------
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // اسم الصنف التجاري
                          Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          if (p.genericName != null &&
                              p.genericName!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              p.genericName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                          const Spacer(),

                          // سعر العلبة + سعر الشريط
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                Fmt.egp(p.sellPricePiasters),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '/ ${p.unitName}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (p.canSellSubUnit) ...[
                                const Spacer(),
                                Text(
                                  '${p.subUnitDisplayName}: ${Fmt.egp(p.subUnitPricePiasters)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),

                          // الرصيد
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: stockColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  out ? 'نفد' : p.formatQuantity(available),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: stockColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (p.canSellSubUnit) ...[
                                const SizedBox(width: 4),
                                Text(
                                  '(${p.perUnit} ${p.subUnitDisplayName}/علبة)',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),

                          // أزرار البيع السريع (علبة / شريط)
                          if (out)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'غير متوفر بالمخزن',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          else if (p.canSellSubUnit)
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => widget.onAdd(bySubUnit: false),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 5,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppColors.primary.withValues(
                                            alpha: 0.4,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        '+ علبة',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => widget.onAdd(bySubUnit: true),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 5,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppColors.primary.withValues(
                                            alpha: 0.7,
                                          ),
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Text(
                                        '+ ${p.subUnitDisplayName}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => widget.onAdd(bySubUnit: false),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  '+ إضافة للسلة',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                        ],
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

class _RxBadge extends StatelessWidget {
  const _RxBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'روشتة',
        style: TextStyle(
          fontSize: 10,
          color: AppColors.info,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
