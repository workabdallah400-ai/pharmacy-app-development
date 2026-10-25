import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../../sales/printing/print_preview_dialog.dart';
import '../../../sales/printing/receipt_pdf.dart' show PharmacyInfo;
import '../../application/report_providers.dart';
import '../../domain/tax_report.dart';
import '../../printing/tax_report_pdf.dart';

final _monthFmt = DateFormat('MMMM y', 'ar_EG');

/// تبويب التقرير الضريبي: الوعاء والضريبة المستحقة + تفصيل شهري.
class TaxTab extends ConsumerWidget {
  const TaxTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(reportRangeProvider);
    final totals = ref.watch(taxBreakdownProvider).value;
    final config = ref.watch(taxConfigProvider).value;
    final months = ref.watch(monthlyTaxProvider).value ?? const <TaxMonth>[];
    final settings =
        ref.watch(settingsProvider).value ?? const <String, String>{};
    final hasData = totals != null && totals.netSalesPiasters > 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KpiTile(
                icon: Icons.receipt_long_outlined,
                color: AppColors.primary,
                label: 'الوعاء الضريبي (بدون ضريبة)',
                value: totals == null
                    ? '...'
                    : Fmt.egp(totals.beforeTaxPiasters),
                hint: 'صافي المبيعات بعد المرتجعات',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.account_balance_outlined,
                color: AppColors.warning,
                label: 'الضريبة المستحقة',
                value: totals == null ? '...' : Fmt.egp(totals.taxPiasters),
                hint: config == null
                    ? null
                    : 'بنسبة ${Fmt.digits(config.ratePercent.toStringAsFixed(2))}%',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.payments_outlined,
                color: AppColors.success,
                label: 'الإجمالي شامل الضريبة',
                value: totals == null
                    ? '...'
                    : Fmt.egp(totals.totalWithTaxPiasters),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KpiTile(
                icon: Icons.percent,
                color: AppColors.info,
                label: 'طريقة الحساب',
                value: config == null
                    ? '—'
                    : (config.inclusive ? 'شامل' : 'غير شامل'),
                hint: config == null
                    ? null
                    : 'النسبة ${Fmt.digits(config.ratePercent.toStringAsFixed(2))}%',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'التفصيل الشهري',
          icon: Icons.calendar_month_outlined,
          subtitle: 'يساعدك على ملء الإقرار الربع سنوي — المبلغ بالجنيه',
          actions: [
            ExportExcelButton(
              onPressed: (hasData && months.isNotEmpty)
                  ? () => exportExcel(
                      context,
                      fileName: 'التقرير_الضريبي',
                      headers: const [
                        'الشهر',
                        'صافي المبيعات',
                        'الوعاء الضريبي',
                        'الضريبة',
                        'الإجمالي شامل الضريبة',
                      ],
                      rows: [
                        for (final m in months)
                          [
                            Fmt.digits(_monthFmt.format(m.month)),
                            XlsxExport.money(m.breakdown.netSalesPiasters),
                            XlsxExport.money(m.breakdown.beforeTaxPiasters),
                            XlsxExport.money(m.breakdown.taxPiasters),
                            XlsxExport.money(m.breakdown.totalWithTaxPiasters),
                          ],
                      ],
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: (hasData && config != null)
                  ? () => showPrintPreviewDialog(
                      context,
                      title: 'التقرير الضريبي',
                      fileName: 'tax_report.pdf',
                      initialFormat: 'a4',
                      build: (_) => buildTaxReportPdf(
                        info: PharmacyInfo.fromSettings(settings),
                        from: period.from,
                        to: period.to,
                        config: TaxConfigLike(
                          ratePercent: config.ratePercent,
                          inclusive: config.inclusive,
                        ),
                        totals: totals,
                        months: months,
                      ),
                    )
                  : null,
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('طباعة / PDF'),
            ),
          ],
          child: months.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'لا توجد مبيعات في هذه الفترة',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                )
              : Column(
                  children: [
                    const _HeaderRow(),
                    for (final m in months.reversed) _MonthRow(m: m),
                    const Divider(),
                    _MonthRow(
                      m: TaxMonth(
                        month: period.from,
                        breakdown: totals ?? TaxBreakdown.empty,
                      ),
                      label: 'الإجمالي',
                      isTotal: true,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'كيف تُحسب؟',
          icon: Icons.help_outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                config?.inclusive != false
                    ? 'أسعار البيع تشمل الضريبة:\n'
                          'الوعاء = صافي المبيعات ÷ (1 + النسبة) — الضريبة = صافي المبيعات − الوعاء.'
                    : 'أسعار البيع لا تشمل الضريبة:\n'
                          'الضريبة = صافي المبيعات × النسبة — الإجمالي = صافي المبيعات + الضريبة.',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'غيّر النسبة أو طريقة الحساب من: الإعدادات ← البيع والطباعة والمخزون.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: const Row(
        children: [
          Expanded(flex: 3, child: Text('الشهر', style: style)),
          Expanded(flex: 2, child: Text('صافي المبيعات', style: style)),
          Expanded(flex: 2, child: Text('الوعاء الضريبي', style: style)),
          Expanded(flex: 2, child: Text('الضريبة', style: style)),
        ],
      ),
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.m, this.label, this.isTotal = false});

  final TaxMonth m;
  final String? label;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12.5,
      fontWeight: isTotal ? FontWeight.w700 : FontWeight.w400,
      color: isTotal ? AppColors.primary : AppColors.textPrimary,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label ?? Fmt.digits(_monthFmt.format(m.month)),
              style: style,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(Fmt.egp(m.breakdown.netSalesPiasters), style: style),
          ),
          Expanded(
            flex: 2,
            child: Text(Fmt.egp(m.breakdown.beforeTaxPiasters), style: style),
          ),
          Expanded(
            flex: 2,
            child: Text(Fmt.egp(m.breakdown.taxPiasters), style: style),
          ),
        ],
      ),
    );
  }
}
