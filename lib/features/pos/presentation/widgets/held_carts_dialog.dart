import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/cart_notifier.dart';
import '../../application/pos_providers.dart';
import '../../domain/cart_hold.dart';

/// حوار تعليق السلة الحالية باسم يميّزها (عميل / رقم دور).
Future<bool> showHoldCartDialog(BuildContext context, WidgetRef ref) async {
  final cart = ref.read(cartProvider);
  if (cart.isEmpty) {
    showAppSnack(
      context,
      'السلة فارغة — لا يوجد ما يُعلَّق',
      kind: SnackKind.warning,
    );
    return false;
  }
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const _HoldCartDialog(),
  );
  return result == true;
}

/// قائمة الفواتير المعلّقة: استكمال أو حذف.
Future<void> showHeldCartsDialog(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _HeldCartsDialog(),
  );
}

// =============================================================================
//  تعليق السلة
// =============================================================================

class _HoldCartDialog extends ConsumerStatefulWidget {
  const _HoldCartDialog();

  @override
  ConsumerState<_HoldCartDialog> createState() => _HoldCartDialogState();
}

class _HoldCartDialogState extends ConsumerState<_HoldCartDialog> {
  final _label = TextEditingController();
  final _customer = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // اسم افتراضي واضح يسهّل التمييز في القائمة
    final cart = ref.read(cartProvider);
    _label.text = 'فاتورة ${Fmt.number(cart.linesCount)} صنف';
  }

  @override
  void dispose() {
    _label.dispose();
    _customer.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(cartProvider.notifier)
          .holdCart(label: _label.text, customerName: _customer.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showAppSnack(
        context,
        'تم تعليق الفاتورة — يمكنك استكمالها من زر «المعلّقة»',
        kind: SnackKind.success,
      );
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
    final cart = ref.watch(cartProvider);
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.pause_circle_outline, color: AppColors.primary),
          SizedBox(width: 10),
          Text('تعليق الفاتورة الحالية'),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${Fmt.number(cart.linesCount)} صنف • '
              '${Fmt.egp(cart.totalPiasters)}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _label,
              autofocus: true,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'اسم التعليق *',
                hintText: 'مثال: فاتورة أحمد / طلب بالهاتف',
                prefixIcon: Icon(Icons.label_outline),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _customer,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'اسم العميل (اختياري)',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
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
          icon: const Icon(Icons.pause),
          label: const Text('تعليق'),
        ),
      ],
    );
  }
}

// =============================================================================
//  قائمة الفواتير المعلّقة
// =============================================================================

class _HeldCartsDialog extends ConsumerWidget {
  const _HeldCartsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(heldCartsProvider);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: const Row(
        children: [
          Icon(Icons.pause_circle_outline, color: AppColors.primary),
          SizedBox(width: 10),
          Text('الفواتير المعلّقة'),
        ],
      ),
      content: SizedBox(
        width: 640,
        height: 420,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Text(
              'تعذّر تحميل الفواتير المعلّقة: $e',
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
          data: (carts) => carts.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد فواتير معلّقة — استخدم زر «تعليق» لحفظ سلة '
                    'واستكمالها لاحقًا',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                )
              : ListView.separated(
                  itemCount: carts.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColors.borderSoft),
                  itemBuilder: (_, i) => _HeldCartTile(cart: carts[i]),
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق (Esc)'),
        ),
      ],
    );
  }
}

class _HeldCartTile extends ConsumerWidget {
  const _HeldCartTile({required this.cart});
  final HeldCart cart;

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final current = ref.read(cartProvider);
    if (!current.isEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('استبدال السلة الحالية؟'),
          content: Text(
            'السلة الحالية بها ${Fmt.number(current.linesCount)} صنف. '
            'استكمال «${cart.label}» سيستبدلها — احفظ الحالية بالتعليق أولًا '
            'إن كنت تحتاجها.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('استبدال'),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }

    final List<String> notices;
    try {
      notices = await ref.read(cartProvider.notifier).resumeHeldCart(cart);
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(
        context,
        'تعذّر استكمال الفاتورة: $e',
        kind: SnackKind.error,
      );
      return;
    }
    if (!context.mounted) return;
    Navigator.of(context).pop();
    if (notices.isEmpty) {
      showAppSnack(
        context,
        'تم استكمال «${cart.label}»',
        kind: SnackKind.success,
      );
    } else {
      showAppSnack(
        context,
        'تم استكمال «${cart.label}» — ${notices.join(' • ')}',
        kind: SnackKind.warning,
      );
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الفاتورة المعلّقة'),
        content: Text('سيتم حذف «${cart.label}» نهائيًا.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await ref.read(databaseHelperProvider).deleteHeldCart(cart.id);
    if (!context.mounted) return;
    ref.read(heldCartsRevisionProvider.notifier).bump();
    showAppSnack(context, 'تم حذف الفاتورة المعلّقة', kind: SnackKind.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        cart.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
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
                        '${Fmt.number(cart.itemCount)} صنف',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (cart.customerName != null) cart.customerName!,
                    Fmt.egp(cart.totalPiasters),
                    Fmt.date(cart.createdAt),
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'حذف',
            onPressed: () => _delete(context, ref),
            icon: const Icon(
              Icons.delete_outline,
              size: 18,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(width: 4),
          FilledButton.icon(
            onPressed: () => _restore(context, ref),
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('استكمال'),
          ),
        ],
      ),
    );
  }
}
