import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/pin_hash.dart';
import '../../../core/theme/app_colors.dart';
import '../application/users_actions.dart';
import '../application/users_providers.dart';
import '../domain/user_models.dart';
import '../../../core/utils/url_launcher_utils.dart';
import 'emergency_reset_dialog.dart';

/// بوابة الدخول:
/// - أول تشغيل (لا مستخدمين) ← إنشاء حساب المدير.
/// - وجود مستخدم نشط ← تسجيل الدخول إلزامي.
class LoginGate extends ConsumerWidget {
  const LoginGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    Widget content;
    if (auth.loading) {
      content = const _AuthShell(
        title: 'جارِ تجهيز النظام...',
        subtitle: 'لحظات قليلة وتظهر شاشة الدخول',
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (auth.error != null) {
      content = _AuthShell(
        title: 'تعذّر تجهيز الدخول',
        subtitle: 'أعد تشغيل البرنامج أو راجع السجل',
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            auth.error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.danger),
          ),
        ),
      );
    } else if (auth.activeUsers == 0) {
      content = const _FirstRunSetup();
    } else if (auth.user == null) {
      content = const _LoginScreen();
    } else {
      return child;
    }

    return content;
  }
}

/// إطار موحّد لشاشات الدخول (شعار + عنوان + بطاقة).
class _AuthShell extends StatelessWidget {
  const _AuthShell({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primary, AppColors.secondary],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(
                    Icons.local_pharmacy,
                    size: 40,
                    color: AppColors.onPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'صيدليتي',
                  style: TextStyle(fontSize: 27, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 22),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: child,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'البرنامج يعمل دون إنترنت • البيانات محفوظة محليًا',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
//  أول تشغيل: إنشاء حساب المدير
// =============================================================================

class _FirstRunSetup extends ConsumerStatefulWidget {
  const _FirstRunSetup();

  @override
  ConsumerState<_FirstRunSetup> createState() => _FirstRunSetupState();
}

class _FirstRunSetupState extends ConsumerState<_FirstRunSetup> {
  final _name = TextEditingController();
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final pin = _pin.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اسم المدير مطلوب');
      return;
    }
    if (!isValidPinFormat(pin)) {
      setState(
        () => _error = 'الرقم السري من $pinMinLength إلى $pinMaxLength أرقام',
      );
      return;
    }
    if (pin != _confirm.text.trim()) {
      setState(() => _error = 'تأكيد الرقم غير مطابق');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(usersActionsProvider)
          .create(name: name, pin: pin, role: UserRole.admin.name);
      final error = await ref
          .read(authProvider.notifier)
          .signIn(userId: id, pin: pin);
      if (!mounted) return;
      if (error != null) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّر إنشاء الحساب: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthShell(
      title: 'أول تشغيل — أنشئ حساب المدير',
      subtitle:
          'هذا الحساب يدير الأسعار والجرد والمشتريات ويضيف حسابات الموظفين.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            enabled: !_busy,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'اسم المدير *',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 14),
          _PinField(
            controller: _pin,
            label: 'الرقم السري *',
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          _PinField(
            controller: _confirm,
            label: 'تأكيد الرقم السري *',
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(
            'من $pinMinLength إلى $pinMaxLength أرقام — احفظه جيدًا، '
            'به تدخل للبرنامج وتدير الموظفين.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.danger, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.admin_panel_settings_outlined),
            label: const Text('إنشاء حساب المدير وبدء الاستخدام'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
//  تسجيل الدخول
// =============================================================================

class _LoginScreen extends ConsumerStatefulWidget {
  const _LoginScreen();

  @override
  ConsumerState<_LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<_LoginScreen> {
  User? _selected;
  final _pin = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _select(User user) {
    setState(() {
      _selected = user;
      _error = null;
      _pin.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Future<void> _submit() async {
    final user = _selected;
    if (user == null) {
      setState(() => _error = 'اختر حسابك أولاً');
      return;
    }
    final pin = _pin.text.trim();
    if (pin.isEmpty) {
      setState(() => _error = 'أدخل الرقم السري');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(authProvider.notifier)
        .signIn(userId: user.id, pin: pin);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
        _pin.clear();
      });
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider);
    return _AuthShell(
      title: 'تسجيل الدخول',
      subtitle: 'اختر حسابك ثم أدخل الرقم السري',
      child: users.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Text(
          'تعذّر تحميل المستخدمين: $e',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.danger),
        ),
        data: (all) {
          final active = [
            for (final u in all)
              if (u.isActive) u,
          ];
          if (active.isEmpty) {
            return Text(
              'لا يوجد مستخدم نشط — أعد تشغيل البرنامج أو استعد نسخة احتياطية.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.warning),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  for (final u in active)
                    _UserCard(
                      user: u,
                      selected: _selected?.id == u.id,
                      onTap: _busy ? null : () => _select(u),
                    ),
                ],
              ),
              if (_selected != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'أهلاً ${_selected!.name} — ${_selected!.role.label}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _PinField(
                        controller: _pin,
                        focusNode: _focus,
                        label: 'الرقم السري',
                        enabled: !_busy,
                        onSubmitted: (_) => _submit(),
                      ),
                    ],
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.danger, fontSize: 12.5),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy || _selected == null ? null : _submit,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: const Text('دخول'),
              ),
              const SizedBox(height: 14),
              Text(
                'المدير: كل الصلاحيات (الأسعار، الجرد، المشتريات، الموظفون).\n'
                'الموظف: البيع واستلام البضاعة وإضافة الأصناف فقط.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      await UrlLauncherUtils.openWhatsApp(
                        phone: UrlLauncherUtils.defaultDeveloperPhone,
                        message:
                            'السلام عليكم م/ عبد الله جميل، أود التواصل مع الدعم الفني لبرنامج صيدليتي.',
                      );
                    },
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 16,
                      color: Color(0xFF25D366),
                    ),
                    label: const Text(
                      'الدعم الفني (واتساب)',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF25D366),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => showEmergencyResetManagerDialog(context),
                    icon: const Icon(Icons.lock_reset, size: 16),
                    label: const Text(
                      'استعادة المدير',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PinField extends StatelessWidget {
  const _PinField({
    required this.controller,
    required this.label,
    required this.enabled,
    required this.onSubmitted,
    this.focusNode,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<String> onSubmitted;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      obscureText: true,
      keyboardType: TextInputType.text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 20, letterSpacing: 5),
      inputFormatters: [LengthLimitingTextInputFormatter(50)],
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.password),
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.selected,
    required this.onTap,
  });
  final User user;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 150,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderSoft,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.primarySoft,
              child: Text(
                user.name.isEmpty ? '?' : user.name.characters.first,
                style: TextStyle(
                  fontSize: 20,
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              user.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              user.role.label,
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
