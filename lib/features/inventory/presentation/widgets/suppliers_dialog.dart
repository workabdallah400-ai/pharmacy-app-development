import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/supplier_models.dart';
import 'supplier_statement_dialog.dart';

/// إدارة الموردين: بحث، إضافة، تعديل، حذف (إن لم تكن له توريدات)،
/// وسجل آخر التوريدات لكل مورد.
Future<void> showSuppliersDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _SuppliersDialog(),
  );
}

class _SuppliersDialog extends ConsumerStatefulWidget {
  const _SuppliersDialog();

  @override
  ConsumerState<_SuppliersDialog> createState() => _SuppliersDialogState();
}

class _SuppliersDialogState extends ConsumerState<_SuppliersDialog> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();

  int? _selectedId;
  String _query = '';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  void _select(SupplierInfo? s) {
    setState(() {
      _selectedId = s?.id;
      _name.text = s?.name ?? '';
      _phone.text = s?.phone ?? '';
      _address.text = s?.address ?? '';
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final isNew = _selectedId == null;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(inventoryActionsProvider)
          .saveSupplier(
            id: _selectedId,
            name: _name.text,
            phone: _phone.text,
            address: _address.text,
          );
      if (!mounted) return;
      setState(() => _selectedId = id);
      showAppSnack(
        context,
        isNew ? 'تمت إضافة المورد' : 'تم تحديث بيانات المورد',
        kind: SnackKind.success,
      );
    } on InventoryValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(SupplierInfo s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المورد'),
        content: Text(
          'هل تريد حذف "${s.name}"؟\n'
          'لا يمكن حذف مورد له توريدات مسجّلة — يُبقى للسجل.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final deleted = await ref
        .read(inventoryActionsProvider)
        .deleteSupplier(s.id);
    if (!mounted) return;
    if (deleted) {
      _select(null);
      showAppSnack(context, 'تم حذف المورد', kind: SnackKind.success);
    } else {
      setState(() => _error = 'لا يمكن حذف هذا المورد — له توريدات مسجّلة.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider(_query));

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 1040,
        height: 660,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_shipping_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'الموردون',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 340,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _search,
                                  decoration: const InputDecoration(
                                    hintText: 'بحث بالاسم أو الهاتف',
                                    prefixIcon: Icon(Icons.search),
                                    isDense: true,
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _query = v.trim()),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'مورد جديد',
                                onPressed: () => _select(null),
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: suppliers.when(
                            loading: () => const Center(
                              child: CircularProgressIndicator(),
                            ),
                            error: (e, _) => Center(
                              child: Text(
                                'تعذر تحميل الموردين\n$e',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppColors.danger),
                              ),
                            ),
                            data: (list) {
                              if (list.isEmpty) {
                                return const Center(
                                  child: Text(
                                    'لا يوجد موردون بعد',
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                );
                              }
                              return ListView.builder(
                                itemCount: list.length,
                                itemBuilder: (_, i) {
                                  final s = list[i];
                                  final selected = s.id == _selectedId;
                                  return ListTile(
                                    selected: selected,
                                    selectedTileColor: AppColors.primarySoft,
                                    leading: CircleAvatar(
                                      backgroundColor: selected
                                          ? AppColors.primary
                                          : AppColors.surfaceAlt,
                                      child: Text(
                                        s.name.isEmpty
                                            ? '?'
                                            : s.name.substring(0, 1),
                                        style: TextStyle(
                                          color: selected
                                              ? AppColors.onPrimary
                                              : AppColors.textPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      s.phone?.isNotEmpty == true
                                          ? s.phone!
                                          : (s.hasHistory
                                                ? '${Fmt.number(s.batchCount)} توريد'
                                                : 'بدون توريدات'),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onTap: () => _select(s),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _buildEditor(
                      suppliers.value?.firstWhereOrNull(
                        (s) => s.id == _selectedId,
                      ),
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

  Widget _buildEditor(SupplierInfo? selected) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _selectedId == null ? 'مورد جديد' : 'بيانات المورد',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'اسم المورد *',
              prefixIcon: Icon(Icons.business_outlined),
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
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'العنوان',
              prefixIcon: Icon(Icons.location_on_outlined),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.danger, fontSize: 13),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('حفظ'),
              ),
              const SizedBox(width: 10),
              if (_selectedId != null && selected != null) ...[
                OutlinedButton.icon(
                  onPressed: () => showSupplierStatementDialog(
                    context,
                    supplierId: selected.id,
                    supplierName: selected.name,
                  ),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('كشف حساب'),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _delete(selected),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف'),
                ),
              ],
              const Spacer(),
              if (selected != null)
                Text(
                  '${Fmt.number(selected.batchCount)} توريد · '
                  '${Fmt.egp(selected.purchaseValue)}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          if (selected != null) ...[
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.history,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                const Text(
                  'آخر التوريدات',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (selected.lastDelivery != null)
                  Text(
                    'آخر توريد: ${Fmt.date(selected.lastDelivery!)}',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _DeliveriesList(supplierId: selected.id),
          ],
        ],
      ),
    );
  }
}

class _DeliveriesList extends ConsumerWidget {
  const _DeliveriesList({required this.supplierId});

  final int supplierId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deliveries = ref.watch(supplierDeliveriesProvider(supplierId));
    return deliveries.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'تعذر تحميل التوريدات: $e',
        style: const TextStyle(color: AppColors.danger, fontSize: 12),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'لا توجد توريدات مسجّلة لهذا المورد بعد.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          );
        }
        return Column(
          children: [
            for (final d in list.take(10))
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.borderSoft),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.productName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            'تشغيلة ${d.batchNumber} · صلاحية ${Fmt.expiry(d.expiryDate)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      Fmt.number(d.quantity),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      Fmt.egp(d.valuePiasters),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 96,
                      child: Text(
                        Fmt.date(d.receivedAt),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

extension<T> on List<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final e in this) {
      if (test(e)) return e;
    }
    return null;
  }
}
