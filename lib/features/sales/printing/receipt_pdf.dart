import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/database/db_models.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/database/shifts_dao.dart';
import '../../shifts/domain/shift_models.dart';
import '../domain/sales_models.dart';

/// بيانات الصيدلية المطبوعة على الإيصال (من جدول settings)
class PharmacyInfo {
  const PharmacyInfo({
    required this.name,
    this.address = '',
    this.phone = '',
    this.footer = '',
    this.taxNumber = '',
    this.commercialRegister = '',
    this.returnWindowDays = 14,
  });

  factory PharmacyInfo.fromSettings(Map<String, String> s) {
    final name = s['pharmacy_name']?.trim() ?? '';
    return PharmacyInfo(
      name: name.isEmpty ? 'صيدليتي' : name,
      address: s['pharmacy_address']?.trim() ?? '',
      phone: s['pharmacy_phone']?.trim() ?? '',
      footer: s['invoice_footer']?.trim() ?? '',
      taxNumber: s['tax_number']?.trim() ?? '',
      commercialRegister: s['commercial_register']?.trim() ?? '',
      returnWindowDays: int.tryParse(s['return_window_days'] ?? '') ?? 14,
    );
  }

  final String name;
  final String address;
  final String phone;
  final String footer;

  /// رقم التسجيل الضريبي والسجل التجاري (اختياريان)
  final String taxNumber;
  final String commercialRegister;
  final int returnWindowDays;
}

typedef _Sizes = ({double base, double small, double title});

/// توليد الإيصالات PDF بالعربية (RTL) — خط Cairo مُضمَّن من assets
abstract final class ReceiptPdf {
  static pw.ThemeData? _theme;
  static final DateFormat _dateFmt = DateFormat(
    'yyyy/MM/dd — hh:mm a',
    'ar_EG',
  );

  static Future<pw.ThemeData> _loadTheme() async {
    final cached = _theme;
    if (cached != null) return cached;
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
    );
    return _theme = pw.ThemeData.withFont(base: regular, bold: bold);
  }

  static bool _isRoll(PdfPageFormat f) => f.height == double.infinity;

  static _Sizes _sizes(PdfPageFormat f) {
    if (f.width < 65 * PdfPageFormat.mm) {
      return (base: 7.5, small: 6.5, title: 11.0);
    }
    if (f.width < 100 * PdfPageFormat.mm) {
      return (base: 8.5, small: 7.0, title: 13.0);
    }
    return (base: 10.0, small: 8.5, title: 16.0);
  }

  // ===========================================================================
  //  فاتورة البيع
  // ===========================================================================

  static Future<Uint8List> sale(
    SaleDetails sale,
    PharmacyInfo info, {
    required PdfPageFormat format,
    bool duplicate = false,
  }) async {
    final theme = await _loadTheme();
    final s = _sizes(format);
    final doc = pw.Document(title: sale.invoiceNumber, author: info.name);

    doc.addPage(
      _page(format, theme, [
        ..._header(info, s),
        _title(duplicate ? 'فاتورة مبيعات — نسخة مكررة' : 'فاتورة مبيعات', s),
        _kv('رقم الفاتورة', sale.invoiceNumber, s, ltrValue: true),
        _kv('التاريخ', Fmt.digits(_dateFmt.format(sale.createdAt)), s),
        _kv('طريقة الدفع', sale.paymentMethod.label, s),
        if (sale.customerName != null) _kv('العميل', sale.customerName!, s),
        _divider(),
        _itemsHeader(s),
        for (final l in sale.receiptLines)
          _itemRow(
            name: l.productName,
            qty: l.quantityLabel,
            amount: Fmt.egp(l.netPiasters),
            note: l.discountPiasters > 0
                ? 'خصم ${Fmt.egp(l.discountPiasters)}'
                : null,
            s: s,
          ),
        _divider(),
        _kv('الإجمالي قبل الخصم', Fmt.egp(sale.subtotalPiasters), s),
        if (sale.itemsDiscountPiasters > 0)
          _kv('خصم الأصناف', '− ${Fmt.egp(sale.itemsDiscountPiasters)}', s),
        if (sale.invoiceDiscountPiasters > 0)
          _kv('خصم الفاتورة', '− ${Fmt.egp(sale.invoiceDiscountPiasters)}', s),
        _kv('الإجمالي', Fmt.egp(sale.totalPiasters), s, bold: true, scale: 1.3),
        if (sale.paymentMethod == PaymentMethod.cash) ...[
          _kv('المدفوع', Fmt.egp(sale.tenderedPiasters), s),
          _kv('الباقي', Fmt.egp(sale.changePiasters), s),
        ],
        if (sale.returnedPiasters > 0) ...[
          _divider(),
          _kv(
            'مرتجعات (${Fmt.number(sale.returns.length)})',
            '− ${Fmt.egp(sale.returnedPiasters)}',
            s,
          ),
          _kv('الصافي بعد المرتجع', Fmt.egp(sale.netPiasters), s, bold: true),
        ],
        if (sale.totalDiscountPiasters > 0) ...[
          pw.SizedBox(height: 3),
          _center(
            'وفّرت ${Fmt.egp(sale.totalDiscountPiasters)} في هذه الفاتورة',
            s.small,
            bold: true,
          ),
        ],
        _divider(),
        if (duplicate)
          _center(
            'أُعيدت الطباعة في ${Fmt.digits(_dateFmt.format(DateTime.now()))}',
            s.small,
          ),
        _barcode(sale.invoiceNumber, format, s),
        ..._footer(info, s, showReturnPolicy: true),
      ]),
    );
    return doc.save();
  }

  // ===========================================================================
  //  إيصال المرتجع
  // ===========================================================================

  static Future<Uint8List> returnReceipt(
    SaleDetails sale,
    ReturnRecord ret,
    PharmacyInfo info, {
    required PdfPageFormat format,
  }) async {
    final theme = await _loadTheme();
    final s = _sizes(format);
    final doc = pw.Document(title: ret.returnNumber, author: info.name);

    doc.addPage(
      _page(format, theme, [
        ..._header(info, s),
        _title('إيصال مرتجع', s),
        _kv('رقم المرتجع', ret.returnNumber, s, ltrValue: true),
        _kv('الفاتورة الأصلية', sale.invoiceNumber, s, ltrValue: true),
        _kv(
          'تاريخ البيع',
          Fmt.digits(DateFormat('yyyy/MM/dd', 'ar_EG').format(sale.createdAt)),
          s,
        ),
        _kv('تاريخ المرتجع', Fmt.digits(_dateFmt.format(ret.createdAt)), s),
        if (sale.customerName != null) _kv('العميل', sale.customerName!, s),
        _divider(),
        _itemsHeader(s, amountLabel: 'المسترد'),
        for (final i in ret.items)
          _itemRow(
            name: i.productName,
            qty: i.quantityLabel,
            amount: Fmt.egp(i.refundPiasters),
            s: s,
          ),
        _divider(),
        _kv(
          'إجمالي المبلغ المسترد',
          Fmt.egp(ret.refundPiasters),
          s,
          bold: true,
          scale: 1.3,
        ),
        _kv('طريقة الرد', ret.refundMethod.label, s),
        if (ret.reason != null) _kv('السبب', ret.reason!, s),
        pw.SizedBox(height: 14),
        pw.Text(
          'توقيع المستلم: ................................',
          style: pw.TextStyle(fontSize: s.base),
        ),
        _divider(),
        _barcode(ret.returnNumber, format, s),
        ..._footer(info, s, showReturnPolicy: false),
      ]),
    );
    return doc.save();
  }

  // ===========================================================================
  //  تقرير الوردية — مرحلي (X) أثناء الوردية أو إغلاق (Z) بعدها
  // ===========================================================================

  static Future<Uint8List> shiftReport(
    Shift shift,
    ShiftTotals t,
    List<CashMovement> movements,
    PharmacyInfo info, {
    required PdfPageFormat format,
  }) async {
    final theme = await _loadTheme();
    final s = _sizes(format);
    final doc = pw.Document(title: shift.number, author: info.name);
    final diff = shift.differencePiasters ?? 0;

    doc.addPage(
      _page(format, theme, [
        ..._header(info, s),
        _title(
          shift.isOpen ? 'تقرير مرحلي للوردية (X)' : 'تقرير إغلاق الوردية (Z)',
          s,
        ),
        _kv('رقم الوردية', shift.number, s, ltrValue: true),
        _kv('الكاشير', shift.cashierName, s),
        _kv('الفتح', Fmt.digits(_dateFmt.format(shift.openedAt)), s),
        _kv(
          shift.isOpen ? 'وقت الطباعة' : 'الإغلاق',
          Fmt.digits(_dateFmt.format(shift.closedAt ?? DateTime.now())),
          s,
        ),
        _kv('المدة', shift.durationLabel, s),
        _divider(),
        _center('المبيعات', s.base, bold: true),
        _kv('عدد الفواتير', Fmt.number(t.invoices), s),
        _kv('إجمالي المبيعات', Fmt.egp(t.salesPiasters), s),
        _kv('    نقدي', Fmt.egp(t.cashSalesPiasters), s),
        _kv('    بطاقة', Fmt.egp(t.cardSalesPiasters), s),
        _kv('    محفظة إلكترونية', Fmt.egp(t.walletSalesPiasters), s),
        if (t.discountPiasters > 0)
          _kv('الخصومات الممنوحة', Fmt.egp(t.discountPiasters), s),
        _kv(
          'المرتجعات (${Fmt.number(t.returnsCount)})',
          '− ${Fmt.egp(t.refundPiasters)}',
          s,
        ),
        _kv(
          'صافي المبيعات',
          Fmt.egp(t.netSalesPiasters),
          s,
          bold: true,
          scale: 1.15,
        ),
        _divider(),
        _center('حركة النقدية بالدرج', s.base, bold: true),
        _kv('الرصيد الافتتاحي', Fmt.egp(t.openingCashPiasters), s),
        _kv('+ مبيعات نقدية', Fmt.egp(t.cashSalesPiasters), s),
        _kv('− مرتجعات نقدية', Fmt.egp(t.cashRefundPiasters), s),
        _kv('+ إيداعات', Fmt.egp(t.cashInPiasters), s),
        _kv('− مسحوبات ومصروفات', Fmt.egp(t.cashOutPiasters), s),
        _kv(
          'النقدية المتوقعة',
          Fmt.egp(t.expectedCashPiasters),
          s,
          bold: true,
          scale: 1.15,
        ),
        if (shift.countedCashPiasters != null) ...[
          _kv(
            'النقدية الفعلية (الجرد)',
            Fmt.egp(shift.countedCashPiasters!),
            s,
            bold: true,
          ),
          _kv(differenceLabelOf(diff), Fmt.egp(diff.abs()), s, bold: true),
        ],
        _divider(),
        _kv('صافي البطاقات', Fmt.egp(t.netCardPiasters), s),
        _kv('صافي المحافظ', Fmt.egp(t.netWalletPiasters), s),
        if (movements.isNotEmpty) ...[
          _divider(),
          _center('الإيداعات والمسحوبات', s.base, bold: true),
          for (final m in movements)
            _kv(
              '${m.isIn ? '+' : '−'} ${m.reason}',
              Fmt.egp(m.amountPiasters),
              s,
            ),
        ],
        if (shift.notes != null) ...[
          _divider(),
          pw.Text(
            'ملاحظات: ${shift.notes}',
            style: pw.TextStyle(fontSize: s.small),
          ),
        ],
        pw.SizedBox(height: 18),
        pw.Row(
          children: [
            pw.Expanded(
              child: _center('توقيع الكاشير\n\n................', s.small),
            ),
            pw.Expanded(
              child: _center('توقيع المدير\n\n................', s.small),
            ),
          ],
        ),
        _divider(),
        _barcode(shift.number, format, s),
      ]),
    );
    return doc.save();
  }

  // ===========================================================================
  //  مكونات مشتركة
  // ===========================================================================

  static pw.Page _page(
    PdfPageFormat format,
    pw.ThemeData theme,
    List<pw.Widget> children,
  ) {
    final f = _isRoll(format)
        ? format.copyWith(
            marginLeft: 3 * PdfPageFormat.mm,
            marginRight: 3 * PdfPageFormat.mm,
            marginTop: 4 * PdfPageFormat.mm,
            marginBottom: 8 * PdfPageFormat.mm,
          )
        : format.copyWith(
            marginLeft: 12 * PdfPageFormat.mm,
            marginRight: 12 * PdfPageFormat.mm,
            marginTop: 12 * PdfPageFormat.mm,
            marginBottom: 12 * PdfPageFormat.mm,
          );
    return pw.Page(
      pageFormat: f,
      theme: theme,
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  static List<pw.Widget> _header(PharmacyInfo info, _Sizes s) => [
    _center(info.name, s.title, bold: true),
    if (info.address.isNotEmpty) _center(info.address, s.small),
    if (info.phone.isNotEmpty) _center('هاتف: ${info.phone}', s.small),
    if (info.taxNumber.isNotEmpty)
      _center('رقم التسجيل الضريبي: ${info.taxNumber}', s.small),
    if (info.commercialRegister.isNotEmpty)
      _center('سجل تجاري: ${info.commercialRegister}', s.small),
    pw.SizedBox(height: 4),
  ];

  static List<pw.Widget> _footer(
    PharmacyInfo info,
    _Sizes s, {
    required bool showReturnPolicy,
  }) => [
    pw.SizedBox(height: 4),
    if (showReturnPolicy)
      _center(
        'يمكن الاسترجاع خلال ${Fmt.number(info.returnWindowDays)} يوماً بشرط سلامة العبوة وتقديم الإيصال',
        s.small,
      ),
    if (info.footer.isNotEmpty) _center(info.footer, s.small, bold: true),
  ];

  static pw.Widget _title(String text, _Sizes s) => pw.Container(
    margin: const pw.EdgeInsets.symmetric(vertical: 4),
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8)),
    child: _center(text, s.base + 1, bold: true),
  );

  static pw.Widget _center(String text, double size, {bool bold = false}) =>
      pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: size,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );

  /// سطر "عنوان ........ قيمة" — في RTL العنوان يميناً والقيمة يساراً
  static pw.Widget _kv(
    String label,
    String value,
    _Sizes s, {
    bool bold = false,
    double scale = 1,
    bool ltrValue = false,
  }) {
    final style = pw.TextStyle(
      fontSize: s.base * scale,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        children: [
          pw.Text(label, style: style),
          pw.Spacer(),
          // أرقام المستندات (INV-...) تُكتب LTR حتى لا يعيد bidi ترتيب أجزائها
          pw.Text(
            value,
            style: style,
            textDirection: ltrValue ? pw.TextDirection.ltr : null,
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemsHeader(_Sizes s, {String amountLabel = 'القيمة'}) {
    final style = pw.TextStyle(
      fontSize: s.small,
      fontWeight: pw.FontWeight.bold,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        children: [
          pw.Text('الصنف / الكمية', style: style),
          pw.Spacer(),
          pw.Text(amountLabel, style: style),
        ],
      ),
    );
  }

  static pw.Widget _itemRow({
    required String name,
    required String qty,
    required String amount,
    required _Sizes s,
    String? note,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            name,
            style: pw.TextStyle(
              fontSize: s.base,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Row(
            children: [
              pw.Text(qty, style: pw.TextStyle(fontSize: s.small)),
              if (note != null)
                pw.Text('   ($note)', style: pw.TextStyle(fontSize: s.small)),
              pw.Spacer(),
              pw.Text(amount, style: pw.TextStyle(fontSize: s.base)),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _divider() => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Divider(thickness: 0.6, height: 1, color: PdfColors.grey700),
  );

  /// باركود Code-128 لرقم المستند — مسحه في شاشة الفواتير يفتح الفاتورة فوراً
  static pw.Widget _barcode(String data, PdfPageFormat format, _Sizes s) {
    final width = math.min(58 * PdfPageFormat.mm, format.availableWidth * 0.85);
    return pw.Column(
      children: [
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.BarcodeWidget(
            barcode: pw.Barcode.code128(),
            data: data,
            width: width,
            height: 11 * PdfPageFormat.mm,
            drawText: false,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          data,
          textAlign: pw.TextAlign.center,
          textDirection: pw.TextDirection.ltr,
          style: pw.TextStyle(fontSize: s.small, letterSpacing: 1),
        ),
      ],
    );
  }
}
