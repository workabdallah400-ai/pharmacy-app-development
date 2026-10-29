import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/license_provider.dart';
import '../../../../core/security/license_codec.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/url_launcher_utils.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../../shared/widgets/dashboard_cards.dart';

/// صفحة إدارة التراخيص وبوابة المطور داخل إعدادات النظام
class LicenseSettingsView extends ConsumerWidget {
  const LicenseSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final licenseAsync = ref.watch(licenseProvider);
    final lic = licenseAsync.value;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. بطاقة معلومات الترخيص للجهاز الحالي
          SectionCard(
            title: 'ترخيص البرنامج للجهاز الحالي',
            icon: Icons.verified_user_rounded,
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'إعادة فحص الترخيص',
                onPressed: () => ref.read(licenseProvider.notifier).refresh(),
              ),
              if (lic != null) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: lic.primaryMachineId),
                    );
                    showAppSnack(
                      context,
                      'تم نسخ كود الجهاز بنجاح',
                      kind: SnackKind.success,
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('نسخ كود الجهاز'),
                ),
              ],
            ],
            child: lic == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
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
                                      : Icons.warning_amber_rounded,
                                  size: 18,
                                  color: lic.canAccessApp
                                      ? AppColors.success
                                      : AppColors.danger,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  lic.statusDescription,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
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
                      const SizedBox(height: 14),
                      Text(
                        'كود هذا الجهاز (Machine Code):',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        LicenseCodec.formatDisplay(lic.primaryMachineId),
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                          letterSpacing: 1.5,
                        ),
                      ),
                      if (lic.licenseKey != null &&
                          lic.licenseKey!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SelectableText(
                          'مفتاح التفعيل الحالي: ${lic.licenseKey}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                      if (!lic.isLifetime && lic.expiresAt != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'تاريخ انتهاء الترخيص: ${lic.formattedExpiry}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 24),

          // 2. بطاقة الدعم الفني وتجديد التراخيص
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF25D366).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.support_agent_rounded,
                        color: Color(0xFF25D366),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'الدعم الفني وتجديد تراخيص النظام',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'تواصل مباشرة مع المطور لتجديد الترخيص، إضافة أجهزة جديدة، أو طلب الترقية والدعم الفني.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'المطور: ${UrlLauncherUtils.defaultDeveloperName}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.phone_iphone_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'هاتف / واتساب: ${UrlLauncherUtils.defaultDeveloperPhone}',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final machineId = lic?.primaryMachineId ?? '';
                      final msg =
                          'السلام عليكم ${UrlLauncherUtils.defaultDeveloperName}،\n'
                          'أود التواصل معكم بخصوص ترخيص برنامج صيدليتي.\n'
                          'كود الجهاز: $machineId';
                      await UrlLauncherUtils.openWhatsApp(
                        phone: UrlLauncherUtils.defaultDeveloperPhone,
                        message: msg,
                      );
                      if (context.mounted) {
                        showAppSnack(
                          context,
                          'تم فتح محادثة واتساب للتواصل مع المطور',
                          kind: SnackKind.success,
                        );
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                    label: const Text(
                      'مراسلة المطور عبر واتساب (01201395243)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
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
