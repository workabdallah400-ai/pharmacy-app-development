import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../sales/printing/receipt_printer.dart';
import '../../shifts/presentation/widgets/shift_dialogs.dart';
import '../application/cart_notifier.dart';
import '../application/pos_providers.dart';
import '../domain/cart_item.dart';
import 'widgets/checkout_dialog.dart';
import 'widgets/discount_dialog.dart';
import 'widgets/receipt_dialog.dart';

/// إجراءات الكاشير المشتركة بين الأزرار واختصارات لوحة المفاتيح

/// إعادة التركيز لحقل البحث (ليستقبل قارئ الباركود فوراً)
void focusPosSearch(WidgetRef ref) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    ref.read(posSearchFocusProvider).requestFocus();
  });
}

/// عرض نتيجة عملية على السلة (رسالة خطأ إن وُجدت)
void reportCartResult(BuildContext context, String? error) {
  if (error != null) showAppSnack(context, error, kind: SnackKind.warning);
}

/// F12 — إتمام البيع
Future<void> runCheckout(BuildContext context, WidgetRef ref) async {
  if (ref.read(cartProvider).isEmpty) {
    showAppSnack(
      context,
      'السلة فارغة — أضف صنفاً أولاً',
      kind: SnackKind.warning,
    );
    return;
  }

  // الوردية: إن كان الإعداد يتطلب وردية مفتوحة نطلب فتحها أولاً
  if (!await ensureShiftOpen(context, ref)) {
    focusPosSearch(ref);
    return;
  }
  if (!context.mounted) return;

  final sale = await showCheckoutDialog(context);
  if (!context.mounted) return;

  if (sale != null) {
    // فتح معاينة الطباعة تلقائياً إن كان الإعداد مفعلاً
    final settings = await ref.read(settingsProvider.future);
    if (!context.mounted) return;
    if (settings['auto_print_after_sale'] == '1') {
      await printSaleReceipt(context, sale.result.saleId, duplicate: false);
      if (!context.mounted) return;
    }
    await showReceiptDialog(context, sale);
    if (!context.mounted) return;
    showAppSnack(
      context,
      'تم حفظ الفاتورة ${sale.result.invoiceNumber} بقيمة ${Fmt.egp(sale.result.totalPiasters)}',
      kind: SnackKind.success,
    );
  }
  focusPosSearch(ref);
}

/// F8 — خصم على الفاتورة كاملة
Future<void> editInvoiceDiscount(BuildContext context, WidgetRef ref) async {
  final cart = ref.read(cartProvider);
  if (cart.isEmpty) {
    showAppSnack(
      context,
      'أضف أصنافاً للسلة قبل إضافة خصم',
      kind: SnackKind.warning,
    );
    return;
  }
  final result = await showDiscountDialog(
    context,
    title: 'خصم على الفاتورة',
    subtitle: 'يُطبّق بعد خصومات الأصناف',
    basePiasters: cart.afterItemsDiscountPiasters,
    current: cart.invoiceDiscount,
  );
  if (!context.mounted) return;
  if (result != null) {
    ref.read(cartProvider.notifier).setInvoiceDiscount(result);
  }
  focusPosSearch(ref);
}

/// F7 — خصم على صنف معيّن
Future<void> editItemDiscount(
  BuildContext context,
  WidgetRef ref,
  CartItem item,
) async {
  final result = await showDiscountDialog(
    context,
    title: 'خصم على الصنف',
    subtitle:
        '${item.product.name} — ${Fmt.number(item.quantity)} ${item.unitLabel}',
    basePiasters: item.grossPiasters,
    current: item.discount,
  );
  if (!context.mounted) return;
  if (result != null) {
    ref.read(cartProvider.notifier).setItemDiscount(item.key, result);
  }
  focusPosSearch(ref);
}

Future<void> editSelectedItemDiscount(
  BuildContext context,
  WidgetRef ref,
) async {
  final item = ref.read(cartProvider).selectedItem;
  if (item == null) {
    showAppSnack(context, 'حدد صنفاً في السلة أولاً', kind: SnackKind.info);
    return;
  }
  await editItemDiscount(context, ref, item);
}

/// Ctrl+Delete — تفريغ السلة بعد التأكيد
Future<void> confirmClearCart(BuildContext context, WidgetRef ref) async {
  if (ref.read(cartProvider).isEmpty) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('تفريغ السلة'),
      content: const Text('هل تريد حذف جميع الأصناف من الفاتورة الحالية؟'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          autofocus: true,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('نعم، تفريغ'),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (ok == true) ref.read(cartProvider.notifier).clear();
  focusPosSearch(ref);
}
