import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_info.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'app_update_manifest.dart';
import 'updater_providers.dart';

/// عرض نافذة تفاصيل التحديث وتنزيله
Future<void> showUpdateDialog(
  BuildContext context, {
  AppUpdateManifest? manifest,
}) async {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _UpdateDialog(initialManifest: manifest),
  );
}

class _UpdateDialog extends ConsumerStatefulWidget {
  const _UpdateDialog({this.initialManifest});
  final AppUpdateManifest? initialManifest;

  @override
  ConsumerState<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<_UpdateDialog> {
  bool _silentInstall = true;
  bool _isInstalling = false;

  Future<void> _startUpdateFlow() async {
    final notifier = ref.read(updaterProvider.notifier);
    await notifier.startDownload();
    if (!mounted) return;

    final updater = ref.read(updaterProvider);
    if (updater.isReadyToInstall) {
      setState(() => _isInstalling = true);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!mounted) return;
      await notifier.installAndRestart(silent: _silentInstall);
    }
  }

  Future<void> _installNowFlow() async {
    final notifier = ref.read(updaterProvider.notifier);
    setState(() => _isInstalling = true);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    await notifier.installAndRestart(silent: _silentInstall);
  }

  @override
  Widget build(BuildContext context) {
    final updater = ref.watch(updaterProvider);
    final notifier = ref.read(updaterProvider.notifier);

    final m = updater.manifest ?? widget.initialManifest;

    if (m == null && !updater.isChecking) {
      return AlertDialog(
        title: const Text('فحص التحديثات'),
        content: const Text('لا توجد بيانات تحديث متاحة حالياً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      );
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // الرأس: أيقونة + العنوان + أرقام الإصدارات
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.system_update_alt_rounded,
                      color: AppColors.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              m?.title ?? 'تحديث جديد للنظام',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (m?.mandatory == true) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.danger.withValues(
                                    alpha: 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'إلزامي',
                                  style: TextStyle(
                                    color: AppColors.danger,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              'الإصدار الحالي: ${Fmt.digits(AppInfo.version)}',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 13,
                              ),
                            ),
                            const Text('  ←  ', style: TextStyle(fontSize: 12)),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'الإصدار الجديد: ${Fmt.digits(m?.version ?? '')}',
                                style: TextStyle(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!_isInstalling &&
                      updater.step != UpdateStep.downloading &&
                      m?.mandatory != true)
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                ],
              ),

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 14),

              // التفاصيل الإضافية (الحجم والتاريخ)
              Row(
                children: [
                  if (m?.formattedFileSize.isNotEmpty == true) ...[
                    Icon(
                      Icons.sd_storage_outlined,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'الحجم: ${m!.formattedFileSize}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 18),
                  ],
                  if (m?.releaseDate?.isNotEmpty == true) ...[
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'تاريخ النشر: ${m!.releaseDate}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 12),

              // صندوق ملاحظات التحديث (سجل التغييرات)
              const Text(
                'ما الجديد في هذا التحديث:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      (m?.releaseNotes.isNotEmpty == true)
                          ? m!.releaseNotes
                          : 'تحسينات عامة في الأداء واستقرار النظام.',
                      style: const TextStyle(fontSize: 13, height: 1.6),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // منطقة حالة التنزيل والتقدم أو التثبيت أو الأخطاء
              if (_isInstalling) ...[
                _buildInstallingSection(),
              ] else if (updater.isDownloading) ...[
                _buildDownloadSection(updater),
              ] else if (updater.isReadyToInstall) ...[
                _buildReadySection(),
              ] else if (updater.hasError) ...[
                _buildErrorSection(updater.errorMessage ?? 'حدث خطأ غير متوقع'),
              ] else ...[
                // تنبيه أمان البيانات
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'تحديث آمن تماماً: قاعدة البيانات وفواتيرك وبيانات الصيدلية محفوظة بالكامل ولن تتأثر إطلاقاً.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // أزرار التحكم
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_isInstalling) ...[
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'جاري إغلاق البرنامج وإعادة التشغيل بالتحديث الجديد...',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.success,
                      ),
                    ),
                  ] else if (updater.isDownloading) ...[
                    OutlinedButton.icon(
                      onPressed: () => notifier.cancelDownload(),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('إلغاء التنزيل'),
                    ),
                  ] else if (updater.isReadyToInstall) ...[
                    if (m?.mandatory != true)
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('تأجيل التثبيت'),
                      ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _installNowFlow,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success,
                      ),
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: const Text('تثبيت وإعادة التشغيل الآن'),
                    ),
                  ] else ...[
                    if (m?.mandatory != true)
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('لاحقاً'),
                      ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _startUpdateFlow,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      icon: const Icon(
                        Icons.system_update_alt_rounded,
                        size: 18,
                      ),
                      label: const Text('تحديث البرنامج الآن'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstallingSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.8,
              color: AppColors.success,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تم تنزيل التحديث بنجاح! جاري التثبيت الآن...',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'سيتم إغلاق البرنامج وتطبيق التحديث وإعادة تشغيله تلقائياً بالإصدار الجديد خلال لحظات. بياناتك وفواتيرك محفوظة بالكامل.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadSection(UpdaterState updater) {
    final prog = updater.downloadProgress;
    final percent = prog?.percentInt ?? 0;
    final progressVal = prog?.progress;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'جاري تنزيل التحديث... (${Fmt.digits('$percent')}%)',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (prog != null)
                Text(
                  '${prog.formattedReceived} / ${prog.formattedTotal}',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: progressVal,
            backgroundColor: AppColors.border,
            color: AppColors.primary,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 6),
          if (prog != null && prog.speedBytesPerSec > 0)
            Text(
              'سرعة التنزيل: ${prog.formattedSpeed}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
            ),
        ],
      ),
    );
  }

  Widget _buildReadySection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'اكتمل التنزيل بنجاح وجاهز للتثبيت الفوري!',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'سيتم إغلاق البرنامج وتطبيق التحديث في ثوانٍ، ثم إعادة تشغيل البرنامج بالنسخة الجديدة تلقائياً دون فقدان أي بيانات.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => setState(() => _silentInstall = !_silentInstall),
            borderRadius: BorderRadius.circular(4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: _silentInstall,
                  onChanged: (v) => setState(() => _silentInstall = v ?? true),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                const SizedBox(width: 4),
                const Text(
                  'تثبيت سريع وصامت بدون نوافذ إضافية (موصى به)',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorSection(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'حدث خطأ أثناء العملية',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: TextStyle(color: AppColors.danger, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
