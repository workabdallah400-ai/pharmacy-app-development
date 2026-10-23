// =============================================================================
//  تقرير ضريبة القيمة المضافة (PDF — A4)
//  يُستخدم للطباعة أو للاحتفاظ به مع الإقرار الضريبي.
// =============================================================================

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/formatters.dart';
import '../../reports/domain/tax_report.dart';
import '../../sales/printing/receipt_pdf.dart' show PharmacyInfo;

final _dateFmt = DateFormat('d MMMM y', 'ar_EG');
final _monthFmt = DateFormat('MMMM y', 'ar_EG');

/// يبني ملف PDF للتقرير الضريبي.
Future<Uint8List> buildTaxReportPdf({
  required PharmacyInfo info,
  required DateTime from,
  required DateTime to,
  required TaxConfigLike config,
  required TaxBreakdown totals,
  required List<TaxMonth> months,
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
  );
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  final doc = pw.Document(title: 'التقرير الضريبي', author: info.name);

  const primary = PdfColor.fromInt(0xFF0D9488);
  const ink = PdfColor.fromInt(0xFF111827);
  const muted = PdfColor.fromInt(0xFF6B7280);
  const line = PdfColor.fromInt(0xFFD1D5DB);

  pw.Widget kv(String k, String v) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(k, style: const pw.TextStyle(fontSize: 9, color: muted)),
      pw.Text(v, style: const pw.TextStyle(fontSize: 10)),
    ],
  );

  pw.Widget cell(
    String text, {
    bool bold = false,
    pw.TextAlign align = pw.TextAlign.center,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 9,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    ),
  );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(14 * PdfPageFormat.mm),
      theme: theme,
      textDirection: pw.TextDirection.rtl,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // ------------------------------ الترويسة
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      info.name,
                      style: const pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: primary,
                      ),
                    ),
                    if (info.address.isNotEmpty)
                      pw.Text(
                        info.address,
                        style: const pw.TextStyle(fontSize: 9, color: muted),
                      ),
                    if (info.phone.isNotEmpty)
                      pw.Text(
                        'هاتف: ${info.phone}',
                        textDirection: pw.TextDirection.ltr,
                        style: const pw.TextStyle(fontSize: 9, color: muted),
                      ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'تقرير ضريبة القيمة المضافة',
                    style: const pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: ink,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'الفترة: ${Fmt.digits(_dateFmt.format(from))} — '
                    '${Fmt.digits(_dateFmt.format(to))}',
                    style: const pw.TextStyle(fontSize: 9, color: muted),
                  ),
                  if (info.taxNumber.isNotEmpty)
                    pw.Text(
                      'رقم التسجيل الضريبي: ${info.taxNumber}',
                      textDirection: pw.TextDirection.ltr,
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                  if (info.commercialRegister.isNotEmpty)
                    pw.Text(
                      'السجل التجاري: ${info.commercialRegister}',
                      textDirection: pw.TextDirection.ltr,
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Container(height: 1.2, color: primary),
          pw.SizedBox(height: 12),

          // ------------------------------ ملخص
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFFF0FDFA),
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: line, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      kv(
                        'الوعاء الضريبي (بدون ضريبة)',
                        Fmt.egp(totals.beforeTaxPiasters),
                      ),
                      pw.SizedBox(height: 4),
                      kv('الضريبة المستحقة', Fmt.egp(totals.taxPiasters)),
                      pw.SizedBox(height: 4),
                      kv(
                        'الإجمالي شامل الضريبة',
                        Fmt.egp(totals.totalWithTaxPiasters),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: line, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      kv(
                        'نسبة الضريبة',
                        '${Fmt.digits(config.ratePercent.toStringAsFixed(2))}%',
                      ),
                      pw.SizedBox(height: 4),
                      kv(
                        'طريقة الحساب',
                        config.inclusive
                            ? 'الأسعار تشمل الضريبة'
                            : 'الضريبة تُضاف على الأسعار',
                      ),
                      pw.SizedBox(height: 4),
                      kv(
                        'صافي المبيعات (بعد المرتجعات)',
                        Fmt.egp(totals.netSalesPiasters),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),

          // ------------------------------ الجدول الشهري
          pw.Text(
            'التفصيل الشهري',
            style: const pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: line, width: 0.5),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FlexColumnWidth(2),
              2: pw.FlexColumnWidth(2),
              3: pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFFF3F4F6),
                ),
                children: [
                  cell('الشهر', bold: true),
                  cell('صافي المبيعات', bold: true),
                  cell('الوعاء الضريبي', bold: true),
                  cell('الضريبة', bold: true),
                ],
              ),
              for (final m in months)
                pw.TableRow(
                  children: [
                    cell(Fmt.digits(_monthFmt.format(m.month))),
                    cell(Fmt.egp(m.breakdown.netSalesPiasters)),
                    cell(Fmt.egp(m.breakdown.beforeTaxPiasters)),
                    cell(Fmt.egp(m.breakdown.taxPiasters)),
                  ],
                ),
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFFF0FDFA),
                ),
                children: [
                  cell('الإجمالي', bold: true),
                  cell(Fmt.egp(totals.netSalesPiasters), bold: true),
                  cell(Fmt.egp(totals.beforeTaxPiasters), bold: true),
                  cell(Fmt.egp(totals.taxPiasters), bold: true),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'ملاحظة: تُحسب الضريبة على صافي المبيعات بعد خصم المرتجعات. '
            'هذا التقرير مساعد إداري وليس بديلًا عن الإقرار الضريبي الرسمي.',
            style: const pw.TextStyle(fontSize: 8, color: muted),
          ),
          pw.Spacer(),

          // ------------------------------ التوقيعات
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _signature('المحاسب / المسؤول المالي'),
              _signature('مدير الصيدلية'),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'طُبع في: ${Fmt.digits(DateFormat('yyyy/MM/dd — hh:mm a', 'ar_EG').format(DateTime.now()))}',
            style: const pw.TextStyle(fontSize: 8, color: muted),
          ),
        ],
      ),
    ),
  );

  return doc.save();
}

pw.Widget _signature(String label) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.center,
  children: [
    pw.Container(
      width: 150,
      height: 0.8,
      color: const PdfColor.fromInt(0xFF9CA3AF),
    ),
    pw.SizedBox(height: 4),
    pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
  ],
);

/// واجهة صغيرة تفصل مولّد الـ PDF عن مزود الإعدادات.
class TaxConfigLike {
  const TaxConfigLike({required this.ratePercent, required this.inclusive});

  final double ratePercent;
  final bool inclusive;
}
