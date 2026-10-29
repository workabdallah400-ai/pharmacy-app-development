import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path/path.dart' as p;

import '../../../../core/app_info.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/providers/license_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/updater/update_dialog.dart';
import '../../../../core/updater/updater_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../../shared/widgets/dashboard_cards.dart';

import '../../../inventory/presentation/widgets/form_fields.dart';
import '../../application/settings_actions.dart';

final _dateFmt = DateFormat('EEEE d MMMM y — hh:mm a', 'ar_EG');

String _errorText(Object e) => e is ArgumentError ? '${e.message}' : '$e';

// =============================================================================
//  النسخ الاحتياطي والاستعادة
// =============================================================================

class BackupSettingsView extends ConsumerWidget {
  const BackupSettingsView({super.key});

  Future<void> _backupNow(BuildContext context, WidgetRef ref) async {
    try {
      final path = await ref.read(settingsActionsProvider).backupNow();
      if (context.mounted) {
        showAppSnack(
          context,
          'تم حفظ النسخة: ${p.basename(path)}',
          kind: SnackKind.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          'تعذر النسخ: ${_errorText(e)}',
          kind: SnackKind.error,
        );
      }
    }
  }

  Future<void> _backupTo(BuildContext context, WidgetRef ref) async {
    try {
      final path = await ref
          .read(settingsActionsProvider)
          .backupToChosenLocation();
      if (path != null && context.mounted) {
        showAppSnack(
          context,
          'تم حفظ النسخة في: $path',
          kind: SnackKind.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          'تعذر النسخ: ${_errorText(e)}',
          kind: SnackKind.error,
        );
      }
    }
  }

  Future<void> _pickExternalDir(BuildContext context, WidgetRef ref) async {
    final dir = await getDirectoryPath(confirmButtonText: 'اختيار المجلد');
    if (dir == null || !context.mounted) return;
    try {
      final actions = ref.read(settingsActionsProvider);
      await actions.save({'external_backup_dir': dir});
      await actions.backupNow(); // نسخة فورية إلى المجلد الجديد
      if (context.mounted) {
        showAppSnack(
          context,
          'تم اختيار المجلد ونسخ نسخة احتياطية إليه',
          kind: SnackKind.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          'تعذر استخدام المجلد: ${_errorText(e)}',
          kind: SnackKind.error,
        );
      }
    }
  }

  Future<void> _setExternalEnabled(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    await ref.read(settingsActionsProvider).save({
      'external_backup_enabled': enabled ? '1' : '0',
    });
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    final ok = await confirmAction(
      context,
      title: 'استعادة نسخة احتياطية',
      message:
          'سيتم استبدال جميع البيانات الحالية (الأصناف، المخزون، الفواتير، المرتجعات، الورديات) '
          'بمحتوى النسخة:\n${p.basename(path)}\n\n'
          'تُحفظ نسخة أمان من البيانات الحالية تلقائياً قبل الاستعادة.',
      confirmLabel: 'استعادة',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(settingsActionsProvider).restore(path);
      if (context.mounted) {
        showAppSnack(
          context,
          'تمت الاستعادة بنجاح — تم تحديث كل الشاشات',
          kind: SnackKind.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(
          context,
          'تعذرت الاستعادة: ${_errorText(e)}',
          kind: SnackKind.error,
        );
      }
    }
  }

  Future<void> _restoreFromFile(BuildContext context, WidgetRef ref) async {
    final path = await ref.read(settingsActionsProvider).pickBackupFile();
    if (path != null && context.mounted) await _restore(context, ref, path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(databaseInfoProvider).value;
    final backups =
        ref.watch(backupsListProvider).value ?? const <BackupFile>[];
    final settings =
        ref.watch(settingsProvider).value ?? const <String, String>{};
    final autoOn = (settings['auto_backup'] ?? '1') == '1';
    final lastAuto = settings['last_auto_backup'] ?? '';
    final actions = ref.read(settingsActionsProvider);

    return ListView(
      children: [
        SectionCard(
          title: 'قاعدة البيانات المحلية',
          icon: Icons.storage_outlined,
          subtitle:
              'كل البيانات محفوظة على هذا الجهاز فقط — لا يوجد أي اتصال بالإنترنت',
          actions: [
            OutlinedButton.icon(
              onPressed: info == null
                  ? null
                  : () => actions.openFolder(p.dirname(info.path)),
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              label: const Text('فتح مجلد البيانات'),
            ),
          ],
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المسار',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    SelectableText(
                      info?.path ?? '...',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'الحجم',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    info == null ? '...' : formatBytes(info.sizeBytes),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'نسخة احتياطية',
          icon: Icons.backup_outlined,
          subtitle: autoOn
              ? 'النسخ التلقائي اليومي مفعّل${lastAuto.isEmpty ? '' : ' — آخر نسخة تلقائية: ${Fmt.date(lastAuto)}'}'
              : 'النسخ التلقائي متوقف — يمكن تفعيله من «البيع والطباعة والمخزون»',
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: () => _backupNow(context, ref),
                icon: const Icon(Icons.save_alt),
                label: const Text('نسخة احتياطية الآن'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _backupTo(context, ref),
                icon: const Icon(Icons.usb),
                label: const Text('حفظ نسخة على فلاشة أو مكان آخر...'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: info == null
                    ? null
                    : () => actions.openFolder(info.backupsDir),
                icon: const Icon(Icons.folder_outlined, size: 18),
                label: const Text('مجلد النسخ'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ExternalBackupCard(
          externalDir: settings['external_backup_dir'] ?? '',
          enabled: (settings['external_backup_enabled'] ?? '0') == '1',
          onPick: () => _pickExternalDir(context, ref),
          onToggle: (v) => _setExternalEnabled(context, ref, v),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'النسخ المحفوظة والاستعادة',
          icon: Icons.restore,
          subtitle:
              'الاستعادة تستبدل كل البيانات الحالية — وتُحفظ نسخة أمان تلقائياً قبلها',
          actions: [
            OutlinedButton.icon(
              onPressed: () => _restoreFromFile(context, ref),
              icon: const Icon(Icons.file_open_outlined, size: 18),
              label: const Text('استعادة من ملف...'),
            ),
          ],
          child: backups.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: Text(
                      'لا توجد نسخ محفوظة بعد',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (final b in backups.take(20))
                      _BackupRow(
                        file: b,
                        onRestore: () => _restore(context, ref, b.path),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _BackupRow extends StatelessWidget {
  const _BackupRow({required this.file, required this.onRestore});
  final BackupFile file;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final name = p.basename(file.path);
    final (
      IconData icon,
      Color color,
      String label,
    ) = name.startsWith('pharmacy_auto_')
        ? (Icons.schedule, AppColors.info, 'تلقائية')
        : name.startsWith('pharmacy_before_restore_')
        ? (Icons.shield_outlined, AppColors.warning, 'قبل الاستعادة')
        : (Icons.person_outline, AppColors.success, 'يدوية');

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Fmt.digits(_dateFmt.format(file.modified)),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Text(
                  name,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 70,
            child: Text(
              formatBytes(file.size),
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          TextButton.icon(
            onPressed: onRestore,
            icon: const Icon(Icons.restore, size: 18),
            label: const Text('استعادة'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
//  حول البرنامج
// =============================================================================

class AboutView extends ConsumerWidget {
  const AboutView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(databaseInfoProvider).value;
    String count(String key) =>
        info == null ? '...' : Fmt.number(info.counts[key] ?? 0);

    Widget badge(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return ListView(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primary, AppColors.secondary],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    Icons.local_pharmacy,
                    size: 42,
                    color: AppColors.onPrimary,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'صيدليتي',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'نظام إدارة الصيدليات ونقاط البيع لسطح المكتب',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      Text(
                        'الإصدار ${Fmt.digits(AppInfo.version)}',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          badge(Icons.wifi_off, 'يعمل دون إنترنت'),
                          badge(Icons.storage, 'قاعدة بيانات محلية'),
                          badge(Icons.translate, 'عربي بالكامل'),
                          badge(Icons.dark_mode_outlined, 'وضع داكن'),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _OnlineUpdateCard(),
        const SizedBox(height: 16),
        SectionCard(
          title: 'إحصائيات البيانات',
          icon: Icons.analytics_outlined,
          child: Row(
            children: [
              Expanded(
                child: KpiTile(
                  icon: Icons.medication_outlined,
                  color: AppColors.primary,
                  label: 'الأصناف',
                  value: count('products'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiTile(
                  icon: Icons.layers_outlined,
                  color: AppColors.info,
                  label: 'التشغيلات',
                  value: count('batches'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiTile(
                  icon: Icons.receipt_long_outlined,
                  color: AppColors.secondary,
                  label: 'الفواتير',
                  value: count('sales'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiTile(
                  icon: Icons.assignment_return_outlined,
                  color: AppColors.danger,
                  label: 'المرتجعات',
                  value: count('returns'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiTile(
                  icon: Icons.history,
                  color: AppColors.warning,
                  label: 'الورديات',
                  value: count('shifts'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiTile(
                  icon: Icons.sd_storage_outlined,
                  color: const Color(0xFFA78BFA),
                  label: 'حجم القاعدة',
                  value: info == null ? '...' : formatBytes(info.sizeBytes),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Consumer(
          builder: (context, ref, _) {
            final lic = ref.watch(licenseProvider).value;
            if (lic == null) return const SizedBox.shrink();
            return SectionCard(
              title: 'ترخيص البرنامج للجهاز',
              icon: Icons.verified_user_outlined,
              actions: [
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: lic.primaryMachineId),
                    );
                    showAppSnack(
                      context,
                      'تم نسخ كود الجهاز',
                      kind: SnackKind.success,
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('نسخ كود الجهاز'),
                ),
              ],
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: lic.canAccessApp
                                    ? AppColors.success.withValues(alpha: 0.15)
                                    : AppColors.danger.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    lic.canAccessApp
                                        ? Icons.check_circle_rounded
                                        : Icons.lock_outline,
                                    size: 16,
                                    color: lic.canAccessApp
                                        ? AppColors.success
                                        : AppColors.danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    lic.statusDescription,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: lic.canAccessApp
                                          ? AppColors.success
                                          : AppColors.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SelectableText(
                          'كود هذا الجهاز (Machine Code): ${lic.primaryMachineId}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (lic.licenseKey != null) ...[
                          const SizedBox(height: 4),
                          SelectableText(
                            'مفتاح التفعيل: ${lic.licenseKey}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'التقنيات',
          icon: Icons.memory,
          child: Text(
            'مكتوب بالكامل بلغة دارت وإطار فلاتر لسطح المكتب (ويندوز — لينكس — ماك)، '
            'مع إدارة الحالة عبر ريفربود 3، وقاعدة بيانات إس كيو لايت محلية، '
            'وتوليد إيصالات PDF عربية وطباعتها عبر طابعات النظام.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.8),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
//  بطاقة النسخة الخارجية التلقائية
// =============================================================================
class _ExternalBackupCard extends StatelessWidget {
  const _ExternalBackupCard({
    required this.externalDir,
    required this.enabled,
    required this.onPick,
    required this.onToggle,
  });

  final String externalDir;
  final bool enabled;
  final VoidCallback onPick;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final hasDir = externalDir.trim().isNotEmpty;
    return SectionCard(
      title: 'نسخة خارجية تلقائية',
      icon: Icons.cloud_sync_outlined,
      subtitle:
          'كل نسخة احتياطية تُنسخ أيضاً إلى مجلد تختاره (OneDrive / Dropbox / فلاشة) — يُحتفظ بآخر 30 نسخة',
      actions: [
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.folder_outlined, size: 18),
          label: Text(hasDir ? 'تغيير المجلد' : 'اختيار مجلد'),
        ),
      ],
      child: Row(
        children: [
          Icon(
            hasDir ? Icons.check_circle_outline : Icons.info_outline,
            size: 18,
            color: hasDir ? AppColors.success : AppColors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              hasDir ? externalDir : 'لم يتم اختيار مجلد بعد',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 12.5,
                color: hasDir ? AppColors.textPrimary : AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Switch(value: enabled && hasDir, onChanged: hasDir ? onToggle : null),
        ],
      ),
    );
  }
}

// =============================================================================
//  بطاقة التحديث التلقائي (إنترنت أو مجلد مشترك/USB)
// =============================================================================
class _OnlineUpdateCard extends ConsumerWidget {
  const _OnlineUpdateCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updater = ref.watch(updaterProvider);
    final notifier = ref.read(updaterProvider.notifier);

    final Color accent = updater.isReadyToInstall
        ? AppColors.success
        : updater.isDownloading
        ? AppColors.info
        : updater.isAvailable
        ? AppColors.warning
        : updater.isUpToDate
        ? AppColors.success
        : AppColors.primary;

    return SectionCard(
      title: 'تحديث النظام تلقائياً',
      icon: Icons.cloud_download_outlined,
      subtitle:
          'يفحص التحديثات وينزّلها ويثبّتها تلقائياً — من الإنترنت أو من مجلد '
          'مشترك/USB — دون أي تثبيت يدوي',
      actions: [
        if (updater.isChecking)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          )
        else if (updater.isReadyToInstall)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => notifier.installAndRestart(silent: true),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: const Text('تثبيت وإعادة التشغيل الآن'),
          )
        else
          FilledButton.icon(
            onPressed: () async {
              final res = await notifier.checkForUpdates(userInitiated: true);
              if (res.isAvailable && res.manifest != null && context.mounted) {
                showUpdateDialog(context, manifest: res.manifest);
              }
            },
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('فحص وجود تحديثات الآن'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  updater.isReadyToInstall
                      ? Icons.download_done_rounded
                      : updater.isDownloading
                      ? Icons.downloading_rounded
                      : updater.isAvailable
                      ? Icons.new_releases_outlined
                      : updater.isUpToDate
                      ? Icons.check_circle_outline
                      : Icons.cloud_done_outlined,
                  color: accent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (updater.isChecking) ...[
                      const Text(
                        'جاري البحث عن إصدارات جديدة...',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                    ] else if (updater.isDownloading) ...[
                      Text(
                        'جاري تنزيل التحديث تلقائياً في الخلفية... '
                        '(${Fmt.digits('${updater.downloadProgress?.percentInt ?? 0}')}%)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: updater.downloadProgress?.progress,
                        backgroundColor: AppColors.border,
                        color: AppColors.info,
                        minHeight: 7,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'يمكنك متابعة العمل بشكل طبيعي — التثبيت يتم عند إغلاق البرنامج.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ] else if (updater.isReadyToInstall) ...[
                      Text(
                        'التحديث v${Fmt.digits(updater.manifest?.version ?? '')} جاهز للتثبيت',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'سيُثبَّت تلقائياً عند إغلاق البرنامج، أو اضغط '
                        '«تثبيت وإعادة التشغيل الآن» لتطبيقه فوراً.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ] else if (updater.isAvailable) ...[
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            'يتوفر إصدار جديد: v${Fmt.digits(updater.manifest!.version)} (رقم ${Fmt.digits('${updater.manifest!.buildNumber}')})',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppColors.warning,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => showUpdateDialog(
                              context,
                              manifest: updater.manifest,
                            ),
                            icon: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                            ),
                            label: const Text('عرض التفاصيل والتنزيل'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        updater.manifest!.title,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ] else if (updater.isUpToDate) ...[
                      Text(
                        'أنت تعمل على أحدث إصدار متاح حالياً (v${Fmt.digits(AppInfo.version)})',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: AppColors.success,
                        ),
                      ),
                      if (updater.lastChecked != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          'آخر فحص: ${_dateFmt.format(updater.lastChecked!)}',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ] else if (updater.hasError) ...[
                      Text(
                        'تعذر فحص التحديثات: ${updater.errorMessage}',
                        style: TextStyle(
                          color: AppColors.danger,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else ...[
                      Text(
                        'الإصدار الحالي مثبت بنجاح: v${Fmt.digits(AppInfo.version)} (بناء ${Fmt.digits('${AppInfo.buildNumber}')})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'الفحص يعمل تلقائياً عند التشغيل وكل 6 ساعات — '
                        'والتحديث الجديد يُنزَّل ويُثبَّت من تلقاء نفسه.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
