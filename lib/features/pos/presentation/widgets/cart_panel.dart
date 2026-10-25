import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/cart_notifier.dart';
import '../../application/pos_providers.dart';
import '../../domain/cart_item.dart';
import '../pos_actions.dart';
import 'cart_item_tile.dart';
import 'held_carts_dialog.dart';

/// لوحة الفاتورة الحالية (السلة + الإجماليات + زر الدفع)
class CartPanel extends ConsumerWidget {
  const CartPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final heldCount = ref.watch(heldCartsProvider).value?.length ?? 0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------------- الرأس ----------------
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                const Icon(Icons.receipt_long, color: AppColors.primary),
                const SizedBox(width: 10),
                const Text(
                  'الفاتورة الحالية',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 10),
                if (!cart.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${Fmt.number(cart.linesCount)} صنف',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: 'تعليق الفاتورة (Ctrl+H)',
                  onPressed: cart.isEmpty
                      ? null
                      : () => showHoldCartDialog(context, ref),
                  icon: const Icon(Icons.pause_circle_outline),
                ),
                Badge(
                  isLabelVisible: heldCount > 0,
                  label: Text(Fmt.number(heldCount)),
                  child: IconButton(
                    tooltip: 'الفواتير المعلّقة (Ctrl+Shift+H)',
                    onPressed: () => showHeldCartsDialog(context, ref),
                    icon: const Icon(Icons.playlist_play),
                  ),
                ),
                IconButton(
                  tooltip: 'تفريغ السلة (Ctrl+Delete)',
                  onPressed: cart.isEmpty
                      ? null
                      : () => confirmClearCart(context, ref),
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
              ],
            ),
          ),
          const Divider(),

          // ---------------- البنود ----------------
          Expanded(
            child: cart.isEmpty
                ? const _EmptyCart()
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: cart.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final item = cart.items[i];
                      return CartItemTile(
                        key: ValueKey(item.key),
                        item: item,
                        index: i,
                        selected: item.key == cart.selectedKey,
                      );
                    },
                  ),
          ),
          const Divider(),

          // ---------------- الإجماليات ----------------
          _Totals(cart: cart),

          // ---------------- زر الدفع ----------------
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(
              height: 58,
              child: FilledButton(
                onPressed: cart.isEmpty
                    ? null
                    : () => runCheckout(context, ref),
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: AppColors.surfaceAlt,
                  textStyle: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.point_of_sale),
                    const SizedBox(width: 10),
                    const Text('إتمام البيع'),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('F12', style: TextStyle(fontSize: 11)),
                    ),
                    const Spacer(),
                    Text(Fmt.egp(cart.totalPiasters)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_basket_outlined,
                size: 38,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'السلة فارغة',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'امسح باركود الصنف أو ابحث عنه\nثم اضغط Enter أو انقر على البطاقة',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _Totals extends ConsumerWidget {
  const _Totals({required this.cart});
  final CartState cart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasInvoiceDiscount = cart.invoiceDiscountPiasters > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          _row('الإجمالي قبل الخصم', Fmt.egp(cart.subtotalPiasters)),
          if (cart.itemsDiscountPiasters > 0)
            _row(
              'خصم الأصناف',
              '− ${Fmt.egp(cart.itemsDiscountPiasters)}',
              color: AppColors.warning,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                const Text(
                  'خصم الفاتورة',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: cart.isEmpty
                      ? null
                      : () => editInvoiceDiscount(context, ref),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                  ),
                  icon: Icon(
                    hasInvoiceDiscount ? Icons.edit_outlined : Icons.add,
                    size: 16,
                  ),
                  label: Text(
                    hasInvoiceDiscount
                        ? '${cart.invoiceDiscount.label} (F8)'
                        : 'إضافة (F8)',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const Spacer(),
                Text(
                  hasInvoiceDiscount
                      ? '− ${Fmt.egp(cart.invoiceDiscountPiasters)}'
                      : '—',
                  style: TextStyle(
                    color: hasInvoiceDiscount
                        ? AppColors.warning
                        : AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'الإجمالي المستحق',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                Fmt.egp(cart.totalPiasters),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          if (cart.totalDiscountPiasters > 0)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                'وفّر العميل ${Fmt.egp(cart.totalDiscountPiasters)}',
                style: const TextStyle(fontSize: 12, color: AppColors.success),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: color ?? AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
