import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../application/users_providers.dart';
import '../domain/user_models.dart';

/// بوابة الدخول: تعرض شاشة القفل فقط عند تفعيل «إلزام الدخول» ووجود
/// مستخدمين نشطين. غير ذلك تمرر التطبيق مباشرة (الوضع المفتوح).
class LoginGate extends ConsumerWidget {
  const LoginGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth.loading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('جارِ تجهيز النظام...'),
            ],
          ),
        ),
      );
    }
    if (auth.error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'تعذّر تجهيز الدخول:\n${auth.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
        ),
      );
    }
    if (auth.loginRequired && auth.user == null) {
      return const _LockScreen();
    }
    return child;
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen();

  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  User? _selected;

  Future<void> _pickPin(User user) async {
    setState(() => _selected = user);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PinDialog(user: user),
    );
    if (mounted) setState(() => _selected = null);
    if (ok == true && mounted) {
      // البوابة ستُخفى تلقائيًا بعد تغيّر حالة الدخول
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.secondary],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.local_pharmacy,
                  size: 38,
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'صيدليتي',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'اختر حسابك ثم أدخل الرقم السري',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 28),
              users.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
                error: (e, _) => Text(
                  'تعذّر تحميل المستخدمين: $e',
                  style: const TextStyle(color: AppColors.danger),
                ),
                data: (all) {
                  final active = [
                    for (final u in all)
                      if (u.isActive) u,
                  ];
                  if (active.isEmpty) {
                    return const Text(
                      'لا يوجد مستخدمون نشطون — أعد تشغيل البرنامج أو '
                      'استعد نسخة احتياطية.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.warning),
                    );
                  }
                  return Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final u in active)
                        _UserCard(
                          user: u,
                          selected: _selected?.id == u.id,
                          onTap: () => _pickPin(u),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 32),
              const Text(
                'البرنامج يعمل دون إنترنت • البيانات محفوظة محليًا',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 160,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderSoft,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppColors.primarySoft,
              child: Text(
                user.name.isEmpty ? '?' : user.name.characters.first,
                style: const TextStyle(
                  fontSize: 22,
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              user.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              user.role.label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinDialog extends ConsumerStatefulWidget {
  const _PinDialog({required this.user});
  final User user;

  @override
  ConsumerState<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends ConsumerState<_PinDialog> {
  final _pin = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _pin.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
        .signIn(userId: widget.user.id, pin: pin);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
        _pin.clear();
      });
      _focus.requestFocus();
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.lock_outline, color: AppColors.primary),
          const SizedBox(width: 10),
          Flexible(child: Text('أهلاً ${widget.user.name}')),
        ],
      ),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _pin,
              focusNode: _focus,
              enabled: !_busy,
              obscureText: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, letterSpacing: 6),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(8),
              ],
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'الرقم السري',
                prefixIcon: Icon(Icons.password),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _submit,
          icon: const Icon(Icons.login),
          label: const Text('دخول'),
        ),
      ],
    );
  }
}
