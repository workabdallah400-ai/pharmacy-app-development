import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../domain/purchase_models.dart';
import 'form_fields.dart';
import 'purchase_invoices_dialog.dart';

/// كشف حساب مورد: مشتريات − مدفوعات − مرتجعات = المستحق، مع سجل الحركات.
Future<void> showSupplierStatementDialog(
  BuildContext context, {
  required int supplierId,
  required String supplierName,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SupplierStatementDialog(
      supplierId: supplierId,
      supplierName: supplierName,
    ),
  );
}

class _SupplierStatementDialog extends ConsumerStatefulWidget {
  const _SupplierStatementDialog({
    required this.supplierId,
    required this.supplierName,
  });

  final int supplierId;
  final String supplierName;

  @override
  ConsumerState<_SupplierStatementDialog> createState() =>
      _SupplierStatementDialogState();
}

class _SupplierStatementDialogState
    extends ConsumerState<_SupplierStatementDialog> {
  SupplierLedger? _ledger;
  List<SupplierLedgerEntry> _entries = const [];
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
      final db = ref.read(databaseHelperProvider);
      final ledger = await db.getSupplierLedger(widget.supplierId);
      final entries = await db.getSupplierLedgerEntries(widget.supplierId);
      if (!mounted) return;
      setState(() {
        _ledger = SupplierLedger.fromMap(ledger);
        _entries = entries
            .map(SupplierLedgerEntry.fromRow)
            .toList(growable: false);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل كشف الحساب: $e';
      });
    }
  }

  Future<void> _addPayment() async {
    final payment =
        await showDialog<({int amountPiasters, String method, String note})>(
          context: context,
          builder: (_) => _PaymentDialog(
            suggested: (_ledger?.balance ?? 0) > 0 ? _ledger!.balance : 0,
          ),
        );
    if (payment == null || payment.amountPiasters <= 0 || !mounted) return;
    try {
      await ref
          .read(inventoryActionsProvider)
          .addSupplierPayment(
            supplierId: widget.supplierId,
            amountPiasters: payment.amountPiasters,
            method: payment.method,
            note: payment.note,
          );
      await _load();
      if (mounted) {
        showAppSnack(
          context,
          'تم تسجيل دفعة ${Fmt.egp(payment.amountPiasters)}',
          kind: SnackKind.success,
        );
      }
    } on InventoryValidationException catch (e) {
      if (mounted) {
        showAppSnack(context, e.message, kind: SnackKind.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = _ledger;
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Flexible(child: Text('كشف حساب — ${widget.supplierName}')),
        ],
      ),
      content: SizedBox(
        width: 840,
        height: 520,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _Stat(
                        label: 'المشتريات',
                        value: Fmt.egp(ledger!.purchases),
                        color: AppColors.info,
                      ),
                      const SizedBox(width: 8),
                      _Stat(
                        label: 'المدفوعات',
                        value: Fmt.egp(ledger.payments),
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 8),
                      _Stat(
                        label: 'المرتجعات',
                        value: Fmt.egp(ledger.returns),
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: 8),
                      _Stat(
                        label: 'المستحق للمورد',
                        value: Fmt.egp(ledger.balance),
                        color: ledger.balance > 0
                            ? AppColors.danger
                            : AppColors.success,
                        emphasized: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _Header(),
                  const Divider(height: 8),
                  Expanded(
                    child: _entries.isEmpty
                        ? const Center(
                            child: Text(
                              'لا توجد حركات مسجلة — سجّل فاتورة مشتريات أو دفعة',
                              style: TextStyle(color: AppColors.textMuted),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _entries.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: AppColors.borderSoft,
                            ),
                            itemBuilder: (context, i) {
                              final e = _entries[i];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 80,
                                      child: Text(
                                        e.kindLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: e.isInvoice
                                              ? AppColors.info
                                              : e.isPayment
                                              ? AppColors.success
                                              : AppColors.warning,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        e.reference,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 150,
                                      child: Text(
                                        Fmt.date(e.occurredAt),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 100,
                                      child: Text(
                                        e.debitPiasters > 0
                                            ? Fmt.egp(e.debitPiasters)
                                            : '—',
                                        textAlign: TextAlign.end,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 100,
                                      child: Text(
                                        e.creditPiasters > 0
                                            ? Fmt.egp(e.creditPiasters)
                                            : '—',
                                        textAlign: TextAlign.end,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.success,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => showPurchaseInvoicesDialog(
            context,
            supplierId: widget.supplierId,
          ),
          icon: const Icon(Icons.receipt_long_outlined, size: 18),
          label: const Text('فواتير المورد'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _addPayment,
          icon: const Icon(Icons.payments_outlined),
          label: const Text('تسجيل دفعة'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: AppColors.textMuted,
    );
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          SizedBox(width: 80, child: Text('النوع', style: style)),
          Expanded(flex: 3, child: Text('المرجع', style: style)),
          SizedBox(width: 150, child: Text('التاريخ', style: style)),
          SizedBox(
            width: 100,
            child: Text('مدين', style: style, textAlign: TextAlign.end),
          ),
          SizedBox(
            width: 100,
            child: Text('دائن', style: style, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.color,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: emphasized ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: emphasized ? 16 : 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.suggested});
  final int suggested;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  late final _amount = TextEditingController(
    text: widget.suggested > 0 ? Fmt.editableAmount(widget.suggested) : '',
  );
  final _note = TextEditingController();
  String _method = 'cash';
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final value = Fmt.parseEgp(_amount.text);
    if (value <= 0) {
      setState(() => _error = 'أدخل مبلغًا أكبر من صفر');
      return;
    }
    Navigator.of(
      context,
    ).pop((amountPiasters: value, method: _method, note: _note.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل دفعة للمورد'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MoneyField(
              controller: _amount,
              label: 'المبلغ',
              autofocus: true,
              helper: widget.suggested > 0
                  ? 'المستحق ${Fmt.egp(widget.suggested)}'
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'طريقة الدفع'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                DropdownMenuItem(value: 'transfer', child: Text('تحويل بنكي')),
                DropdownMenuItem(value: 'check', child: Text('شيك')),
              ],
              onChanged: (v) => setState(() => _method = v ?? 'cash'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
            ),
            if (_error != null) FormErrorBox(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(onPressed: _submit, child: const Text('تسجيل')),
      ],
    );
  }
}
