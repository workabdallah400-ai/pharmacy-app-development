import 'package:flutter/material.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/sales_models.dart';

extension PaymentMethodUi on PaymentMethod {
  IconData get icon => switch (this) {
    PaymentMethod.cash => Icons.payments_outlined,
    PaymentMethod.card => Icons.credit_card,
    PaymentMethod.wallet => Icons.account_balance_wallet_outlined,
  };

  Color get color => switch (this) {
    PaymentMethod.cash => AppColors.success,
    PaymentMethod.card => AppColors.info,
    PaymentMethod.wallet => const Color(0xFFA78BFA),
  };

  /// اسم مختصر للجداول
  String get shortLabel => switch (this) {
    PaymentMethod.cash => 'نقدي',
    PaymentMethod.card => 'بطاقة',
    PaymentMethod.wallet => 'محفظة',
  };
}

class PaymentBadge extends StatelessWidget {
  const PaymentBadge(this.method, {super.key});
  final PaymentMethod method;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(method.icon, size: 15, color: method.color),
        const SizedBox(width: 5),
        Text(
          method.shortLabel,
          style: TextStyle(
            fontSize: 12.5,
            color: method.color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class SaleStateBadge extends StatelessWidget {
  const SaleStateBadge(this.state, {super.key});
  final SaleState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: state.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        state.label,
        style: TextStyle(
          fontSize: 11.5,
          color: state.color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// نص رقم مستند (INV-/RET-) — دائماً LTR حتى لا يُعاد ترتيب أجزائه
class DocNumber extends StatelessWidget {
  const DocNumber(this.number, {super.key, this.style});
  final String number;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    number,
    textDirection: TextDirection.ltr,
    style:
        style ??
        const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.3),
  );
}
