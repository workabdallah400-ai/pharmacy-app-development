import 'package:flutter/material.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../sales/printing/receipt_printer.dart';
import '../../domain/cart_item.dart';
import '../../domain/pos_product.dart';

/// إيصال الفاتورة بعد نجاح البيع + تفاصيل الصرف من التشغيلات (FEFO)
Future<void> showReceiptDialog(BuildContext context, CompletedSale sale) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ReceiptDialog(sale: sale),
  );
}

class _ReceiptDialog extends StatelessWidget {
  const _ReceiptDialog({required this.sale});
  final CompletedSale sale;

  @override
  Widget build(BuildContext context) {
    final r = sale.result;

    // الأصناف المميزة (قد يتكرر الصنف بسطرين: علبة + شريط)
    final products = <int, PosProduct>{
      for (final i in sale.items) i.product.id: i.product,
    };

    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      title: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              color: AppColors.success,
              size: 40,
            ),
          ),
          const SizedBox(height: 12),
          const Text('تم البيع بنجاح'),
          const SizedBox(height: 4),
          Text(
            'فاتورة رقم ${r.invoiceNumber}',
            textDirection: TextDirection.rtl,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${Fmt.dayName(r.createdAt)} — ${Fmt.time(r.createdAt)}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ---------------- البنود ----------------
              _Section(
                title: 'الأصناف',
                child: Column(
                  children: [
                    for (final item in sale.items) _ItemRow(item: item),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ---------------- الإجماليات ----------------
              _Section(
                title: 'الحساب',
                child: Column(
                  children: [
                    _AmountRow(
                      'الإجمالي قبل الخصم',
                      Fmt.egp(r.subtotalPiasters),
                    ),
                    if (r.itemsDiscountPiasters > 0)
                      _AmountRow(
                        'خصم الأصناف',
                        '− ${Fmt.egp(r.itemsDiscountPiasters)}',
                        color: AppColors.warning,
                      ),
                    if (r.invoiceDiscountPiasters > 0)
                      _AmountRow(
                        'خصم الفاتورة',
                        '− ${Fmt.egp(r.invoiceDiscountPiasters)}',
                        color: AppColors.warning,
                      ),
                    const Divider(height: 18),
                    _AmountRow(
                      'الإجمالي',
                      Fmt.egp(r.totalPiasters),
                      big: true,
                      color: AppColors.primary,
                    ),
                    _AmountRow(
                      'طريقة الدفع',
                      r.isCredit ? 'آجل على الحساب' : r.paymentMethod.label,
                    ),
                    if (r.isCredit) ...[
                      if (r.customerName != null)
                        _AmountRow('العميل', r.customerName!),
                      _AmountRow(
                        'المضاف على الحساب',
                        Fmt.egp(r.creditPiasters),
                        big: true,
                        color: AppColors.warning,
                      ),
                    ] else if (r.paymentMethod == PaymentMethod.cash) ...[
                      _AmountRow('المدفوع', Fmt.egp(r.paidPiasters)),
                      _AmountRow(
                        'الباقي',
                        Fmt.egp(r.changePiasters),
                        big: true,
                        color: AppColors.success,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ---------------- FEFO ----------------
              _Section(
                title: 'الصرف من التشغيلات (الأقرب انتهاءً أولاً — FEFO)',
                icon: Icons.inventory_2_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in r.allocations.entries)
                      if (products[entry.key] != null)
                        _FefoBlock(
                          product: products[entry.key]!,
                          allocations: entry.value,
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinedButton.icon(
          onPressed: () =>
              printSaleReceipt(context, sale.result.saleId, duplicate: false),
          icon: const Icon(Icons.print_outlined),
          label: const Text('طباعة الإيصال'),
        ),
        SizedBox(
          width: 260,
          child: FilledButton.icon(
            autofocus: true, // Enter يبدأ فاتورة جديدة مباشرة
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('فاتورة جديدة (Enter)'),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.icon});
  final String title;
  final Widget child;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});
  final CartItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${Fmt.number(item.quantity)} ${item.unitLabel} × ${Fmt.egp(item.unitPricePiasters)}'
                  '${item.discountPiasters > 0 ? ' • خصم ${item.discount.label}' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            Fmt.egp(item.netPiasters),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.color, this.big = false});
  final String label;
  final String value;
  final Color? color;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: big ? AppColors.textPrimary : AppColors.textSecondary,
              fontWeight: big ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: color ?? AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: big ? 18 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _FefoBlock extends StatelessWidget {
  const _FefoBlock({required this.product, required this.allocations});
  final PosProduct product;
  final List<FefoAllocation> allocations;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            product.name,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < allocations.length; i++)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Fmt.daysUntil(allocations[i].expiryDate) <= 30
                      ? AppColors.warning.withValues(alpha: 0.4)
                      : AppColors.borderSoft,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      Fmt.number(i + 1),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('تشغيلة ', style: _muted),
                  Text(
                    allocations[i].batchNumber,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'صلاحية ${Fmt.expiry(allocations[i].expiryDate)}',
                    style: _muted,
                  ),
                  const Spacer(),
                  Text(
                    product.formatQuantity(allocations[i].quantity),
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static const _muted = TextStyle(color: AppColors.textSecondary, fontSize: 12);
}
