import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/hardware_id.dart';
import '../../../core/security/license_codec.dart';
import '../../../core/security/master_key_service.dart';
import '../../../core/security/pin_hash.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../application/users_actions.dart';
import '../application/users_providers.dart';

/// فتح نافذة إعادة تعيين وحذف حساب المدير بتصريح المطور
Future<bool?> showEmergencyResetManagerDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (_) => const EmergencyResetManagerDialog(),
  );
}

class EmergencyResetManagerDialog extends ConsumerStatefulWidget {
  const EmergencyResetManagerDialog({super.key});

  @override
  ConsumerState<EmergencyResetManagerDialog> createState() =>
      _EmergencyResetManagerDialogState();
}

class _EmergencyResetManagerDialogState
    extends ConsumerState<EmergencyResetManagerDialog> {
  final _codeController = TextEditingController();
  final _newNameController = TextEditingController();
  final _newPinController = TextEditingController();
  final _confirmPinController = TextEditingController();

  String _machineId = '...';
  bool _wipeAll = false;
  bool _busy = false;
  String? _error;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _loadMachineId();
  }

  Future<void> _loadMachineId() async {
    final id = await HardwareId.getPrimaryId();
    if (mounted) {
      setState(() => _machineId = id);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _newNameController.dispose();
    _newPinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'أدخل كود المطور أو كود الاستعادة');
      return;
    }

    final newName = _newNameController.text.trim();
    final newPin = _newPinController.text.trim();
    final confirmPin = _confirmPinController.text.trim();

    final hasNewInfo =
        newName.isNotEmpty || newPin.isNotEmpty || confirmPin.isNotEmpty;

    if (hasNewInfo) {
      if (newName.isEmpty) {
        setState(() => _error = 'أدخل اسم المدير الجديد');
        return;
      }
      if (!isValidPinFormat(newPin)) {
        setState(
          () => _error =
              'الرقم السري يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام',
        );
        return;
      }
      if (newPin != confirmPin) {
        setState(() => _error = 'تأكيد الرقم السري غير مطابق');
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final isValid = await MasterKeyService.verifyMasterAuthorization(code);
      if (!isValid) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'كود المطور أو كود الاستعادة غير صحيح لهذا الجهاز';
        });
        return;
      }

      if (hasNewInfo) {
        // استبدال المدير مباشرة بالاسم والرقم الجديد
        final newId = await ref
            .read(usersActionsProvider)
            .emergencyReplaceManager(
              newName: newName,
              newPin: newPin,
              wipeAllUsers: _wipeAll,
            );

        // تسجيل الدخول بالمدير الجديد فوراً
        await ref
            .read(authProvider.notifier)
            .signIn(userId: newId, pin: newPin);

        if (!mounted) return;
        showAppSnack(
          context,
          'تم تعيين المدير الجديد ($newName) وتسجيل الدخول بنجاح',
          kind: SnackKind.success,
        );
      } else {
        // حذف المدير فقط والعودة لشاشة إنشاء الحساب
        await ref
            .read(usersActionsProvider)
            .emergencyResetManager(wipeAllUsers: _wipeAll);

        if (!mounted) return;
        showAppSnack(
          context,
          'تم حذف حساب المدير بنجاح — سيُطلب إدخال المدير الجديد',
          kind: SnackKind.success,
        );
      }

      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'حدث خطأ أثناء العملية: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.admin_panel_settings_outlined,
              color: AppColors.warning,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'استعادة / تغيير حساب المدير',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'هذا الإجراء مخصص لصاحب ومطور البرنامج في حالات نسيان المدير للرقم السري أو بيع الصيدلية لمالك جديد.\n'
                'قاعدة البيانات والأدوية وفواتير المبيعات والمشتريات محفوظة بالكامل ولن تتأثر.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),

              // صندوق كود الجهاز
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.devices_other,
                          size: 16,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'كود هذا الجهاز (Machine ID):',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _machineId));
                            showAppSnack(
                              context,
                              'تم نسخ كود الجهاز',
                              kind: SnackKind.success,
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 14),
                          label: const Text(
                            'نسخ الكود',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      LicenseCodec.formatDisplay(_machineId),
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'أعطِ كود الجهاز لصاحب البرنامج للحصول على كود تصريح الاستعادة.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // حقل كود المطور
              TextField(
                controller: _codeController,
                obscureText: _obscure,
                autofocus: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'كود تصريح المطور (Master Recovery Code) *',
                  hintText: 'RST-XXXX-XXXX أو كلمة سر المطور',
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure ? Icons.visibility : Icons.visibility_off,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),

              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 10),

              const Text(
                'بيانات المدير الجديد (اختياري لتعيينه فوراً):',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),

              TextField(
                controller: _newNameController,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'اسم المدير الجديد (مثال: د. محمد)',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newPinController,
                      enabled: !_busy,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(pinMaxLength),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'الرقم السري الجديد',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _confirmPinController,
                      enabled: !_busy,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(pinMaxLength),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'تأكيد الرقم السري',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // خيار حذف الموظفين أيضاً
              CheckboxListTile(
                value: _wipeAll,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _wipeAll = v ?? false),
                title: const Text(
                  'حذف حسابات الموظفين (الكاشير) أيضاً',
                  style: TextStyle(fontSize: 12.5),
                ),
                subtitle: const Text(
                  'عند التفعيل: تُحذف جميع الحسابات لتبدأ الصيدلية من الصفر. افتراضياً: يُستبدل المدير فقط.',
                  style: TextStyle(fontSize: 11),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: AppColors.danger, fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _confirm,
          style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_outline, size: 18),
          label: const Text('تأكيد وحفظ التغيير'),
        ),
      ],
    );
  }
}
