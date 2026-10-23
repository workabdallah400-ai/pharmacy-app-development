import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/sales_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../shifts/presentation/widgets/shift_dialogs.dart';
import '../domain/sales_models.dart';
import '../printing/receipt_printer.dart';
import 'widgets/return_dialog.dart';

/// فتح حوار المرتجع لفاتورة — ثم عرض النتيجة وعرض طباعة إيصال المرتجع
Future<void> openReturnForSale(
  BuildContext context,
  WidgetRef ref,
  int saleId,
) async {
  // نقرأ أحدث نسخة من قاعدة البيانات (ربما تغيرت منذ فتح اللوحة)
  final raw = await ref.read(databaseHelperProvider).getSaleDetailsRaw(saleId);
  if (!context.mounted) return;
  if (raw == null) {
    showAppSnack(context, 'الفاتورة غير موجودة', kind: SnackKind.error);
    return;
  }
  final sale = SaleDetails.fromRaw(raw);
  if (!sale.canReturn) {
    showAppSnack(context, 'هذه الفاتورة مرتجعة بالكامل', kind: SnackKind.info);
    return;
  }

  // المبلغ المسترد يخرج من الدرج ← يجب أن يُحسب على وردية مفتوحة
  if (!await ensureShiftOpen(context, ref) || !context.mounted) return;

  final result = await showReturnDialog(context, sale);
  if (result == null || !context.mounted) return;

  showAppSnack(
    context,
    'تم تسجيل المرتجع ${result.returnNumber} — رُدّ للعميل ${Fmt.egp(result.refundPiasters)}'
    '${result.fullyReturned ? ' (الفاتورة مرتجعة بالكامل)' : ''}',
    kind: SnackKind.success,
    duration: const Duration(seconds: 4),
  );

  final print = await _askPrint(context, result);
  if (print && context.mounted) {
    await printReturnReceipt(
      context,
      saleId: result.saleId,
      returnId: result.returnId,
    );
  }
}

Future<bool> _askPrint(BuildContext context, ReturnResult result) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.check_circle, color: AppColors.success),
          SizedBox(width: 10),
          Text('تم تسجيل المرتجع'),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              Fmt.egp(result.refundPiasters),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const Text(
              'المبلغ المسترد للعميل',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            const Text('هل تريد طباعة إيصال المرتجع للعميل؟'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('لا'),
        ),
        FilledButton.icon(
          autofocus: true,
          onPressed: () => Navigator.of(ctx).pop(true),
          icon: const Icon(Icons.print),
          label: const Text('طباعة الإيصال'),
        ),
      ],
    ),
  );
  return answer ?? false;
}
