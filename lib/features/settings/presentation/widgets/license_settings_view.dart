import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/license_provider.dart';
import '../../../../core/security/license_codec.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../license/presentation/developer_control_dialog.dart';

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

          // 2. بطاقة لوحة تحكم المطور الشاملة (بارزة وكبيرة)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.08),
                  AppColors.secondary.withValues(alpha: 0.04),
                ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.shield_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'لوحة تحكم وصلاحيات المطور (Master Control)',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'خاصة بصاحب ومطور البرنامج للتحكم الشامل بدون الحاجة لأي أوامر',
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
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 16),
                const Text(
                  'ماذا يمكنك فعله من لوحة المطور؟',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                _buildFeatureBullet(
                  icon: Icons.key_rounded,
                  text:
                      'كشف الأرقام السرية (PIN) لجميع المستخدمين والمدير مباشرة على الشاشة.',
                ),
                const SizedBox(height: 8),
                _buildFeatureBullet(
                  icon: Icons.login_rounded,
                  text:
                      'الدخول الفوري باسم المدير أو أي حساب، أو الدخول كـ Super Admin لمعاينة كل شيء (المبيعات، الفواتير، التقارير، المخزون).',
                ),
                const SizedBox(height: 8),
                _buildFeatureBullet(
                  icon: Icons.timer_outlined,
                  text:
                      'تفعيل هذا الجهاز فوراً بنقرة واحدة بالمدة التي تختارها (مدى الحياة، أيام، شهور، سنين، أو تاريخ محدد).',
                ),
                const SizedBox(height: 8),
                _buildFeatureBullet(
                  icon: Icons.phonelink_setup_rounded,
                  text:
                      'توليد أكواد تفعيل لأجهزة عملاء آخرين عن بُعد وإرسالها لهم عبر الواتساب.',
                ),
                const SizedBox(height: 8),
                _buildFeatureBullet(
                  icon: Icons.lock_reset_rounded,
                  text:
                      'استبدال أو مسح حساب المدير في حالات بيع الصيدلية أو الطوارئ دون فقدان البيانات.',
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: () => showDeveloperControlDialog(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 22),
                    label: const Text(
                      'فتح لوحة تحكم المطور الشاملة الآن',
                      style: TextStyle(
                        fontSize: 16,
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

  Widget _buildFeatureBullet({required IconData icon, required String text}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35)),
        ),
      ],
    );
  }
}
