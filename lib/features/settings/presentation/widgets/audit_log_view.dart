import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../users/application/users_providers.dart';
import '../../../users/domain/user_models.dart';

/// سجل التدقيق: من فعل ماذا ومتى — مع بحث وتصدير.
class AuditLogView extends ConsumerStatefulWidget {
  const AuditLogView({super.key});

  @override
  ConsumerState<AuditLogView> createState() => _AuditLogViewState();
}

class _AuditLogViewState extends ConsumerState<AuditLogView> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) ref.read(auditQueryProvider.notifier).set(v);
    });
  }

  Future<void> _export(List<AuditEntry> entries) async {
    await exportExcel(
      context,
      fileName:
          'سجل_التدقيق_${DateTime.now().toIso8601String().substring(0, 10)}',
      headers: const [
        'الوقت',
        'المستخدم',
        'العملية',
        'السجل',
        'رقم السجل',
        'التفاصيل',
      ],
      rows: [
        for (final e in entries)
          [
            e.createdAt,
            e.actorLabel,
            _actionLabel(e.action),
            e.entity ?? '',
            e.entityId?.toString() ?? '',
            e.details ?? '',
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(auditLogProvider);

    return ListView(
      children: [
        SectionCard(
          title: 'سجل التدقيق',
          icon: Icons.policy_outlined,
          subtitle:
              'كل عملية حساسة تُسجَّل هنا: البيع، المرتجعات، المشتريات، '
              'الأرصدة، التسعير، النسخ الاحتياطي، إدارة المستخدمين والدخول.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: _onSearch,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'بحث بالمستخدم أو العملية أو التفاصيل...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _search.clear();
                                  ref.read(auditQueryProvider.notifier).set('');
                                  setState(() {});
                                },
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'تحديث',
                    onPressed: () =>
                        ref.read(usersRevisionProvider.notifier).bump(),
                    icon: const Icon(Icons.refresh),
                  ),
                  TextButton.icon(
                    onPressed: async.value == null
                        ? null
                        : () => _export(async.value!),
                    icon: const Icon(Icons.file_download_outlined, size: 18),
                    label: const Text('تصدير Excel'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'تعذّر تحميل السجل: $e',
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
                data: (entries) => entries.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'لا توجد حركات مسجّلة بعد',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : Column(
                        children: [
                          for (final e in entries) _AuditRow(entry: e),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.entry});
  final AuditEntry entry;

  @override
  Widget build(BuildContext context) {
    final color = _actionColor(entry.action);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSoft)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(_actionIcon(entry.action), size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _actionLabel(entry.action),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      entry.actorLabel,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (entry.details != null)
                  Text(
                    entry.details!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            entry.createdAt,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

String _actionLabel(String action) => switch (action) {
  'sale' => 'فاتورة بيع',
  'credit_sale' => 'بيع آجل',
  'return' => 'مرتجع بيع',
  'purchase_invoice' => 'فاتورة مشتريات',
  'supplier_payment' => 'دفعة لمورد',
  'supplier_return' => 'مرتجع لمورد',
  'customer_create' => 'إضافة عميل',
  'customer_update' => 'تعديل عميل',
  'customer_delete' => 'حذف عميل',
  'customer_payment' => 'سداد عميل',
  'customer_adjust' => 'تسوية حساب عميل',
  'product_create' => 'إضافة صنف',
  'product_update' => 'تعديل صنف',
  'product_activate' => 'تفعيل صنف',
  'product_deactivate' => 'إيقاف صنف',
  'products_bulk_import' => 'استيراد أصناف',
  'pricing_bulk_update' => 'تحديث أسعار',
  'barcode_generate' => 'توليد باركود',
  'batch_receive' => 'استلام بضاعة',
  'batch_adjust' => 'تسوية رصيد',
  'batch_edit' => 'تعديل تشغيلة',
  'batch_writeoff' => 'إعدام تشغيلة',
  'stocktake' => 'جرد شامل',
  'settings_update' => 'تعديل إعدادات',
  'backup_create' => 'نسخة احتياطية',
  'backup_export' => 'تصدير نسخة',
  'backup_restore' => 'استعادة نسخة',
  'user_create' => 'إضافة مستخدم',
  'user_update' => 'تعديل مستخدم',
  'user_delete' => 'حذف مستخدم',
  'user_pin_change' => 'تغيير رقم سري',
  'login' => 'تسجيل دخول',
  'logout' => 'خروج',
  _ => action,
};

Color _actionColor(String action) {
  if (action.contains('sale') || action == 'login') return AppColors.success;
  if (action.contains('return') ||
      action.contains('writeoff') ||
      action == 'logout') {
    return AppColors.danger;
  }
  if (action.contains('payment') || action.contains('backup')) {
    return AppColors.secondary;
  }
  if (action.contains('stocktake') || action.contains('adjust')) {
    return AppColors.warning;
  }
  return AppColors.primary;
}

IconData _actionIcon(String action) {
  if (action.contains('sale')) return Icons.point_of_sale;
  if (action.contains('return')) return Icons.assignment_return_outlined;
  if (action.contains('purchase') || action.contains('supplier')) {
    return Icons.local_shipping_outlined;
  }
  if (action.contains('customer')) return Icons.people_alt_outlined;
  if (action.contains('product') || action.contains('pricing')) {
    return Icons.inventory_2_outlined;
  }
  if (action.contains('batch') || action.contains('stocktake')) {
    return Icons.fact_check_outlined;
  }
  if (action.contains('user')) return Icons.manage_accounts_outlined;
  if (action.contains('backup')) return Icons.backup_outlined;
  if (action.contains('settings')) return Icons.tune;
  if (action == 'login') return Icons.login;
  if (action == 'logout') return Icons.logout;
  return Icons.history;
}
