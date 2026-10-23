import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/db_models.dart';
import '../../../../core/database/sales_dao.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/sales_providers.dart';

/// شريط البحث والفلاتر
class SalesToolbar extends ConsumerStatefulWidget {
  const SalesToolbar({super.key});

  @override
  ConsumerState<SalesToolbar> createState() => _SalesToolbarState();
}

class _SalesToolbarState extends ConsumerState<SalesToolbar> {
  final _search = TextEditingController();
  Timer? _debounce;
  static final _dayFmt = DateFormat('d MMM y', 'ar_EG');

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) ref.read(salesQueryProvider.notifier).setSearch(v);
    });
  }

  /// Enter: إن كان النص رقم فاتورة/مرتجع (أو باركود إيصال) نفتح الفاتورة مباشرة
  Future<void> _onSubmitted(String v) async {
    final q = v.trim();
    if (q.isEmpty) return;
    _debounce?.cancel();
    ref.read(salesQueryProvider.notifier).setSearch(q);
    final id = await ref
        .read(databaseHelperProvider)
        .findSaleIdByDocumentNumber(q);
    if (!mounted) return;
    if (id != null) {
      ref.read(selectedSaleIdProvider.notifier).select(id);
      _search.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _search.text.length,
      );
      showAppSnack(context, 'تم فتح الفاتورة', kind: SnackKind.success);
    }
    ref.read(salesSearchFocusProvider).requestFocus();
  }

  Future<void> _pickRange(SalesQuery q) async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: DateTimeRange(start: q.from, end: q.to),
      helpText: 'اختر فترة الفواتير',
      saveText: 'تطبيق',
    );
    if (range != null) ref.read(salesQueryProvider.notifier).setRange(range);
  }

  String _rangeLabel(SalesQuery q) {
    final a = Fmt.digits(_dayFmt.format(q.from));
    if (DateUtils.isSameDay(q.from, q.to)) return a;
    return '$a ← ${Fmt.digits(_dayFmt.format(q.to))}';
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(salesQueryProvider);
    final notifier = ref.read(salesQueryProvider.notifier);
    final focus = ref.watch(salesSearchFocusProvider);

    ref.listen(salesQueryProvider.select((s) => s.search), (_, next) {
      if (next.isEmpty && _search.text.isNotEmpty) _search.clear();
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                focusNode: focus,
                decoration: InputDecoration(
                  hintText:
                      'رقم الفاتورة أو المرتجع، اسم العميل، أو صنف — امسح باركود الإيصال  (Ctrl+F)',
                  prefixIcon: const Icon(
                    Icons.qr_code_scanner,
                    color: AppColors.primary,
                  ),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _onChanged('');
                          },
                        ),
                ),
                onChanged: _onChanged,
                onSubmitted: _onSubmitted,
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<PaymentMethod?>(
                key: ValueKey('pm-${q.method}'),
                initialValue: q.method,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.payments_outlined, size: 20),
                ),
                items: [
                  const DropdownMenuItem<PaymentMethod?>(
                    value: null,
                    child: Text('كل طرق الدفع'),
                  ),
                  for (final m in PaymentMethod.values)
                    DropdownMenuItem<PaymentMethod?>(
                      value: m,
                      child: Text(m.label),
                    ),
                ],
                onChanged: notifier.setMethod,
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 180,
              child: DropdownButtonFormField<SaleStatusFilter>(
                key: ValueKey('st-${q.status}'),
                initialValue: q.status,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.filter_list, size: 20),
                ),
                items: [
                  for (final s in SaleStatusFilter.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (s) {
                  if (s != null) notifier.setStatus(s);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final p in DatePreset.values.where(
                      (p) => p != DatePreset.custom,
                    ))
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          showCheckmark: false,
                          label: Text(p.label),
                          selected: q.preset == p,
                          labelStyle: TextStyle(
                            color: q.preset == p
                                ? AppColors.primary
                                : AppColors.textPrimary,
                            fontWeight: q.preset == p
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          side: BorderSide(
                            color: q.preset == p
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                          onSelected: (_) => notifier.setPreset(p),
                        ),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.date_range, size: 18),
                      label: Text(
                        q.preset == DatePreset.custom
                            ? _rangeLabel(q)
                            : 'فترة مخصصة...',
                      ),
                      side: BorderSide(
                        color: q.preset == DatePreset.custom
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                      onPressed: () => _pickRange(q),
                    ),
                    if (q.hasExtraFilters) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: notifier.clearExtraFilters,
                        icon: const Icon(
                          Icons.filter_alt_off_outlined,
                          size: 18,
                        ),
                        label: const Text('مسح الفلاتر'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Icon(
              Icons.calendar_month_outlined,
              size: 18,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              RegExp(r'^(INV|RET)-', caseSensitive: false).hasMatch(q.search)
                  ? 'بحث برقم مستند — كل التواريخ'
                  : _rangeLabel(q),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
