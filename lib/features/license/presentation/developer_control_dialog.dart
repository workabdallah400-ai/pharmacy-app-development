import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/users_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/license_provider.dart';
import '../../../core/security/hardware_id.dart';
import '../../../core/security/license_codec.dart';
import '../../../core/security/master_key_service.dart';
import '../../../core/security/pin_hash.dart';
import '../../../core/theme/app_colors.dart';
import '../../users/application/users_providers.dart';
import '../../users/domain/user_models.dart';
import '../../users/presentation/emergency_reset_dialog.dart';

/// فتح نافذة لوحة تحكم وصلاحيات المطور الرئيسية
Future<void> showDeveloperControlDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const DeveloperControlDialog(),
  );
}

class DeveloperControlDialog extends ConsumerStatefulWidget {
  const DeveloperControlDialog({super.key});

  @override
  ConsumerState<DeveloperControlDialog> createState() =>
      _DeveloperControlDialogState();
}

class _DeveloperControlDialogState extends ConsumerState<DeveloperControlDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // حالة التحقق من تصريح المطور
  bool _isAuthenticated = false;
  final _authCodeController = TextEditingController();
  String? _authError;
  bool _verifying = false;

  // حالة تبويب المستخدمين
  List<Map<String, Object?>> _usersWithPins = [];
  bool _loadingUsers = false;
  final Set<int> _revealedPinIds = {};

  // حالة تبويب الترخيص
  String _currentMachineId = '';
  String _selectedDurationType = 'LIFETIME';
  DateTime? _customExpiryDate;
  bool _isActivatingCurrent = false;

  // كود التفعيل للعميل الآخر
  final _remoteMachineIdController = TextEditingController();
  String _remoteDurationType = 'LIFETIME';
  DateTime? _remoteCustomExpiryDate;
  String? _generatedRemoteKey;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadPrimaryMachineId();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _authCodeController.dispose();
    _remoteMachineIdController.dispose();
    super.dispose();
  }

  Future<void> _loadPrimaryMachineId() async {
    final id = await HardwareId.getPrimaryId();
    if (mounted) {
      setState(() => _currentMachineId = id);
    }
  }

  Future<void> _verifyDeveloper() async {
    final code = _authCodeController.text.trim();
    if (code.isEmpty) {
      setState(() => _authError = 'يرجى إدخال كلمة سر المطور أو كود الاستعادة');
      return;
    }
    setState(() {
      _verifying = true;
      _authError = null;
    });

    final ok = await MasterKeyService.verifyMasterAuthorization(code);
    if (!mounted) return;

    if (ok) {
      setState(() {
        _isAuthenticated = true;
        _verifying = false;
      });
      _loadUsers();
    } else {
      setState(() {
        _verifying = false;
        _authError = 'كود تصريح المطور غير صحيح!';
      });
    }
  }

  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    final db = ref.read(databaseHelperProvider);
    final list = await db.getUsersWithDecryptedPins();
    if (mounted) {
      setState(() {
        _usersWithPins = list;
        _loadingUsers = false;
      });
    }
  }

  Future<void> _changeUserPin(int userId, String userName) async {
    final pinController = TextEditingController();
    String? error;

    final changed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('تعديل الرقم السري لـ $userName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinController,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(
                  labelText:
                      'الرقم السري الجديد ($pinMinLength - $pinMaxLength أرقام)',
                  errorText: error,
                  prefixIcon: const Icon(Icons.pin_outlined),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final pin = pinController.text.trim();
                if (!isValidPinFormat(pin)) {
                  setDlgState(() {
                    error =
                        'الرقم يجب أن يكون من $pinMinLength إلى $pinMaxLength أرقام';
                  });
                  return;
                }
                final db = ref.read(databaseHelperProvider);
                await db.developerForceSetPin(userId: userId, newPin: pin);
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('حفظ الرقم السري'),
            ),
          ],
        ),
      ),
    );

    if (changed == true) {
      ref.read(usersRevisionProvider.notifier).bump();
      await _loadUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم تحديث الرقم السري للمستخدم $userName بنجاح'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  Future<void> _impersonateUser(Map<String, Object?> row) async {
    final user = User.fromRow(row);
    await ref.read(authProvider.notifier).developerSignInAs(user);
    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم الدخول بنجاح بصلاحيات: ${user.name}'),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  Future<void> _signInAsSuperAdmin() async {
    await ref.read(authProvider.notifier).developerSignInAsSuperAdmin();
    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('تم الدخول كـ Super Admin بكافة الصلاحيات!'),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  DateTime? _calculateTargetExpiry(String durationType, DateTime? customDate) {
    final now = DateTime.now();
    return switch (durationType) {
      '7DAYS' => now.add(const Duration(days: 7)),
      '15DAYS' => now.add(const Duration(days: 15)),
      '30DAYS' => now.add(const Duration(days: 30)),
      '90DAYS' => DateTime(now.year, now.month + 3, now.day),
      '180DAYS' => DateTime(now.year, now.month + 6, now.day),
      '1YEAR' => DateTime(now.year + 1, now.month, now.day),
      '2YEARS' => DateTime(now.year + 2, now.month, now.day),
      'CUSTOM' => customDate ?? now.add(const Duration(days: 30)),
      _ => null, // LIFETIME
    };
  }

  Future<void> _activateCurrentDevice() async {
    setState(() => _isActivatingCurrent = true);
    try {
      final isLifetime = _selectedDurationType == 'LIFETIME';
      final targetDate = _calculateTargetExpiry(
        _selectedDurationType,
        _customExpiryDate,
      );

      final key = await ref
          .read(licenseProvider.notifier)
          .activateDirectly(
            licenseType: isLifetime ? 'LIFETIME' : 'EXPIRING',
            expiresAt: targetDate,
          );

      if (mounted) {
        setState(() => _isActivatingCurrent = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم تفعيل هذا الجهاز بنجاح! المفتاح: $key'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isActivatingCurrent = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل التفعيل: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  void _generateRemoteKey() {
    final rawMachine = _remoteMachineIdController.text.trim();
    if (rawMachine.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('يرجى كتابة أو لصق كود جهاز العميل أولاً'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    final isLifetime = _remoteDurationType == 'LIFETIME';
    final targetDate = _calculateTargetExpiry(
      _remoteDurationType,
      _remoteCustomExpiryDate,
    );

    final key = LicenseCodec.generateKey(
      rawMachine,
      licenseType: isLifetime ? 'LIFETIME' : 'EXPIRING',
      expiresAt: targetDate,
    );

    setState(() => _generatedRemoteKey = key);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 660),
        child: _isAuthenticated
            ? _buildAuthenticatedContent()
            : _buildLoginGate(),
      ),
    );
  }

  Widget _buildLoginGate() {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.shield_rounded,
                  color: AppColors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'بوابة تحكم المطور وصاحب البرنامج',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'مخصصة للمطور فقط لإدارة التراخيص وكشف كلمات المرور والتحكم الشامل',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Divider(height: 1),
          const SizedBox(height: 24),
          TextField(
            controller: _authCodeController,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'أدخل كلمة السر الرئيسية للمطور (Master Passphrase)',
              hintText: 'أو كود الاستعادة للجهاز RST-XXXX-XXXX',
              errorText: _authError,
              prefixIcon: const Icon(Icons.vpn_key_rounded),
            ),
            onSubmitted: (_) => _verifyDeveloper(),
          ),
          const SizedBox(height: 10),
          Text(
            'كود الجهاز الحالي: ${LicenseCodec.formatDisplay(_currentMachineId)}',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('إلغاء'),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _verifying ? null : _verifyDeveloper,
                icon: _verifying
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_open_rounded),
                label: const Text('دخول لوحة المطور'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAuthenticatedContent() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('لوحة تحكم المطور الشاملة (Master Control)'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'إغلاق',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textMuted,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(
              icon: Icon(Icons.people_alt_rounded),
              text: 'المستخدمون وكلمات المرور',
            ),
            Tab(
              icon: Icon(Icons.verified_rounded),
              text: 'إدارة وتفعيل الترخيص',
            ),
            Tab(
              icon: Icon(Icons.build_circle_rounded),
              text: 'الطوارئ والصلاحيات',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildUsersTab(), _buildLicenseTab(), _buildEmergencyTab()],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  //  تبويب 1: المستخدمون وكلمات المرور
  // ---------------------------------------------------------------------------
  Widget _buildUsersTab() {
    if (_loadingUsers) {
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.remove_red_eye_outlined,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'أرقام الدخول السرية الخاصة بجميع المستخدمين (مكشوفة للمطور حصراً):',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'تحديث القائمة',
                onPressed: _loadUsers,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _usersWithPins.isEmpty
                ? const Center(child: Text('لا يوجد مستخدمون مسجلون حالياً'))
                : ListView.separated(
                    itemCount: _usersWithPins.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final u = _usersWithPins[idx];
                      final id = u['id'] as int;
                      final name = (u['name'] as String?) ?? '';
                      final role = (u['role'] as String?) ?? 'cashier';
                      final pin = (u['decrypted_pin'] as String?) ?? '—';
                      final isActive = (u['is_active'] as int? ?? 1) == 1;
                      final isRevealed = _revealedPinIds.contains(id);

                      final roleLabel = switch (role) {
                        'admin' => 'مدير النظام',
                        'manager' => 'مدير الصيدلية',
                        _ => 'موظف كاشير',
                      };

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: role == 'admin'
                              ? AppColors.primary
                              : (role == 'manager'
                                    ? Colors.orange
                                    : Colors.grey),
                          child: Icon(
                            role == 'admin'
                                ? Icons.admin_panel_settings
                                : (role == 'manager'
                                      ? Icons.manage_accounts
                                      : Icons.person),
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (isActive ? Colors.green : Colors.red)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                isActive ? roleLabel : '$roleLabel (معطّل)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isActive
                                      ? Colors.green.shade800
                                      : Colors.red.shade800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Row(
                          children: [
                            const Text(
                              'الرقم السري: ',
                              style: TextStyle(fontSize: 12),
                            ),
                            Text(
                              isRevealed ? pin : '••••',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                letterSpacing: isRevealed ? 2 : 1,
                                color: isRevealed
                                    ? AppColors.primary
                                    : AppColors.textMuted,
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                isRevealed
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                size: 16,
                              ),
                              tooltip: isRevealed ? 'إخفاء' : 'كشف',
                              onPressed: () {
                                setState(() {
                                  if (isRevealed) {
                                    _revealedPinIds.remove(id);
                                  } else {
                                    _revealedPinIds.add(id);
                                  }
                                });
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy, size: 15),
                              tooltip: 'نسخ الرقم السري',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: pin));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'تم نسخ الرقم السري لـ $name',
                                    ),
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton.icon(
                              icon: const Icon(Icons.edit, size: 15),
                              label: const Text('تعديل الرقم'),
                              onPressed: () => _changeUserPin(id, name),
                            ),
                            const SizedBox(width: 6),
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.login, size: 15),
                              label: const Text('دخول بهذا الحساب'),
                              onPressed: () => _impersonateUser(u),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.security_rounded),
                  label: const Text('دخول مباشر كـ Super Admin'),
                  onPressed: _signInAsSuperAdmin,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('استبدال / إنشاء حساب مدير جديد'),
                  onPressed: () => showEmergencyResetManagerDialog(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  //  تبويب 2: إدارة وتفعيل الترخيص (المدة، أيام، شهور، سنين، مدى الحياة)
  // ---------------------------------------------------------------------------
  Widget _buildLicenseTab() {
    final licenseAsync = ref.watch(licenseProvider);
    final lic = licenseAsync.value;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // كارت معلومات الجهاز الحالي
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.computer, color: AppColors.primary, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'معلومات الجهاز الحالي:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.copy, size: 16),
                      tooltip: 'نسخ كود الجهاز',
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _currentMachineId),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('تم نسخ كود الجهاز الحالي'),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'كود الجهاز: ${LicenseCodec.formatDisplay(_currentMachineId)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'حالة الترخيص: ${lic?.statusDescription ?? 'جارِ الفحص...'}',
                  style: TextStyle(
                    fontSize: 13,
                    color: (lic?.canAccessApp ?? false)
                        ? AppColors.success
                        : AppColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // قسم 1: التفعيل الفوري للجهاز الحالي
          Text(
            'تفعيل هذا الجهاز الحالي فوراً:',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedDurationType,
                  decoration: const InputDecoration(
                    labelText: 'المدة المطلوبة',
                    prefixIcon: Icon(Icons.timer_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'LIFETIME',
                      child: Text('مدى الحياة (دائم)'),
                    ),
                    DropdownMenuItem(
                      value: '7DAYS',
                      child: Text('7 أيام (تجريبي)'),
                    ),
                    DropdownMenuItem(value: '15DAYS', child: Text('15 يوماً')),
                    DropdownMenuItem(
                      value: '30DAYS',
                      child: Text('شهر كامل (30 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: '90DAYS',
                      child: Text('3 شهور (90 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: '180DAYS',
                      child: Text('6 شهور (نصف سنة)'),
                    ),
                    DropdownMenuItem(
                      value: '1YEAR',
                      child: Text('سنة كاملة (365 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: '2YEARS',
                      child: Text('سنتان (730 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: 'CUSTOM',
                      child: Text('تاريخ مخصص...'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedDurationType = val);
                      if (val == 'CUSTOM') _pickCustomDate(forRemote: false);
                    }
                  },
                ),
              ),
              if (_selectedDurationType == 'CUSTOM') ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const Icon(Icons.calendar_month),
                  tooltip: 'اختيار التاريخ',
                  onPressed: () => _pickCustomDate(forRemote: false),
                ),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isActivatingCurrent
                      ? null
                      : _activateCurrentDevice,
                  icon: _isActivatingCurrent
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt_rounded),
                  label: const Text('تفعيل فوراً'),
                ),
              ),
            ],
          ),
          if (_selectedDurationType == 'CUSTOM' && _customExpiryDate != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'تاريخ الانتهاء المختار: ${_customExpiryDate!.year}/${_customExpiryDate!.month}/${_customExpiryDate!.day}',
                style: TextStyle(fontSize: 12, color: AppColors.primary),
              ),
            ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),

          // قسم 2: توليد كود لجهاز عميل آخر (عن بُعد)
          Text(
            'توليد كود تفعيل لجهاز عميل آخر (إرسال عبر واتساب أو هاتفياً):',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _remoteMachineIdController,
            decoration: const InputDecoration(
              labelText: 'كود جهاز العميل (مثال: PH-F496-344D-5FA3)',
              prefixIcon: Icon(Icons.phonelink_setup_rounded),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _remoteDurationType,
                  decoration: const InputDecoration(
                    labelText: 'مدة ترخيص العميل',
                    prefixIcon: Icon(Icons.timelapse),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'LIFETIME',
                      child: Text('مدى الحياة (دائم)'),
                    ),
                    DropdownMenuItem(
                      value: '7DAYS',
                      child: Text('7 أيام (تجريبي)'),
                    ),
                    DropdownMenuItem(value: '15DAYS', child: Text('15 يوماً')),
                    DropdownMenuItem(
                      value: '30DAYS',
                      child: Text('شهر كامل (30 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: '90DAYS',
                      child: Text('3 شهور (90 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: '180DAYS',
                      child: Text('6 شهور (نصف سنة)'),
                    ),
                    DropdownMenuItem(
                      value: '1YEAR',
                      child: Text('سنة كاملة (365 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: '2YEARS',
                      child: Text('سنتان (730 يوماً)'),
                    ),
                    DropdownMenuItem(
                      value: 'CUSTOM',
                      child: Text('تاريخ مخصص...'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _remoteDurationType = val);
                      if (val == 'CUSTOM') _pickCustomDate(forRemote: true);
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _generateRemoteKey,
                icon: const Icon(Icons.key),
                label: const Text('توليد الكود'),
              ),
            ],
          ),
          if (_remoteDurationType == 'CUSTOM' &&
              _remoteCustomExpiryDate != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'تاريخ الانتهاء المختار للعميل: ${_remoteCustomExpiryDate!.year}/${_remoteCustomExpiryDate!.month}/${_remoteCustomExpiryDate!.day}',
                style: TextStyle(fontSize: 12, color: AppColors.primary),
              ),
            ),
          if (_generatedRemoteKey != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primary),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'مفتاح التفعيل المولد للعميل:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          _generatedRemoteKey!,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'نسخ الكود',
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: _generatedRemoteKey!),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم نسخ مفتاح التفعيل للحافظة'),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickCustomDate({required bool forRemote}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 10)),
    );
    if (picked != null) {
      setState(() {
        if (forRemote) {
          _remoteCustomExpiryDate = picked;
        } else {
          _customExpiryDate = picked;
        }
      });
    }
  }

  // ---------------------------------------------------------------------------
  //  تبويب 3: الطوارئ والصلاحيات
  // ---------------------------------------------------------------------------
  Widget _buildEmergencyTab() {
    final recoveryCode = MasterKeyService.generateRecoveryCode(
      _currentMachineId,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade700),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.amber.shade900,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'كود الاستعادة الديناميكي لهذا الجهاز:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SelectableText(
                      recoveryCode,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        color: Colors.amber.shade900,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.copy),
                      tooltip: 'نسخ كود الاستعادة',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: recoveryCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ كود الاستعادة')),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'يمكنك إعطاء هذا الكود للصيدلي ليفتح به شاشة الطوارئ دون كشف كلمة سر المطور الثابتة.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'إجراءات الطوارئ وإعادة ضبط الصيدلية:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 12),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: AppColors.border),
            ),
            leading: const Icon(Icons.lock_reset_rounded, color: Colors.orange),
            title: const Text('حذف أو استبدال حساب المدير الحالي'),
            subtitle: const Text(
              'يُبقي على حسابات الكاشير ويسمح بوضع مدير جديد.',
            ),
            trailing: FilledButton.tonal(
              onPressed: () => showEmergencyResetManagerDialog(context),
              child: const Text('فتح الاستعادة'),
            ),
          ),
        ],
      ),
    );
  }
}
