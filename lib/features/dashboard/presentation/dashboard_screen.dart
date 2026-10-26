import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/dashboard_cards.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/presentation/inventory_ui_actions.dart';
import '../../settings/application/settings_actions.dart';
import '../../users/application/users_providers.dart';
import '../../users/domain/user_models.dart';

/// لوحة المدير: مؤشرات سريعة + كل الإجراءات الإدارية في مكان واحد.
/// تظهر للمدير/مدير النظام فقط (صلاحية dashboard).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  void _go(WidgetRef ref, AppSection section) =>
      ref.read(navigationProvider.notifier).go(section);

  void _openSettings(WidgetRef ref, SettingsSection section) {
    ref.read(settingsSectionProvider.notifier).select(section);
    ref.read(navigationProvider.notifier).go(AppSection.settings);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final summary = ref.watch(todaySummaryProvider).value;
    final stats = ref.watch(inventoryStatsProvider).value;

    final actions = <_ManagerAction>[
      _ManagerAction(
        permission: AppPermission.pricing,
        icon: Icons.sell_outlined,
        label: 'التسعير السريع',
        subtitle: 'تعديل أسعار البيع والهوامش',
        onTap: () => openPricing(context),
      ),
      _ManagerAction(
        permission: AppPermission.stocktake,
        icon: Icons.fact_check_outlined,
        label: 'الجرد الشامل',
        subtitle: 'جرد كل التشغيلات وحفظ الفروق',
        onTap: () => openStocktake(context),
      ),
      _ManagerAction(
        permission: AppPermission.purchasing,
        icon: Icons.receipt_long_outlined,
        label: 'فواتير المشتريات',
        subtitle: 'استلام أصناف من الموردين',
        onTap: () => openPurchaseInvoices(context),
      ),
      _ManagerAction(
        permission: AppPermission.purchasing,
        icon: Icons.local_shipping_outlined,
        label: 'الموردون',
        subtitle: 'الحسابات والمدفوعات والمرتجعات',
        onTap: () => openSuppliers(context),
      ),
      _ManagerAction(
        permission: AppPermission.inventory,
        icon: Icons.inventory_2_outlined,
        label: 'المخزون',
        subtitle: 'الأصناف والتشغيلات والصلاحية',
        onTap: () => _go(ref, AppSection.inventory),
      ),
      _ManagerAction(
        permission: AppPermission.pos,
        icon: Icons.point_of_sale_outlined,
        label: 'نقطة البيع',
        subtitle: 'بدء فاتورة جديدة',
        onTap: () => _go(ref, AppSection.pos),
      ),
      _ManagerAction(
        permission: AppPermission.sales,
        icon: Icons.receipt_outlined,
        label: 'الفواتير والمرتجعات',
        subtitle: 'سجل المبيعات والاسترجاع',
        onTap: () => _go(ref, AppSection.sales),
      ),
      _ManagerAction(
        permission: AppPermission.reports,
        icon: Icons.insights_outlined,
        label: 'التقارير',
        subtitle: 'الأرباح والحركة والأصناف',
        onTap: () => _go(ref, AppSection.reports),
      ),
      _ManagerAction(
        permission: AppPermission.customers,
        icon: Icons.people_alt_outlined,
        label: 'العملاء',
        subtitle: 'الحسابات الآجلة والسداد',
        onTap: () => _go(ref, AppSection.customers),
      ),
      _ManagerAction(
        permission: AppPermission.manageUsers,
        icon: Icons.manage_accounts_outlined,
        label: 'المستخدمون والصلاحيات',
        subtitle: 'إضافة الموظفين وتحديد أدوارهم',
        onTap: () => _openSettings(ref, SettingsSection.users),
      ),
      _ManagerAction(
        permission: AppPermission.auditLog,
        icon: Icons.policy_outlined,
        label: 'سجل التدقيق',
        subtitle: 'من فعل ماذا ومتى',
        onTap: () => _openSettings(ref, SettingsSection.audit),
      ),
      _ManagerAction(
        permission: AppPermission.backup,
        icon: Icons.backup_outlined,
        label: 'النسخ الاحتياطي',
        subtitle: 'نسخة فورية أو استعادة',
        onTap: () => _openSettings(ref, SettingsSection.backup),
      ),
      _ManagerAction(
        permission: AppPermission.settings,
        icon: Icons.tune,
        label: 'إعدادات النظام',
        subtitle: 'الطباعة والورديات والتنبيهات',
        onTap: () => _openSettings(ref, SettingsSection.preferences),
      ),
    ].where((a) => auth.can(a.permission)).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _WelcomeCard(user: user),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _KpiBox(
              child: KpiTile(
                icon: Icons.payments_outlined,
                color: AppColors.secondary,
                label: 'مبيعات اليوم',
                value: summary == null ? '—' : Fmt.egp(summary.totalPiasters),
                hint: summary == null
                    ? null
                    : '${Fmt.number(summary.invoices)} فاتورة',
              ),
            ),
            _KpiBox(
              child: KpiTile(
                icon: Icons.inventory_2_outlined,
                color: AppColors.primary,
                label: 'أصناف نشطة',
                value: stats == null ? '—' : Fmt.number(stats.activeProducts),
                hint: stats == null
                    ? null
                    : '${Fmt.number(stats.outOfStock)} صنف نافد',
              ),
            ),
            _KpiBox(
              child: KpiTile(
                icon: Icons.warning_amber_outlined,
                color: AppColors.warning,
                label: 'أصناف قاربت النفاد',
                value: stats == null ? '—' : Fmt.number(stats.lowStock),
                hint: 'رصيد منخفض',
              ),
            ),
            _KpiBox(
              child: KpiTile(
                icon: Icons.event_busy_outlined,
                color: AppColors.danger,
                label: 'تشغيلات منتهية',
                value: stats == null ? '—' : Fmt.number(stats.expiredBatches),
                hint: stats == null
                    ? null
                    : 'قاربت الانتهاء: ${Fmt.number(stats.nearExpiryBatches)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'إجراءات المدير',
          icon: Icons.admin_panel_settings_outlined,
          subtitle: 'الأسعار والجرد والمشتريات وإدارة الموظفين — كلها هنا.',
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1000
                  ? 4
                  : constraints.maxWidth >= 720
                  ? 3
                  : 2;
              const spacing = 12.0;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final a in actions)
                    SizedBox(
                      width: width,
                      child: _ActionTile(action: a),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        const SectionCard(
          title: 'صلاحيات الموظفين',
          icon: Icons.info_outline,
          child: Text(
            'حساب «موظف» يستطيع البيع، واستلام البضاعة، وإضافة الأصناف '
            'واستيرادها. ولا يستطيع تغيير أسعار البيع ولا عمل الجرد الشامل '
            'ولا الوصول للمشتريات أو الفواتير أو التقارير أو الإعدادات. '
            'أنشئ حساباته من «المستخدمون والصلاحيات».',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.user});
  final User? user;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.12),
            AppColors.secondary.withValues(alpha: 0.06),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.primarySoft,
            child: Text(
              user == null || user!.name.isEmpty
                  ? '?'
                  : user!.name.characters.first,
              style: const TextStyle(
                fontSize: 22,
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'أهلاً ${user?.name ?? 'بك'}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${user?.role.label ?? 'مدير'} — كل التعديلات الحساسة '
                  'مسجّلة في سجل التدقيق.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiBox extends StatelessWidget {
  const _KpiBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: 250, child: child);
  }
}

class _ManagerAction {
  const _ManagerAction({
    required this.permission,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final AppPermission permission;
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.action});
  final _ManagerAction action;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: action.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(action.icon, size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    action.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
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
