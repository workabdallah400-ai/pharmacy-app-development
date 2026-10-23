import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../application/cart_notifier.dart';
import '../../domain/cart_item.dart';
import '../pos_actions.dart';

/// سطر في سلة الكاشير
class CartItemTile extends ConsumerWidget {
  const CartItemTile({
    super.key,
    required this.item,
    required this.selected,
    required this.index,
  });

  final CartItem item;
  final bool selected;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cartProvider.notifier);
    final p = item.product;
    final hasDiscount = item.discountPiasters > 0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: selected ? AppColors.primarySoft : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.7)
              : AppColors.border,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => notifier.select(item.key),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---------------- السطر الأول: الاسم + حذف ----------------
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        Fmt.number(index + 1),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (p.requiresPrescription)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(start: 6),
                        child: Tooltip(
                          message: 'يُصرف بروشتة',
                          child: Icon(
                            Icons.description_outlined,
                            size: 16,
                            color: AppColors.info,
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'حذف الصنف (Shift+Delete)',
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: const Icon(Icons.delete_outline),
                      color: AppColors.textMuted,
                      hoverColor: AppColors.danger.withValues(alpha: 0.12),
                      onPressed: () {
                        notifier.remove(item.key);
                        focusPosSearch(ref);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // ---------------- السطر الثاني: الوحدة + الكمية + الإجمالي ----------------
                Row(
                  children: [
                    if (p.canSellSubUnit)
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity(
                            horizontal: -3,
                            vertical: -3,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 8),
                          ),
                          textStyle: WidgetStatePropertyAll(
                            TextStyle(fontSize: 12, fontFamily: 'Cairo'),
                          ),
                        ),
                        segments: [
                          ButtonSegment(value: false, label: Text(p.unitName)),
                          ButtonSegment(
                            value: true,
                            label: Text(p.subUnitName!),
                          ),
                        ],
                        selected: {item.bySubUnit},
                        onSelectionChanged: (_) {
                          reportCartResult(
                            context,
                            notifier.toggleUnit(item.key),
                          );
                        },
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          p.unitName,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    const SizedBox(width: 8),
                    QuantityStepper(
                      value: item.quantity,
                      onChanged: (v) => reportCartResult(
                        context,
                        notifier.setQuantity(item.key, v),
                      ),
                    ),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (hasDiscount)
                          Text(
                            Fmt.egp(item.grossPiasters),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        Text(
                          Fmt.egp(item.netPiasters),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // ---------------- السطر الثالث: سعر الوحدة + الخصم ----------------
                Row(
                  children: [
                    Text(
                      '${Fmt.egp(item.unitPricePiasters)} / ${item.unitLabel}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => editItemDiscount(context, ref, item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: hasDiscount
                              ? AppColors.warning.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: hasDiscount
                                ? AppColors.warning.withValues(alpha: 0.5)
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.local_offer_outlined,
                              size: 13,
                              color: hasDiscount
                                  ? AppColors.warning
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              hasDiscount
                                  ? 'خصم ${item.discount.label} (− ${Fmt.egp(item.discountPiasters)})'
                                  : 'خصم (F7)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: hasDiscount
                                    ? AppColors.warning
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// عداد الكمية: [+] [حقل قابل للكتابة] [−]
class QuantityStepper extends StatefulWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends State<QuantityStepper> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.value}',
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(QuantityStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final v = Fmt.parseInt(_controller.text);
    if (v != null && v != widget.value) widget.onChanged(v);
    // إن رُفضت القيمة (تجاوز الرصيد) نعيد عرض القيمة الحالية
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.text != '${widget.value}') {
        _controller.text = '${widget.value}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: Icons.add,
            onTap: () => widget.onChanged(widget.value + 1),
          ),
          SizedBox(
            width: 44,
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩]')),
              ],
              decoration: const InputDecoration(
                filled: false,
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 7),
              ),
              onSubmitted: (_) => _commit(),
            ),
          ),
          _StepButton(
            icon: widget.value <= 1 ? Icons.delete_outline : Icons.remove,
            danger: widget.value <= 1,
            onTap: () => widget.onChanged(widget.value - 1),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 30,
        height: 30,
        child: Icon(
          icon,
          size: 16,
          color: danger ? AppColors.danger : AppColors.textPrimary,
        ),
      ),
    );
  }
}
