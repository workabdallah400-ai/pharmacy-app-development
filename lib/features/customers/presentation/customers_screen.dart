import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../application/customer_actions.dart';
import '../application/customer_providers.dart';
import '../domain/customer_models.dart';

/// شاشة العملاء: الأرصدة، البيع الآجل، السداد، وكشف الحساب.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(customersQueryProvider);
    final async = ref.watch(customersListProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------------- العنوان والأدوات ----------------
          Row(
            children: [
              const Icon(Icons.people_alt_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              const Text(
                'العملاء والحسابات الآجلة',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              SizedBox(
                width: 320,
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'بحث بالاسم أو الهاتف...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _search.clear();
                              ref
                                  .read(customersQueryProvider.notifier)
                                  .setSearch('');
                            },
                          ),
                  ),
                  onChanged: (v) {
                    ref.read(customersQueryProvider.notifier).setSearch(v);
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: const Text('عليهم مديونية'),
                selected: query.onlyDebtors,
                onSelected: (_) =>
                    ref.read(customersQueryProvider.notifier).toggleDebtors(),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('الموقوفون'),
                selected: query.includeInactive,
                onSelected: (_) =>
                    ref.read(customersQueryProvider.notifier).toggleInactive(),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: () => _openForm(context),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('عميل جديد'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ---------------- الإحصائيات ----------------
          async.when(
            data: (customers) => _SummaryBar(customers: customers),
            loading: () => const SizedBox(height: 74),
            error: (_, _) => const SizedBox(height: 74),
          ),
          const SizedBox(height: 14),

          // ---------------- الجدول ----------------
          const _Header(),
          const Divider(height: 10),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  'تعذّر تحميل العملاء: $e',
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
              data: (customers) => customers.isEmpty
                  ? const Center(
                      child: Text(
                        'لا يوجد عملاء مطابقون — أضف عميلًا للبدء',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.separated(
                        itemCount: customers.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          color: AppColors.borderSoft,
                        ),
                        itemBuilder: (context, i) => _CustomerRow(
                          customer: customers[i],
                          onOpen: () => _openLedger(context, customers[i]),
                          onEdit: () => _openForm(context, customers[i]),
                          onDelete: () => _delete(context, customers[i]),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openForm(BuildContext context, [Customer? customer]) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CustomerFormDialog(customer: customer),
    );
  }

  Future<void> _openLedger(BuildContext context, Customer customer) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CustomerLedgerDialog(customer: customer),
    );
  }

  Future<void> _delete(BuildContext context, Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف العميل'),
        content: Text(
          'سيتم حذف "${customer.name}" نهائيًا. '
          'العميل الذي له فواتير أو حركات حساب لا يُحذف (أوقفه بدلًا من ذلك).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(customerActionsProvider).deleteCustomer(customer.id);
      if (context.mounted) {
        showAppSnack(context, 'تم حذف العميل', kind: SnackKind.success);
      }
    } on CustomerValidationException catch (e) {
      if (context.mounted) {
        showAppSnack(context, e.message, kind: SnackKind.error);
      }
    }
  }
}

// =============================================================================
//  ملخص الأرصدة
// =============================================================================

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.customers});
  final List<Customer> customers;

  @override
  Widget build(BuildContext context) {
    final debtors = customers.where((c) => c.hasDebt).toList();
    final totalDebt = debtors.fold<int>(0, (s, c) => s + c.balancePiasters);
    final totalCredit = customers
        .where((c) => c.hasCredit)
        .fold<int>(0, (s, c) => s + c.balancePiasters.abs());

    return Row(
      children: [
        _StatCard(
          label: 'عدد العملاء',
          value: Fmt.number(customers.length),
          icon: Icons.people_outline,
          color: AppColors.info,
        ),
        const SizedBox(width: 10),
        _StatCard(
          label: 'عملاء عليهم مديونية',
          value: Fmt.number(debtors.length),
          icon: Icons.person_off_outlined,
          color: AppColors.warning,
        ),
        const SizedBox(width: 10),
        _StatCard(
          label: 'إجمالي المديونية',
          value: Fmt.egp(totalDebt),
          icon: Icons.account_balance_wallet_outlined,
          color: AppColors.danger,
        ),
        const SizedBox(width: 10),
        _StatCard(
          label: 'أرصدة دائنة للعملاء',
          value: Fmt.egp(totalCredit),
          icon: Icons.savings_outlined,
          color: AppColors.success,
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
//  الجدول
// =============================================================================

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
      padding: EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('العميل', style: style)),
          SizedBox(width: 150, child: Text('الهاتف', style: style)),
          SizedBox(
            width: 130,
            child: Text('الرصيد', style: style, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 140,
            child: Text(
              'حد الائتمان',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 170,
            child: Text(
              'المتاح للبيع الآجل',
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(width: 120, child: Text('', style: style)),
        ],
      ),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({
    required this.customer,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final Customer customer;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final available = customer.availableCreditPiasters;
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          customer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!customer.isActive) ...[
                        const SizedBox(width: 6),
                        const _Badge(text: 'موقوف', color: AppColors.textMuted),
                      ],
                    ],
                  ),
                  Text(
                    customer.address ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 150,
              child: Text(
                customer.phone ?? '—',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            SizedBox(
              width: 130,
              child: Text(
                Fmt.egp(customer.balancePiasters),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: customer.hasDebt
                      ? AppColors.danger
                      : customer.hasCredit
                      ? AppColors.success
                      : AppColors.textSecondary,
                ),
              ),
            ),
            SizedBox(
              width: 140,
              child: Text(
                customer.hasLimit
                    ? Fmt.egp(customer.creditLimitPiasters)
                    : 'بلا حد',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            SizedBox(
              width: 170,
              child: Text(
                available == null
                    ? '—'
                    : Fmt.egp(available < 0 ? 0 : available),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: available != null && available <= 0
                      ? AppColors.danger
                      : AppColors.textPrimary,
                ),
              ),
            ),
            SizedBox(
              width: 120,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'كشف الحساب',
                    onPressed: onOpen,
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: color)),
    );
  }
}

// =============================================================================
//  نموذج إضافة/تعديل عميل
// =============================================================================

class _CustomerFormDialog extends ConsumerStatefulWidget {
  const _CustomerFormDialog({this.customer});
  final Customer? customer;

  @override
  ConsumerState<_CustomerFormDialog> createState() =>
      _CustomerFormDialogState();
}

class _CustomerFormDialogState extends ConsumerState<_CustomerFormDialog> {
  late final _name = TextEditingController(text: widget.customer?.name ?? '');
  late final _phone = TextEditingController(text: widget.customer?.phone ?? '');
  late final _address = TextEditingController(
    text: widget.customer?.address ?? '',
  );
  late final _limit = TextEditingController(
    text: (widget.customer?.creditLimitPiasters ?? 0) > 0
        ? Fmt.editableAmount(widget.customer!.creditLimitPiasters)
        : '',
  );
  late final _notes = TextEditingController(text: widget.customer?.notes ?? '');
  late bool _active = widget.customer?.isActive ?? true;
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.customer == null;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _limit.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(customerActionsProvider)
          .saveCustomer(
            id: widget.customer?.id,
            name: _name.text,
            phone: _phone.text,
            address: _address.text,
            creditLimitPiasters: Fmt.parseEgp(_limit.text),
            notes: _notes.text,
            isActive: _active,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnack(
        context,
        _isNew ? 'تم إضافة العميل' : 'تم حفظ بيانات العميل',
        kind: SnackKind.success,
      );
    } on CustomerValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.person_outline, color: AppColors.primary),
          const SizedBox(width: 10),
          Text(_isNew ? 'عميل جديد' : 'تعديل بيانات العميل'),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'اسم العميل *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                textInputAction: TextInputAction.next,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'الهاتف',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _address,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'العنوان',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _limit,
                textAlign: TextAlign.center,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩٫]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'حد الائتمان (اتركه فارغًا = بلا حد)',
                  prefixIcon: Icon(Icons.speed_outlined),
                  suffixText: 'ج.م',
                  helperText:
                      'يمنع البيع الآجل إذا تجاوزت مديونية العميل هذا الحد',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات',
                  prefixIcon: Icon(Icons.notes),
                ),
              ),
              if (!_isNew) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _active,
                  onChanged: _busy ? null : (v) => setState(() => _active = v),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('عميل نشط'),
                  subtitle: const Text('الموقوف لا يمكن البيع له آجلًا'),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_busy ? 'جارِ الحفظ...' : 'حفظ'),
        ),
      ],
    );
  }
}

// =============================================================================
//  كشف حساب العميل
// =============================================================================

class _CustomerLedgerDialog extends ConsumerWidget {
  const _CustomerLedgerDialog({required this.customer});
  final Customer customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = ref.watch(customerLedgerTotalsProvider(customer.id));
    final entries = ref.watch(customerLedgerEntriesProvider(customer.id));

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Flexible(child: Text('كشف حساب — ${customer.name}')),
        ],
      ),
      content: SizedBox(
        width: 860,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            totals.when(
              data: (t) => Row(
                children: [
                  _LedgerStat(
                    label: 'فواتير آجلة',
                    value: Fmt.egp(t.sales),
                    color: AppColors.info,
                  ),
                  const SizedBox(width: 8),
                  _LedgerStat(
                    label: 'المسدد',
                    value: Fmt.egp(t.payments),
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 8),
                  _LedgerStat(
                    label: 'مرتجعات على الحساب',
                    value: Fmt.egp(t.returns),
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  _LedgerStat(
                    label: 'المديونية الحالية',
                    value: Fmt.egp(t.balance),
                    color: t.balance > 0 ? AppColors.danger : AppColors.success,
                    emphasized: true,
                  ),
                ],
              ),
              loading: () => const SizedBox(height: 70),
              error: (_, _) => const SizedBox(height: 70),
            ),
            const SizedBox(height: 12),
            const _LedgerHeader(),
            const Divider(height: 8),
            Expanded(
              child: entries.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Text(
                    'تعذّر تحميل الحركات: $e',
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
                data: (rows) => rows.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد حركات بعد — بِع بالآجل أو سجّل سدادًا',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          color: AppColors.borderSoft,
                        ),
                        itemBuilder: (context, i) => _LedgerRow(entry: rows[i]),
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => _openAdjust(context),
          icon: const Icon(Icons.tune, size: 18),
          label: const Text('تسوية'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق (Esc)'),
        ),
        FilledButton.icon(
          onPressed: () => _openPayment(context),
          icon: const Icon(Icons.payments_outlined),
          label: const Text('تسجيل سداد'),
        ),
      ],
    );
  }

  Future<void> _openPayment(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CustomerPaymentDialog(customer: customer),
    );
  }

  Future<void> _openAdjust(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CustomerAdjustDialog(customer: customer),
    );
  }
}

class _LedgerStat extends StatelessWidget {
  const _LedgerStat({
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

class _LedgerHeader extends StatelessWidget {
  const _LedgerHeader();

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
          SizedBox(width: 100, child: Text('النوع', style: style)),
          SizedBox(width: 150, child: Text('المرجع', style: style)),
          Expanded(child: Text('ملاحظات', style: style)),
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

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry});
  final CustomerLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final isDebit = entry.amountPiasters > 0;
    final color = entry.isSale
        ? AppColors.info
        : entry.isPayment
        ? AppColors.success
        : entry.isReturn
        ? AppColors.warning
        : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              entry.kindLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          SizedBox(
            width: 150,
            child: Text(
              entry.reference ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              entry.note ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
          SizedBox(
            width: 150,
            child: Text(
              Fmt.date(entry.createdAt),
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            width: 100,
            child: Text(
              isDebit ? Fmt.egp(entry.amountPiasters) : '—',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          SizedBox(
            width: 100,
            child: Text(
              !isDebit ? Fmt.egp(-entry.amountPiasters) : '—',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12, color: AppColors.success),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
//  سداد وتسوية
// =============================================================================

class _CustomerPaymentDialog extends ConsumerStatefulWidget {
  const _CustomerPaymentDialog({required this.customer});
  final Customer customer;

  @override
  ConsumerState<_CustomerPaymentDialog> createState() =>
      _CustomerPaymentDialogState();
}

class _CustomerPaymentDialogState
    extends ConsumerState<_CustomerPaymentDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.customer.balancePiasters > 0) {
      _amount.text = Fmt.editableAmount(widget.customer.balancePiasters);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final amount = Fmt.parseEgp(_amount.text);
      await ref
          .read(customerActionsProvider)
          .addPayment(
            customerId: widget.customer.id,
            amountPiasters: amount,
            note: _note.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnack(
        context,
        'تم تسجيل سداد ${Fmt.egp(amount)}',
        kind: SnackKind.success,
      );
    } on CustomerValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل سداد من العميل'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'المديونية الحالية: ${Fmt.egp(widget.customer.balancePiasters)}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              autofocus: true,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩٫]')),
              ],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'المبلغ',
                suffixText: 'ج.م',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('تسجيل'),
        ),
      ],
    );
  }
}

class _CustomerAdjustDialog extends ConsumerStatefulWidget {
  const _CustomerAdjustDialog({required this.customer});
  final Customer customer;

  @override
  ConsumerState<_CustomerAdjustDialog> createState() =>
      _CustomerAdjustDialogState();
}

class _CustomerAdjustDialogState extends ConsumerState<_CustomerAdjustDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  bool _increase = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final amount = Fmt.parseEgp(_amount.text);
      await ref
          .read(customerActionsProvider)
          .adjustBalance(
            customerId: widget.customer.id,
            amountPiasters: _increase ? amount : -amount,
            reason: _reason.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnack(context, 'تم تسجيل التسوية', kind: SnackKind.success);
    } on CustomerValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسوية حساب العميل'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'استخدمها لتصحيح رصيد قديم أو خصم/إضافة مبلغ باتفاق. '
              'كل تسوية تُسجَّل باسم سببها.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.add),
                  label: Text('زيادة المديونية'),
                ),
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.remove),
                  label: Text('خصم من المديونية'),
                ),
              ],
              selected: {_increase},
              onSelectionChanged: (s) => setState(() => _increase = s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              autofocus: true,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩٫]')),
              ],
              decoration: const InputDecoration(
                labelText: 'المبلغ',
                suffixText: 'ج.م',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(
                labelText: 'سبب التسوية *',
                hintText: 'رصيد افتتاحي / تصحيح خطأ',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('تسجيل'),
        ),
      ],
    );
  }
}
