import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/security/pin_hash.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../inventory/presentation/widgets/form_fields.dart'
    show confirmAction;
import '../../../users/application/users_actions.dart';
import '../../../users/application/users_providers.dart';
import '../../../users/domain/user_models.dart';
import '../../../users/presentation/emergency_reset_dialog.dart';

/// إدارة مستخدمي النظام وصلاحياتهم.
class UsersSettingsView extends ConsumerWidget {
  const UsersSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final async = ref.watch(usersProvider);

    return ListView(
      children: [
        SectionCard(
          title: 'المستخدمون والصلاحيات',
          icon: Icons.manage_accounts_outlined,
          subtitle:
              'كل مستخدم له رقم سري من ٤ إلى ٨ أرقام ودور يحدد الشاشات '
              'المسموحة. الأرقام مخزنة كبصمة مشفّرة (SHA-256 بملح عشوائي).',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ModeBanner(auth: auth),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => _openUserDialog(context, ref),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('إضافة مستخدم'),
                  ),
                  const SizedBox(width: 10),
                  if (auth.signedIn) ...[
                    OutlinedButton.icon(
                      onPressed: () => _changeOwnPin(context, ref, auth.user!),
                      icon: const Icon(Icons.password),
                      label: const Text('تغيير رقمي السري'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () => showEmergencyResetManagerDialog(context),
                      icon: const Icon(Icons.lock_reset, size: 18),
                      label: const Text('إعادة تعيين المدير (كود المطور)'),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    tooltip: 'تحديث',
                    onPressed: () =>
                        ref.read(usersRevisionProvider.notifier).bump(),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'تعذّر تحميل المستخدمين: $e',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
                data: (users) => users.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'لا يوجد مستخدمون بعد — سيُطلب إنشاء حساب المدير '
                          'عند بدء التشغيل، ثم يمكنك إضافة حسابات الموظفين هنا.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : Column(
                        children: [for (final u in users) _UserRow(user: u)],
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionCard(
          title: 'ما الذي يتحكم فيه الدور؟',
          icon: Icons.info_outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RoleLine(
                role: UserRole.admin,
                extra: 'بالإضافة إلى إدارة المستخدمين وسجل التدقيق',
              ),
              SizedBox(height: 8),
              _RoleLine(role: UserRole.manager),
              SizedBox(height: 8),
              _RoleLine(role: UserRole.cashier),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openUserDialog(
    BuildContext context,
    WidgetRef ref, [
    User? existing,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDialog(existing: existing),
    );
    if (saved == true && context.mounted) {
      showAppSnack(
        context,
        existing == null ? 'تم إضافة المستخدم' : 'تم تحديث بيانات المستخدم',
        kind: SnackKind.success,
      );
    }
  }

  Future<void> _changeOwnPin(
    BuildContext context,
    WidgetRef ref,
    User user,
  ) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _ChangePinDialog(user: user),
    );
    if (changed == true && context.mounted) {
      showAppSnack(context, 'تم تغيير الرقم السري', kind: SnackKind.success);
    }
  }
}

class _ModeBanner extends StatelessWidget {
  const _ModeBanner({required this.auth});
  final AuthState auth;

  @override
  Widget build(BuildContext context) {
    final (color, icon, text) = switch (auth) {
      AuthState(activeUsers: 0) => (
        AppColors.warning,
        Icons.lock_open,
        'لم يُنشأ حساب مدير بعد — ستظهر شاشة إنشاء الحساب عند بدء التشغيل. '
            'أنشئ حساب المدير أولًا ثم أضف حسابات الموظفين من هنا.',
      ),
      AuthState(user: final u?) => (
        AppColors.success,
        Icons.verified_user_outlined,
        'مسجّل الدخول الآن: ${u.name} — ${u.role.label}. '
            'تسجيل الدخول إلزامي لكل مستخدم نشط.',
      ),
      _ => (
        AppColors.primary,
        Icons.lock_outline,
        'تسجيل الدخول مطلوب — اختر مستخدمك وأدخل الرقم السري من شاشة الدخول.',
      ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5))),
        ],
      ),
    );
  }
}

class _RoleLine extends StatelessWidget {
  const _RoleLine({required this.role, this.extra});
  final UserRole role;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            role.label,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '${role.description}${extra == null ? '' : ' — $extra'}',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _UserRow extends ConsumerWidget {
  const _UserRow({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMe = ref.watch(authProvider).user?.id == user.id;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: user.isActive
                ? AppColors.primarySoft
                : AppColors.borderSoft,
            child: Text(
              user.name.isEmpty ? '?' : user.name.characters.first,
              style: TextStyle(
                color: user.isActive ? AppColors.primary : AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Text(
                        '(أنت)',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        user.role.label,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!user.isActive) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'موقوف',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  [
                    if (user.lastLoginAt != null)
                      'آخر دخول: ${Fmt.date(user.lastLoginAt!.split(' ').first)}',
                    if (user.createdAt != null)
                      'أُضيف: ${Fmt.date(user.createdAt!.split(' ').first)}',
                  ].join(' • '),
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تعديل',
            onPressed: () async {
              final saved = await showDialog<bool>(
                context: context,
                builder: (_) => _UserDialog(existing: user),
              );
              if (saved == true && context.mounted) {
                showAppSnack(
                  context,
                  'تم تحديث بيانات المستخدم',
                  kind: SnackKind.success,
                );
              }
            },
            icon: const Icon(Icons.edit_outlined, size: 19),
          ),
          IconButton(
            tooltip: 'حذف',
            onPressed: () => _delete(context, ref),
            icon: Icon(Icons.delete_outline, size: 19, color: AppColors.danger),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final isMe = ref.read(authProvider).user?.id == user.id;
    final isManager =
        user.role == UserRole.admin || user.role == UserRole.manager;

    // حماية حساب المدير: المدير لا يستطيع حذف نفسه، ولا يُحذف المدير إلا بتصريح المطور
    if (isManager) {
      if (isMe) {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('حماية حساب المدير'),
            content: const Text(
              'لا يمكن للمدير حذف حسابه بنفسه حمايةً للنظام من التوقف أو الإغلاق.\n\n'
              'لحذف أو تغيير حساب المدير (في حال بيع الصيدلية أو تغيير الإدارة)، '
              'يجب استخدام كود تصريح صاحب ومطور البرنامج.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إغلاق'),
              ),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showEmergencyResetManagerDialog(context);
                },
                icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                label: const Text('فتح نافذة تصريح المطور'),
              ),
            ],
          ),
        );
        return;
      } else {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('حذف حساب المدير'),
            content: const Text(
              'حسابات المديرين محمية ولا يمكن حذفها إلا بتصريح من صاحب ومطور البرنامج.\n'
              'هل ترغب في فتح نافذة إدخال كود تصريح المطور لحذف هذا الحساب؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('متابعة بتصريح المطور'),
              ),
            ],
          ),
        );
        if (proceed == true && context.mounted) {
          showEmergencyResetManagerDialog(context);
        }
        return;
      }
    }

    final ok = await confirmAction(
      context,
      title: 'حذف المستخدم',
      message:
          'سيتم حذف «${user.name}» نهائيًا. الحركات السابقة تبقى في سجل '
          'التدقيق باسمه.',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(usersActionsProvider).delete(user.id, name: user.name);
      if (!context.mounted) return;
      showAppSnack(context, 'تم حذف المستخدم', kind: SnackKind.success);
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(context, '$e', kind: SnackKind.error);
    }
  }
}

class _UserDialog extends ConsumerStatefulWidget {
  const _UserDialog({this.existing});
  final User? existing;

  @override
  ConsumerState<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends ConsumerState<_UserDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  final _pin = TextEditingController();
  late UserRole _role = widget.existing?.role ?? UserRole.cashier;
  late bool _active = widget.existing?.isActive ?? true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isNew = widget.existing == null;
    final pin = _pin.text.trim();
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اسم المستخدم مطلوب');
      return;
    }
    if (isNew && !isValidPinFormat(pin)) {
      setState(
        () => _error = 'الرقم السري من $pinMinLength إلى $pinMaxLength أرقام',
      );
      return;
    }
    if (!isNew && pin.isNotEmpty && !isValidPinFormat(pin)) {
      setState(
        () => _error = 'الرقم السري من $pinMinLength إلى $pinMaxLength أرقام',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final actions = ref.read(usersActionsProvider);
      if (isNew) {
        await actions.create(
          name: _name.text,
          pin: pin,
          role: _role.name,
          isActive: _active,
        );
      } else {
        await actions.update(
          widget.existing!.id,
          name: _name.text,
          role: _role.name,
          isActive: _active,
          pin: pin.isEmpty ? null : pin,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.manage_accounts, color: AppColors.primary),
          const SizedBox(width: 10),
          Text(isNew ? 'إضافة مستخدم' : 'تعديل المستخدم'),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'الاسم *',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(
                labelText: 'الدور',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              items: [
                for (final r in UserRole.values)
                  DropdownMenuItem(
                    value: r,
                    child: Text('${r.label} — ${r.description}'),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _role = v ?? _role),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              enabled: !_busy,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(pinMaxLength),
              ],
              decoration: InputDecoration(
                labelText: isNew ? 'الرقم السري *' : 'رقم سري جديد (اختياري)',
                helperText: isNew
                    ? 'من $pinMinLength إلى $pinMaxLength أرقام'
                    : 'اتركه فارغًا للإبقاء على الرقم الحالي',
                prefixIcon: const Icon(Icons.password),
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              value: _active,
              contentPadding: EdgeInsets.zero,
              onChanged: _busy ? null : (v) => setState(() => _active = v),
              title: const Text('الحساب نشط'),
              subtitle: const Text('الموقوف لا يستطيع تسجيل الدخول'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: AppColors.danger, fontSize: 12.5),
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
          icon: const Icon(Icons.save_outlined),
          label: Text(isNew ? 'إضافة' : 'حفظ'),
        ),
      ],
    );
  }
}

class _ChangePinDialog extends ConsumerStatefulWidget {
  const _ChangePinDialog({required this.user});
  final User user;

  @override
  ConsumerState<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends ConsumerState<_ChangePinDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final next = _next.text.trim();
    if (!isValidPinFormat(next)) {
      setState(
        () => _error = 'الرقم الجديد من $pinMinLength إلى $pinMaxLength أرقام',
      );
      return;
    }
    if (next != _confirm.text.trim()) {
      setState(() => _error = 'تأكيد الرقم غير مطابق');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await ref
          .read(usersActionsProvider)
          .changeOwnPin(
            userId: widget.user.id,
            currentPin: _current.text.trim(),
            newPin: next,
          );
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _busy = false;
          _error = 'الرقم السري الحالي غير صحيح';
        });
        return;
      }
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  InputDecoration _dec(String label) =>
      InputDecoration(labelText: label, prefixIcon: const Icon(Icons.password));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('تغيير الرقم السري — ${widget.user.name}'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _current,
              autofocus: true,
              enabled: !_busy,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _dec('الرقم الحالي *'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _next,
              enabled: !_busy,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(pinMaxLength),
              ],
              decoration: _dec('الرقم الجديد *'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              enabled: !_busy,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(pinMaxLength),
              ],
              decoration: _dec('تأكيد الرقم الجديد *'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: AppColors.danger, fontSize: 12.5),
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
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('تغيير'),
        ),
      ],
    );
  }
}
