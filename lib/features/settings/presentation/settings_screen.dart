import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../shifts/application/shift_providers.dart';
import '../../shifts/presentation/widgets/current_shift_view.dart';
import '../../shifts/presentation/widgets/shift_history_view.dart';
import '../../users/application/users_providers.dart';
import '../application/settings_actions.dart';
import 'widgets/audit_log_view.dart';
import 'widgets/backup_view.dart';
import 'widgets/general_settings_view.dart';
import 'widgets/license_settings_view.dart';
import 'widgets/users_view.dart';

/// شاشة إعدادات النظام والورديات
/// قائمة أقسام جانبية (على اليمين بسبب RTL) + محتوى القسم المختار
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _groups = ['الورديات', 'الإعدادات', 'النظام'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requested = ref.watch(settingsSectionProvider);
    final auth = ref.watch(authProvider);
    final shiftOpen = ref.watch(currentShiftProvider).value != null;

    final visible = [
      for (final s in SettingsSection.values)
        if (s.visibleFor(auth)) s,
    ];
    final section = visible.contains(requested)
        ? requested
        : (visible.isEmpty ? SettingsSection.about : visible.first);

    final Widget content = switch (section) {
      SettingsSection.shift => const CurrentShiftView(),
      SettingsSection.shiftsHistory => const ShiftHistoryView(),
      SettingsSection.pharmacy => const PharmacySettingsView(),
      SettingsSection.preferences => const PreferencesSettingsView(),
      SettingsSection.backup => const BackupSettingsView(),
      SettingsSection.users => const UsersSettingsView(),
      SettingsSection.license => const LicenseSettingsView(),
      SettingsSection.audit => const AuditLogView(),
      SettingsSection.about => const AboutView(),
    };

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 250,
            child: Card(
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  for (final group in _groups)
                    if (visible.any((s) => s.group == group)) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
                        child: Text(
                          group,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      for (final s in visible.where((s) => s.group == group))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: ListTile(
                            dense: true,
                            selected: s == section,
                            leading: Icon(s.icon, size: 20),
                            title: Text(
                              s.label,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: s == SettingsSection.shift
                                ? Tooltip(
                                    message: shiftOpen
                                        ? 'توجد وردية مفتوحة'
                                        : 'لا توجد وردية مفتوحة',
                                    child: Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: shiftOpen
                                            ? AppColors.success
                                            : AppColors.warning,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  )
                                : null,
                            iconColor: AppColors.textSecondary,
                            textColor: AppColors.textPrimary,
                            selectedColor: AppColors.primary,
                            selectedTileColor: AppColors.primarySoft,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            onTap: () => ref
                                .read(settingsSectionProvider.notifier)
                                .select(s),
                          ),
                        ),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: content),
        ],
      ),
    );
  }
}
