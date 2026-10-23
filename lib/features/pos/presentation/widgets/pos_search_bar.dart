import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/cart_notifier.dart';
import '../../application/pos_providers.dart';
import '../../domain/pos_product.dart';

/// حقل البحث السريع + استقبال قارئ الباركود
///
/// قارئ الباركود يعمل كلوحة مفاتيح: يكتب الرقم بسرعة ثم يضغط Enter.
/// عند Enter:
///   1) نبحث عن تطابق تام للباركود ← إضافة مباشرة للسلة
///   2) وإلا إن كانت نتيجة البحث صنفاً واحداً ← إضافته
///   3) وإلا نُبقي النتائج معروضة ليختار الكاشير
class PosSearchBar extends ConsumerStatefulWidget {
  const PosSearchBar({super.key});

  @override
  ConsumerState<PosSearchBar> createState() => _PosSearchBarState();
}

class _PosSearchBarState extends ConsumerState<PosSearchBar> {
  late final TextEditingController _controller = ref.read(
    posSearchControllerProvider,
  );
  Timer? _debounce;
  bool _subUnitMode = false; // الإضافة بالشريط افتراضياً عند مسح الباركود

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onControllerChanged); // المتحكم مملوك للمزود
    super.dispose();
  }

  /// تحديث زر المسح عند تغيّر النص (حتى لو تم المسح من اختصار Esc)
  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      // نقرأ النص الحالي وقت التنفيذ (قد يكون مُسح في الأثناء)
      if (mounted) {
        ref.read(posSearchQueryProvider.notifier).set(_controller.text);
      }
    });
  }

  void _clear() {
    _debounce?.cancel();
    _controller.clear();
    ref.read(posSearchQueryProvider.notifier).clear();
    ref.read(posSearchFocusProvider).requestFocus();
  }

  Future<void> _onSubmitted(String text) async {
    final query = text.trim();
    final focus = ref.read(posSearchFocusProvider);
    if (query.isEmpty) {
      focus.requestFocus();
      return;
    }

    _debounce?.cancel();
    final db = ref.read(databaseHelperProvider);

    // 1) تطابق تام للباركود
    PosProduct? product;
    final row = await db.findByBarcode(query);
    if (!mounted) return;
    if (row != null) {
      product = PosProduct.fromRow(row);
    } else {
      // 2) نتيجة بحث وحيدة
      ref.read(posSearchQueryProvider.notifier).set(query);
      final results = await ref.read(posSearchResultsProvider.future);
      if (!mounted) return;
      if (results.length == 1) {
        product = results.first;
      } else if (results.isEmpty) {
        showAppSnack(
          context,
          'لا يوجد صنف مطابق لـ "$query"',
          kind: SnackKind.error,
        );
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
        focus.requestFocus();
        return;
      } else {
        showAppSnack(
          context,
          'يوجد ${Fmt.number(results.length)} صنف مطابق — اختر من القائمة',
          kind: SnackKind.info,
        );
        focus.requestFocus();
        return;
      }
    }

    if (!mounted) return;
    final error = ref
        .read(cartProvider.notifier)
        .addProduct(product, bySubUnit: _subUnitMode);
    if (error != null) {
      showAppSnack(context, error, kind: SnackKind.warning);
    }
    _clear();
  }

  @override
  Widget build(BuildContext context) {
    final focus = ref.watch(posSearchFocusProvider);

    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: focus,
            autofocus: true,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText:
                  'ابحث بالاسم التجاري أو المادة الفعالة أو امسح الباركود...  (F6)',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 18,
              ),
              prefixIcon: const Icon(
                Icons.qr_code_scanner,
                color: AppColors.primary,
              ),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح (Esc)',
                      icon: const Icon(Icons.close),
                      onPressed: _clear,
                    ),
            ),
            onChanged: _onChanged,
            onSubmitted: _onSubmitted,
            onTapOutside: (_) {}, // لا نفقد التركيز عند النقر على بطاقة صنف
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: 'وحدة الإضافة الافتراضية عند مسح الباركود',
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.comfortable,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              ),
            ),
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.inventory_2_outlined),
                label: Text('علبة'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.view_agenda_outlined),
                label: Text('شريط'),
              ),
            ],
            selected: {_subUnitMode},
            onSelectionChanged: (s) {
              setState(() => _subUnitMode = s.first);
              focus.requestFocus();
            },
          ),
        ),
      ],
    );
  }
}
