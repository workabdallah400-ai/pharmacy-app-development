import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../application/inventory_actions.dart';
import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';
import 'widgets/batch_edit_dialog.dart';
import 'widgets/categories_dialog.dart';
import 'widgets/drug_catalog_import_dialog.dart';
import 'widgets/excel_import_dialog.dart';
import 'widgets/form_fields.dart';
import 'widgets/pricing_dialog.dart';
import 'widgets/product_form_dialog.dart';
import 'widgets/purchase_invoices_dialog.dart';
import 'widgets/quick_barcode_dialog.dart';
import 'widgets/receive_batch_dialog.dart';
import 'widgets/suppliers_dialog.dart';
import 'widgets/stocktake_sheet.dart';

/// إجراءات شاشة المخزون (مشتركة بين الأزرار واختصارات لوحة المفاتيح)

/// Ctrl+N — إضافة صنف
Future<void> openAddProduct(BuildContext context, WidgetRef ref) async {
  final id = await showProductFormDialog(context);
  if (id == null || !context.mounted) return;
  ref.read(selectedProductIdProvider.notifier).select(id);
  showAppSnack(context, 'تمت إضافة الصنف بنجاح', kind: SnackKind.success);
}

/// F3 — مسح أو تعيين باركود الصنف
Future<String?> openQuickBarcode(
  BuildContext context,
  WidgetRef ref,
  InventoryItem item,
) => showQuickBarcodeDialog(
  context,
  productId: item.id,
  productName: item.name,
  currentBarcode: item.barcode,
);

/// تعديل صنف (نقر مزدوج أو زر التعديل)
Future<void> openEditProduct(
  BuildContext context,
  WidgetRef ref,
  InventoryItem item,
) async {
  final id = await showProductFormDialog(context, product: item);
  if (id == null || !context.mounted) return;
  showAppSnack(
    context,
    'تم حفظ تعديلات "${item.name}"',
    kind: SnackKind.success,
  );
}

/// Ctrl+R — استلام بضاعة (لصنف محدد أو اختيار الصنف من الحوار)
Future<void> openReceive(
  BuildContext context,
  WidgetRef ref, {
  InventoryItem? product,
}) async {
  final count = await showReceiveBatchDialog(context, product: product);
  if (count == 0 || !context.mounted) return;
  showAppSnack(
    context,
    count == 1
        ? 'تم استلام البضاعة وتحديث الرصيد'
        : 'تم استلام ${Fmt.number(count)} بنود',
    kind: SnackKind.success,
  );
}

Future<void> openCategories(BuildContext context) =>
    showCategoriesDialog(context);

Future<void> openSuppliers(BuildContext context) =>
    showSuppliersDialog(context);

/// تسعير سريع: جدول أسعار البيع + الهامش + توليد باركود للأصناف الناقصة.
Future<void> openPricing(BuildContext context) async {
  final saved = await showPricingDialog(context);
  if (saved == null || !context.mounted) return;
  if (saved == 0) {
    showAppSnack(context, 'لا توجد تغييرات لحفظها', kind: SnackKind.info);
    return;
  }
  showAppSnack(
    context,
    'تم حفظ أسعار ${Fmt.number(saved)} صنفًا',
    kind: SnackKind.success,
  );
}

/// سجل فواتير المشتريات (عدة أصناف من مورد واحد).
Future<void> openPurchaseInvoices(BuildContext context) =>
    showPurchaseInvoicesDialog(context);

/// الجرد الشامل: كل التشغيلات في ورقة واحدة مع فروق فورية.
Future<void> openStocktake(BuildContext context) async {
  final saved = await showStocktakeSheet(context);
  if (saved && context.mounted) {
    showAppSnack(
      context,
      'تم حفظ الجرد وتحديث الأرصدة',
      kind: SnackKind.success,
    );
  }
}

/// إضافة أصناف دليل الأدوية إلى المخزون برصيد صفر (الأسماء والتصنيفات فقط).
Future<void> openCatalogImport(BuildContext context, WidgetRef ref) async {
  final result = await showDrugCatalogImportDialog(context);
  if (result == null || !context.mounted) return;
  if (result.added == 0) {
    showAppSnack(
      context,
      result.skipped > 0
          ? 'كل أصناف الدليل مضافة بالفعل (${Fmt.number(result.skipped)})'
          : 'لا توجد أصناف للإضافة',
      kind: SnackKind.info,
    );
    return;
  }
  final skipped = result.skipped > 0
      ? ' — تم تخطي ${Fmt.number(result.skipped)} موجود'
      : '';
  showAppSnack(
    context,
    'تمت إضافة ${Fmt.number(result.added)} صنفًا برصيد صفر$skipped.\n'
    'استلم الكميات وحدّد أسعار البيع قبل البيع.',
    kind: SnackKind.success,
    duration: const Duration(seconds: 5),
  );
}

/// إضافة أصناف من ملف Excel (.xlsx) إلى المخزون برصيد صفر.
Future<void> openExcelImport(BuildContext context) async {
  final result = await showExcelImportDialog(context);
  if (result == null || !context.mounted) return;
  if (result.added == 0) {
    showAppSnack(
      context,
      'لم تُضف أصناف جديدة — راجع أخطاء الملف في المعاينة',
      kind: result.errors > 0 ? SnackKind.error : SnackKind.info,
      duration: const Duration(seconds: 5),
    );
    return;
  }
  final parts = <String>['تمت إضافة ${Fmt.number(result.added)} صنفًا'];
  if (result.skipped > 0) {
    parts.add('تخطي ${Fmt.number(result.skipped)} موجود مسبقًا');
  }
  if (result.errors > 0) {
    parts.add('${Fmt.number(result.errors)} صفًا به أخطاء');
  }
  showAppSnack(
    context,
    '${parts.join(' — ')}.\n'
    'الأصناف مضافة برصيد صفر — استلم الكميات وحدّد الأسعار قبل البيع.',
    kind: result.errors > 0 ? SnackKind.warning : SnackKind.success,
    duration: const Duration(seconds: 5),
  );
}

Future<void> openBatchEdit(
  BuildContext context,
  WidgetRef ref,
  InventoryItem product,
  BatchInfo batch,
) async {
  final saved = await showBatchEditDialog(
    context,
    product: product,
    batch: batch,
  );
  if (saved && context.mounted) {
    showAppSnack(
      context,
      'تم تحديث التشغيلة ${batch.batchNumber}',
      kind: SnackKind.success,
    );
  }
}

/// إعدام تشغيلة (منتهية أو تالفة)
Future<void> writeOffBatch(
  BuildContext context,
  WidgetRef ref,
  InventoryItem product,
  BatchInfo batch,
) async {
  final ok = await confirmAction(
    context,
    title: 'إعدام التشغيلة ${batch.batchNumber}',
    message:
        'سيتم تصفير رصيد التشغيلة (${product.formatQuantity(batch.quantity)}) '
        'وتسجيلها كحركة "إعدام".\n'
        'قيمة الخسارة بسعر التكلفة: ${Fmt.egp((batch.costPiasters * batch.quantity / product.perUnit).round())}',
    confirmLabel: 'إعدام التشغيلة',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  await ref
      .read(inventoryActionsProvider)
      .writeOffBatch(
        batch.id,
        reason: batch.isExpired
            ? 'إعدام تشغيلة منتهية الصلاحية'
            : 'إعدام تشغيلة تالفة',
      );
  if (context.mounted) {
    showAppSnack(
      context,
      'تم إعدام التشغيلة ${batch.batchNumber}',
      kind: SnackKind.warning,
    );
  }
}

/// إيقاف / تفعيل صنف (لا نحذف الأصناف لأنها مرتبطة بفواتير سابقة)
Future<void> toggleProductActive(
  BuildContext context,
  WidgetRef ref,
  InventoryItem item,
) async {
  if (item.isActive) {
    final ok = await confirmAction(
      context,
      title: 'إيقاف الصنف',
      message:
          'لن يظهر "${item.name}" في شاشة الكاشير بعد الإيقاف.\n'
          'تبقى بياناته وفواتيره السابقة محفوظة ويمكن إعادة تفعيله في أي وقت.',
      confirmLabel: 'إيقاف',
      danger: true,
    );
    if (!ok || !context.mounted) return;
  }
  await ref
      .read(inventoryActionsProvider)
      .setProductActive(item.id, active: !item.isActive);
  if (!context.mounted) return;
  // إن أوقفنا الصنف وفلتر "عرض الموقوف" غير مفعل — نغلق لوحة التفاصيل
  if (item.isActive && !ref.read(inventoryQueryProvider).showInactive) {
    ref.read(selectedProductIdProvider.notifier).clear();
  }
  showAppSnack(
    context,
    item.isActive ? 'تم إيقاف "${item.name}"' : 'تم تفعيل "${item.name}"',
    kind: item.isActive ? SnackKind.warning : SnackKind.success,
  );
}
