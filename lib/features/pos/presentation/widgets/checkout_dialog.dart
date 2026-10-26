import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../customers/application/customer_providers.dart';
import '../../../customers/domain/customer_models.dart';
import '../../../users/application/users_providers.dart';
import '../../../users/domain/user_models.dart';
import '../../application/cart_notifier.dart';
import '../../domain/cart_item.dart';

/// حوار الدفع وإتمام البيع — يُرجع الفاتورة المكتملة أو null عند الإلغاء
Future<CompletedSale?> showCheckoutDialog(BuildContext context) {
  return showDialog<CompletedSale>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _CheckoutDialog(),
  );
}

class _CheckoutDialog extends ConsumerStatefulWidget {
  const _CheckoutDialog();

  @override
  ConsumerState<_CheckoutDialog> createState() => _CheckoutDialogState();
}

/// خيارات الدفع في شاشة الكاشير — «آجل» يُخزَّن كفاتورة على حساب العميل.
enum _PayKind { cash, card, wallet, credit }

class _CheckoutDialogState extends ConsumerState<_CheckoutDialog> {
  final _paidController = TextEditingController();
  final _customerController = TextEditingController();
  final _rootFocus = FocusNode(debugLabel: 'checkout-root');
  final _paidFocus = FocusNode(debugLabel: 'checkout-paid');
  _PayKind _kind = _PayKind.cash;
  int? _customerId;
  bool _rxConfirmed = false;
  bool _busy = false;
  String? _error;

  PaymentMethod get _method => switch (_kind) {
    _PayKind.card => PaymentMethod.card,
    _PayKind.wallet => PaymentMethod.wallet,
    _ => PaymentMethod.cash,
  };

  bool get _onCredit => _kind == _PayKind.credit;

  @override
  void initState() {
    super.initState();
    _paidController.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _paidController.dispose();
    _customerController.dispose();
    _rootFocus.dispose();
    _paidFocus.dispose();
    super.dispose();
  }

  void _setMethod(_PayKind kind) {
    setState(() {
      _kind = kind;
      _error = null;
    });
    // نقل التركيز: حقل المبلغ للنقدي — وجذر الحوار لغيره (ليعمل Enter / Esc)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (kind == _PayKind.cash ? _paidFocus : _rootFocus).requestFocus();
    });
  }

  /// المبلغ المدفوع: إن ترك الحقل فارغاً نعتبره "المبلغ بالضبط"
  int _paid(int total) {
    if (_onCredit) return 0;
    if (_method != PaymentMethod.cash) return total;
    final text = _paidController.text.trim();
    return text.isEmpty ? total : Fmt.parseEgp(text);
  }

  /// اقتراحات نقدية سريعة: المبلغ بالضبط + أقرب فئات العملة المصرية
  List<int> _quickCash(int total) {
    final values = <int>{total};
    for (final step in const [500, 1000, 2000, 5000, 10000, 20000]) {
      final rounded = ((total + step - 1) ~/ step) * step;
      if (rounded > total) values.add(rounded);
    }
    final sorted = values.toList()..sort();
    return sorted.take(6).toList();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final cart = ref.read(cartProvider);
    final total = cart.totalPiasters;
    final paid = _paid(total);

    if (cart.isEmpty) return;
    if (!_onCredit && _method == PaymentMethod.cash && paid < total) {
      setState(() => _error = 'المبلغ المدفوع أقل من الإجمالي المستحق');
      return;
    }
    if (_onCredit && _customerId == null) {
      setState(() => _error = 'اختر العميل المسجَّل للبيع الآجل');
      return;
    }
    if (cart.requiresPrescription && !_rxConfirmed) {
      setState(
        () => _error =
            'الفاتورة تحتوي أصنافاً تُصرف بروشتة — يرجى تأكيد الاطلاع على الروشتة',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final sale = await ref
          .read(cartProvider.notifier)
          .checkout(
            paymentMethod: _method,
            paidPiasters: _onCredit ? 0 : paid,
            customerName: _customerController.text,
            customerId: _customerId,
            onCredit: _onCredit,
          );
      if (mounted) Navigator.of(context).pop(sale);
    } on InsufficientStockException catch (e) {
      // الرصيد تغيّر — نحدّث بيانات الشاشة ليرى الكاشير الأرصدة الحقيقية
      ref.read(stockRevisionProvider.notifier).bump();
      if (mounted) {
        setState(() => _error = '$e — عدّل الكمية في السلة ثم أعد المحاولة');
      }
    } on CheckoutException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ الفاتورة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final total = cart.totalPiasters;
    final paid = _paid(total);
    final change = paid - total;
    final insufficient =
        !_onCredit && _method == PaymentMethod.cash && paid < total;
    final canCredit = ref.watch(authProvider).can(AppPermission.credit);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): _confirm,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _confirm,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_busy) Navigator.of(context).pop();
        },
      },
      child: Focus(
        focusNode: _rootFocus,
        child: AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.payments_outlined, color: AppColors.primary),
              SizedBox(width: 10),
              Text('إتمام البيع والدفع'),
            ],
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TotalCard(cart: cart),
                  const SizedBox(height: 18),

                  // ---------------- طريقة الدفع ----------------
                  const _Label('طريقة الدفع'),
                  SegmentedButton<_PayKind>(
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(
                        value: _PayKind.cash,
                        icon: Icon(Icons.payments_outlined),
                        label: Text('نقدي'),
                      ),
                      const ButtonSegment(
                        value: _PayKind.card,
                        icon: Icon(Icons.credit_card),
                        label: Text('بطاقة'),
                      ),
                      const ButtonSegment(
                        value: _PayKind.wallet,
                        icon: Icon(Icons.account_balance_wallet_outlined),
                        label: Text('محفظة'),
                      ),
                      if (canCredit)
                        const ButtonSegment(
                          value: _PayKind.credit,
                          icon: Icon(Icons.request_quote_outlined),
                          label: Text('آجل'),
                        ),
                    ],
                    selected: {_kind},
                    onSelectionChanged: _busy
                        ? null
                        : (s) => _setMethod(s.first),
                  ),
                  const SizedBox(height: 18),

                  // ---------------- المبلغ المدفوع (نقدي) ----------------
                  if (_kind == _PayKind.cash) ...[
                    const _Label('المبلغ المدفوع من العميل'),
                    TextField(
                      controller: _paidController,
                      focusNode: _paidFocus,
                      autofocus: true,
                      enabled: !_busy,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9.٠-٩٫]'),
                        ),
                      ],
                      decoration: InputDecoration(
                        hintText: Fmt.egp(total, withSymbol: false),
                        suffixText: 'ج.م',
                        helperText: 'اتركه فارغاً إذا دفع العميل المبلغ بالضبط',
                      ),
                      onSubmitted: (_) => _confirm(),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final v in _quickCash(total))
                          ActionChip(
                            avatar: v == total
                                ? const Icon(Icons.check, size: 16)
                                : null,
                            label: Text(v == total ? 'بالضبط' : Fmt.egp(v)),
                            onPressed: _busy
                                ? null
                                : () => _paidController.text = v == total
                                      ? ''
                                      : Fmt.editableAmount(v),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _ChangeCard(change: change, insufficient: insufficient),
                    const SizedBox(height: 18),
                  ] else if (_onCredit) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        'سيُضاف ${Fmt.egp(total)} إلى حساب العميل الآجل — '
                        'لا يُحصَّل أي مبلغ الآن.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _CustomerCreditPicker(
                      selectedId: _customerId,
                      enabled: !_busy,
                      onChanged: (v) => setState(() {
                        _customerId = v;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 14),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.info.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.info.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        'سيتم تحصيل ${Fmt.egp(total)} عبر ${_method.label}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // ---------------- بيانات اختيارية ----------------
                  if (!_onCredit)
                    TextField(
                      controller: _customerController,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'اسم العميل (اختياري)',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),

                  if (cart.requiresPrescription) ...[
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: CheckboxListTile(
                        value: _rxConfirmed,
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _rxConfirmed = v ?? false;
                                _error = null;
                              }),
                        activeColor: AppColors.warning,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'تم الاطلاع على الروشتة الطبية',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'الفاتورة تحتوي أصنافاً لا تُصرف إلا بروشتة',
                        ),
                      ),
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppColors.danger,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: AppColors.danger),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('رجوع (Esc)'),
            ),
            FilledButton.icon(
              onPressed: _busy || insufficient ? null : _confirm,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.onPrimary,
                      ),
                    )
                  : const Icon(Icons.check_circle),
              label: Text(_busy ? 'جارِ الحفظ...' : 'تأكيد الدفع (Enter)'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.cart});
  final CartState cart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.18),
            AppColors.secondary.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          const Text(
            'الإجمالي المستحق',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            Fmt.egp(cart.totalPiasters),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${Fmt.number(cart.linesCount)} صنف'
            '${cart.totalDiscountPiasters > 0 ? ' • وفّر العميل ${Fmt.egp(cart.totalDiscountPiasters)}' : ''}',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangeCard extends StatelessWidget {
  const _ChangeCard({required this.change, required this.insufficient});
  final int change;
  final bool insufficient;

  @override
  Widget build(BuildContext context) {
    final color = insufficient ? AppColors.danger : AppColors.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            insufficient ? Icons.money_off : Icons.change_circle_outlined,
            color: color,
          ),
          const SizedBox(width: 10),
          Text(
            insufficient ? 'المبلغ غير كافٍ — المتبقي' : 'الباقي للعميل',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Text(
            Fmt.egp(change.abs()),
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
//  اختيار العميل للبيع الآجل
// =============================================================================

class _CustomerCreditPicker extends ConsumerWidget {
  const _CustomerCreditPicker({
    required this.selectedId,
    required this.enabled,
    required this.onChanged,
  });

  final int? selectedId;
  final bool enabled;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(activeCustomersProvider);
    return async.when(
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text(
        'تعذّر تحميل العملاء: $e',
        style: const TextStyle(color: AppColors.danger, fontSize: 12),
      ),
      data: (customers) {
        Customer? selected;
        for (final c in customers) {
          if (c.id == selectedId) selected = c;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<int?>(
              key: ValueKey('credit-customer-${customers.length}'),
              initialValue: selected?.id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'العميل *',
                prefixIcon: Icon(Icons.person_search_outlined),
              ),
              items: [
                for (final c in customers)
                  DropdownMenuItem<int?>(
                    value: c.id,
                    child: Text(
                      c.hasDebt
                          ? '${c.name} — عليه ${Fmt.egp(c.balancePiasters)}'
                          : c.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: enabled ? onChanged : null,
              validator: (_) => selectedId == null ? 'اختر العميل' : null,
            ),
            if (selected != null) ...[
              const SizedBox(height: 8),
              Text(
                selected.availableCreditPiasters == null
                    ? 'المديونية الحالية ${Fmt.egp(selected.balancePiasters)} • بلا حد ائتمان'
                    : 'المديونية ${Fmt.egp(selected.balancePiasters)} • '
                          'المتاح ${Fmt.egp(selected.availableCreditPiasters! < 0 ? 0 : selected.availableCreditPiasters!)}',
                style: TextStyle(
                  fontSize: 11.5,
                  color:
                      selected.availableCreditPiasters != null &&
                          selected.availableCreditPiasters! <= 0
                      ? AppColors.danger
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
