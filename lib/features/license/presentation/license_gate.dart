import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/license_provider.dart';
import '../../../core/theme/app_colors.dart';
import 'activation_screen.dart';

/// بوابة فحص ترخيص الجهاز:
/// - إذا كان الجهاز غير مفعّل ← تعرض شاشة التفعيل مباشرة.
/// - إذا كان الجهاز مفعلاً ← تمرر المستخدم إلى باقي أجزاء التطبيق (بوابة الدخول).
class LicenseGate extends ConsumerWidget {
  const LicenseGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final licenseAsync = ref.watch(licenseProvider);

    return licenseAsync.when(
      loading: () => Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 16),
              Text(
                'جارِ التحقق من ترخيص النظام...',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.danger,
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  'تعذّر قراءة بيانات الترخيص',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$err',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => ref.read(licenseProvider.notifier).refresh(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (info) {
        if (!info.canAccessApp) {
          return ActivationScreen(
            machineId: info.primaryMachineId,
            isExpired: info.isExpired,
            isClockManipulated: info.isClockManipulated,
            isRevoked: info.isRevoked,
            expiresAt: info.expiresAt,
          );
        }
        return child;
      },
    );
  }
}
