import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/sales_dao.dart';
import '../../../core/database/shifts_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../shifts/domain/shift_models.dart';
import '../domain/sales_models.dart';
import 'print_preview_dialog.dart';
import 'receipt_pdf.dart';

/// واجهة الطباعة العامة — تُستدعى من الكاشير والفواتير والورديات.
/// تستخدم ProviderScope.containerOf لتعمل من أي BuildContext دون WidgetRef.

ProviderContainer _container(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false);

/// بيانات الصيدلية + مقاس الورق الافتراضي من الإعدادات
Future<(PharmacyInfo, String)> _printSettings(ProviderContainer c) async {
  final s = await c.read(settingsProvider.future);
  return (PharmacyInfo.fromSettings(s), s['receipt_format'] ?? 'roll80');
}

/// طباعة فاتورة بيع — [duplicate] = true يطبع "نسخة مكررة" مع وقت إعادة الطباعة
Future<void> printSaleReceipt(
  BuildContext context,
  int saleId, {
  bool duplicate = true,
}) async {
  final c = _container(context);
  final raw = await c.read(databaseHelperProvider).getSaleDetailsRaw(saleId);
  final (info, format) = await _printSettings(c);
  if (!context.mounted) return;
  if (raw == null) {
    showAppSnack(context, 'الفاتورة غير موجودة', kind: SnackKind.error);
    return;
  }
  final sale = SaleDetails.fromRaw(raw);
  await showPrintPreviewDialog(
    context,
    title: duplicate
        ? 'إعادة طباعة الفاتورة ${sale.invoiceNumber}'
        : 'طباعة الفاتورة ${sale.invoiceNumber}',
    fileName: sale.invoiceNumber,
    initialFormat: format,
    build: (f) => ReceiptPdf.sale(sale, info, format: f, duplicate: duplicate),
  );
}

/// طباعة إيصال مرتجع
Future<void> printReturnReceipt(
  BuildContext context, {
  required int saleId,
  required int returnId,
}) async {
  final c = _container(context);
  final raw = await c.read(databaseHelperProvider).getSaleDetailsRaw(saleId);
  final (info, format) = await _printSettings(c);
  if (!context.mounted) return;
  final sale = raw == null ? null : SaleDetails.fromRaw(raw);
  final ret = sale?.returnById(returnId);
  if (sale == null || ret == null) {
    showAppSnack(context, 'إيصال المرتجع غير موجود', kind: SnackKind.error);
    return;
  }
  await showPrintPreviewDialog(
    context,
    title: 'طباعة إيصال المرتجع ${ret.returnNumber}',
    fileName: ret.returnNumber,
    initialFormat: format,
    build: (f) => ReceiptPdf.returnReceipt(sale, ret, info, format: f),
  );
}

/// طباعة تقرير الوردية: مرحلي (X) إن كانت مفتوحة أو إغلاق (Z) إن كانت مغلقة
Future<void> printShiftReport(BuildContext context, int shiftId) async {
  final c = _container(context);
  final db = c.read(databaseHelperProvider);
  final row = await db.getShiftRow(shiftId);
  if (row == null) {
    if (context.mounted) {
      showAppSnack(context, 'الوردية غير موجودة', kind: SnackKind.error);
    }
    return;
  }
  final totals = await db.shiftTotals(shiftId);
  final moves = (await db.getCashMovements(
    shiftId,
  )).map(CashMovement.fromRow).toList();
  final (info, format) = await _printSettings(c);
  if (!context.mounted) return;

  final shift = Shift.fromRow(row);
  await showPrintPreviewDialog(
    context,
    title: shift.isOpen
        ? 'تقرير مرحلي للوردية ${shift.number}'
        : 'تقرير إغلاق الوردية ${shift.number}',
    fileName: shift.number,
    initialFormat: format,
    build: (f) => ReceiptPdf.shiftReport(shift, totals, moves, info, format: f),
  );
}
