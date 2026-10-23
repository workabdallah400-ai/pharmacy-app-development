// =============================================================================
//  طباعة ملصقات الباركود للأصناف (A4 — عدة ملصقات في الصفحة)
//  الملصق يحتوي: اسم الصنف (سطرين كحد أقصى)، السعر، وباركود Code-128.
// =============================================================================

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/formatters.dart';

/// مقاسات الملصقات الشائعة في مصر (مم).
enum LabelSize {
  small('صغير', 38, 21),
  medium('متوسط', 50, 30),
  large('كبير', 70, 40);

  const LabelSize(this.label, this.widthMm, this.heightMm);
  final String label;
  final double widthMm;
  final double heightMm;

  String get description => '$widthMm × $heightMm مم';
}

/// بيانات ملصق واحد.
class LabelItem {
  const LabelItem({
    required this.name,
    required this.barcode,
    required this.pricePiasters,
    required this.unitName,
  });

  final String name;
  final String barcode;
  final int pricePiasters;
  final String unitName;
}

class LabelSheetOptions {
  const LabelSheetOptions({
    this.size = LabelSize.medium,
    this.showPharmacyName = true,
    this.showPrice = true,
    this.marginMm = 8,
    this.gapMm = 2,
  });

  final LabelSize size;
  final bool showPharmacyName;
  final bool showPrice;
  final double marginMm;
  final double gapMm;
}

/// يبني ملف PDF لملصقات [items] على ورق A4.
Future<Uint8List> buildLabelsPdf({
  required List<LabelItem> items,
  required String pharmacyName,
  LabelSheetOptions options = const LabelSheetOptions(),
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
  );

  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  final doc = pw.Document(theme: theme);

  const page = PdfPageFormat.a4;
  final usableWidth = page.width - options.marginMm * 2 * PdfPageFormat.mm;
  final usableHeight = page.height - options.marginMm * 2 * PdfPageFormat.mm;
  final cellW = options.size.widthMm * PdfPageFormat.mm;
  final cellH = options.size.heightMm * PdfPageFormat.mm;
  final gap = options.gapMm * PdfPageFormat.mm;

  final columns = math.max(1, ((usableWidth + gap) / (cellW + gap)).floor());
  final rows = math.max(1, ((usableHeight + gap) / (cellH + gap)).floor());
  final perPage = columns * rows;

  final printed = items.isEmpty ? 1 : items.length;
  for (var start = 0; start < printed; start += perPage) {
    final chunk = items.skip(start).take(perPage).toList();
    doc.addPage(
      pw.Page(
        pageFormat: page,
        margin: pw.EdgeInsets.all(options.marginMm * PdfPageFormat.mm),
        build: (context) {
          final grid = <pw.Widget>[];
          for (var r = 0; r < rows; r++) {
            final rowChildren = <pw.Widget>[];
            for (var c = 0; c < columns; c++) {
              final index = r * columns + c;
              final item = index < chunk.length ? chunk[index] : null;
              rowChildren.add(
                pw.Padding(
                  padding: pw.EdgeInsets.only(
                    left: c == 0 ? 0 : gap / 2,
                    right: c == columns - 1 ? 0 : gap / 2,
                    top: r == 0 ? 0 : gap / 2,
                    bottom: r == rows - 1 ? 0 : gap / 2,
                  ),
                  child: item == null
                      ? pw.SizedBox(width: cellW, height: cellH)
                      : _label(item, pharmacyName, options, cellW, cellH),
                ),
              );
            }
            grid.add(pw.Row(children: rowChildren));
          }
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: grid,
          );
        },
      ),
    );
  }

  return doc.save();
}

pw.Widget _label(
  LabelItem item,
  String pharmacyName,
  LabelSheetOptions options,
  double width,
  double height,
) {
  final compact = height < 24 * PdfPageFormat.mm;
  final nameSize = compact ? 6.5 : 8.0;
  final priceSize = compact ? 9.0 : 11.0;
  final barcodeHeight = compact ? 6.0 : 9.0;

  return pw.Container(
    width: width,
    height: height,
    padding: const pw.EdgeInsets.symmetric(
      horizontal: 1.2 * PdfPageFormat.mm,
      vertical: 1.0 * PdfPageFormat.mm,
    ),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400, width: 0.3),
      borderRadius: pw.BorderRadius.circular(1.5 * PdfPageFormat.mm),
    ),
    child: pw.Column(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (options.showPharmacyName)
          pw.Text(
            pharmacyName,
            maxLines: 1,
            overflow: pw.TextOverflow.clip,
            style: pw.TextStyle(
              fontSize: compact ? 5 : 6,
              color: PdfColors.grey600,
            ),
          ),
        pw.Text(
          item.name,
          maxLines: compact ? 1 : 2,
          overflow: pw.TextOverflow.clip,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            fontSize: nameSize,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        if (options.showPrice)
          pw.Text(
            '${Fmt.egp(item.pricePiasters)} / ${item.unitName}',
            maxLines: 1,
            style: pw.TextStyle(
              fontSize: priceSize,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        pw.BarcodeWidget(
          barcode: pw.Barcode.code128(),
          data: item.barcode,
          width: width - 4 * PdfPageFormat.mm,
          height: barcodeHeight * PdfPageFormat.mm,
          drawText: true,
          textStyle: pw.TextStyle(fontSize: compact ? 5 : 6),
        ),
      ],
    ),
  );
}
