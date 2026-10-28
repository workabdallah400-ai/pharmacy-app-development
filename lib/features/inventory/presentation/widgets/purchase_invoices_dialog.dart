import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../domain/purchase_models.dart';
import 'purchase_invoice_dialog.dart';

/// سجل فواتير المشتريات — إنشاء فاتورة جديدة واستعراض البنود.
Future<void> showPurchaseInvoicesDialog(
  BuildContext context, {
  int? supplierId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _PurchaseInvoicesDialog(supplierId: supplierId),
  );
}

class _PurchaseInvoicesDialog extends ConsumerStatefulWidget {
  const _PurchaseInvoicesDialog({this.supplierId});
  final int? supplierId;

  @override
  ConsumerState<_PurchaseInvoicesDialog> createState() =>
      _PurchaseInvoicesDialogState();
}

class _PurchaseInvoicesDialogState
    extends ConsumerState<_PurchaseInvoicesDialog> {
  List<PurchaseInvoiceSummary> _rows = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await ref
          .read(databaseHelperProvider)
          .getPurchaseInvoices(supplierId: widget.supplierId);
      if (!mounted) return;
      setState(() {
        _rows = rows
            .map(PurchaseInvoiceSummary.fromRow)
            .toList(growable: false);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الفواتير: $e';
      });
    }
  }

  Future<void> _newInvoice() async {
    final id = await showPurchaseInvoiceDialog(
      context,
      initialSupplierId: widget.supplierId,
    );
    if (id == null || !mounted) return;
    await _load();
    if (mounted) {
      showAppSnack(
        context,
        'تم حفظ فاتورة المشتريات واستلام أصنافها',
        kind: SnackKind.success,
      );
    }
  }

  Future<void> _details(PurchaseInvoiceSummary invoice) async {
    final rows = await ref
        .read(databaseHelperProvider)
        .getPurchaseInvoiceItems(invoice.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _InvoiceDetailsDialog(invoice: invoice, items: rows),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.fold<int>(0, (s, r) => s + r.totalPiasters);
    final remaining = _rows.fold<int>(0, (s, r) => s + r.remainingPiasters);

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: Row(
        children: [
          Icon(Icons.receipt_long_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('فواتير المشتريات'),
          const Spacer(),
          Text(
            '${Fmt.number(_rows.length)} فاتورة • الإجمالي ${Fmt.egp(total)} • غير مسدد ${Fmt.egp(remaining)}',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 900,
        height: 520,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Text(_error!, style: TextStyle(color: AppColors.danger)),
              )
            : _rows.isEmpty
            ? Center(
                child: Text(
                  'لا توجد فواتير مشتريات بعد',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            : Column(
                children: [
                  const _Header(),
                  const Divider(height: 8),
                  Expanded(
                    child: ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: AppColors.borderSoft),
                      itemBuilder: (context, i) {
                        final r = _rows[i];
                        return InkWell(
                          onTap: () => _details(r),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.supplierName ?? 'بدون مورد',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        r.invoiceNumber,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    Fmt.date(r.invoiceDate),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                SizedBox(
                                  width: 60,
                                  child: Text(
                                    '${Fmt.number(r.itemsCount)} صنف',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    Fmt.egp(r.totalPiasters),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    Fmt.egp(r.remainingPiasters),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: r.remainingPiasters > 0
                                          ? AppColors.warning
                                          : AppColors.success,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_left,
                                  size: 18,
                                  color: AppColors.textMuted,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _newInvoice,
          icon: const Icon(Icons.add),
          label: const Text('فاتورة جديدة'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: AppColors.textMuted,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('المورد / رقم الفاتورة', style: style)),
          SizedBox(width: 110, child: Text('التاريخ', style: style)),
          SizedBox(width: 60, child: Text('الأصناف', style: style)),
          SizedBox(width: 110, child: Text('الإجمالي', style: style)),
          SizedBox(width: 110, child: Text('المتبقي', style: style)),
          const SizedBox(width: 18),
        ],
      ),
    );
  }
}

class _InvoiceDetailsDialog extends StatelessWidget {
  const _InvoiceDetailsDialog({required this.invoice, required this.items});

  final PurchaseInvoiceSummary invoice;
  final List<Map<String, Object?>> items;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('فاتورة ${invoice.invoiceNumber}'),
      content: SizedBox(
        width: 760,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${invoice.supplierName ?? 'بدون مورد'} • ${Fmt.date(invoice.invoiceDate)}',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final it = items[i];
                  int asInt(String k) => (it[k] as num?)?.toInt() ?? 0;
                  double asDouble(String k) =>
                      (it[k] as num?)?.toDouble() ?? 0.0;
                  final per = asInt('sub_units_per_unit').clamp(1, 100000);
                  final qty = asInt('quantity');
                  final bonus = asInt('bonus_quantity');
                  final cost = asInt('cost_piasters');
                  final discountPct = asDouble('discount_percent');

                  final gross = (cost * qty / per).round();
                  final discountAmt = (gross * (discountPct / 100.0)).round();
                  final lineTotal = gross - discountAmt;

                  final formulaParts = <String>[];
                  formulaParts.add(Fmt.number(qty));
                  if (bonus > 0) {
                    formulaParts.add('+ ${Fmt.number(bonus)} بونص');
                  }
                  formulaParts.add('× ${Fmt.egp(cost)}');
                  if (discountPct > 0) {
                    final dStr = discountPct.toStringAsFixed(
                      discountPct.truncateToDouble() == discountPct ? 0 : 1,
                    );
                    formulaParts.add('(-$dStr%)');
                  }

                  return ListTile(
                    dense: true,
                    title: Text((it['product_name'] as String?) ?? ''),
                    subtitle: Text(
                      'تشغيلة ${it['batch_number']} • صلاحية ${Fmt.expiry((it['expiry_date'] as String?) ?? '')}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: SizedBox(
                      width: 290,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${formulaParts.join(' ')} = ${Fmt.egp(lineTotal)}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (discountAmt > 0)
                            Text(
                              'وفر ${Fmt.egp(discountAmt)}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const Divider(),
            Text(
              invoice.discountPiasters > 0
                  ? 'الإجمالي قبل الخصم: ${Fmt.egp(invoice.subtotalPiasters)} • '
                        'خصم الفاتورة: ${Fmt.egp(invoice.discountPiasters)} • '
                        'الصافي: ${Fmt.egp(invoice.totalPiasters)} • '
                        'المدفوع: ${Fmt.egp(invoice.paidPiasters)} • '
                        'المتبقي: ${Fmt.egp(invoice.remainingPiasters)}'
                  : 'الإجمالي: ${Fmt.egp(invoice.totalPiasters)} • '
                        'المدفوع: ${Fmt.egp(invoice.paidPiasters)} • '
                        'المتبقي: ${Fmt.egp(invoice.remainingPiasters)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
