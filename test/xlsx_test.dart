import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/shared/export/xlsx_export.dart';
import 'package:pharmacy_pos/shared/import/xlsx_reader.dart';

/// يبني مصنفًا مصغّرًا بأجزاء محددة لاختبار القراءة المتقدمة.
Uint8List pack(Map<String, String> parts) {
  final archive = Archive();
  for (final e in parts.entries) {
    archive.addFile(ArchiveFile.bytes(e.key, utf8.encode(e.value)));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _rel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

String workbook(String sheetName) =>
    '<workbook xmlns="$_main" xmlns:r="$_rel">'
    '<sheets><sheet name="$sheetName" sheetId="1" r:id="rId1"/></sheets>'
    '</workbook>';

const _workbookRels =
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
    'Target="worksheets/sheet1.xml"/>'
    '<Relationship Id="rId2" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
    'Target="styles.xml"/>'
    '</Relationships>';

/// خليتا تنسيق: 0 = تاريخ (14)، 1 = تاريخ مخصص، 2 = عادي.
const _styles =
    '<styleSheet xmlns="$_main">'
    '<numFmts count="1">'
    '<numFmt numFmtId="165" formatCode="dd/mm/yyyy"/>'
    '</numFmts>'
    '<cellXfs count="3">'
    '<xf numFmtId="14"/>'
    '<xf numFmtId="165"/>'
    '<xf numFmtId="0"/>'
    '</cellXfs>'
    '</styleSheet>';

void main() {
  group('XlsxExport / XlsxReader', () {
    test('بناء ملف صالح وقراءته: عربي وأرقام وخلايا فارغة', () {
      final bytes = XlsxExport.build(
        const ['الاسم', 'السعر', 'ملاحظات'],
        [
          ['بانادول ٥٠٠ مجم', const XlsxNumber(125.5), ''],
          ['أسبرين', 10, null],
          ['شاش طبي', '12.75', 'علبة كبيرة'],
        ],
        sheetName: 'تقرير الأصناف',
      );

      expect(bytes.length, greaterThan(500));
      expect(bytes.sublist(0, 2), [0x50, 0x4B]); // توقيع ZIP

      final sheet = XlsxReader.readFirst(bytes);
      expect(sheet.name, 'تقرير الأصناف');
      expect(sheet.rows.first, ['الاسم', 'السعر', 'ملاحظات']);
      expect(sheet.rows[1], ['بانادول ٥٠٠ مجم', '125.5']);
      expect(sheet.rows[2], ['أسبرين', '10']);
      expect(sheet.rows[3], ['شاش طبي', '12.75', 'علبة كبيرة']);
      expect(sheet.isEmpty, isFalse);
    });

    test('الملف الفارغ (عناوين فقط) لا يُعد بيانات', () {
      final bytes = XlsxExport.build(
        const ['الاسم'],
        const [],
        sheetName: 'بيانات',
      );
      final sheet = XlsxReader.readFirst(bytes);
      expect(sheet.rows, hasLength(1));
      expect(sheet.rows.single, ['الاسم']);
    });

    test('يرفض البايتات غير الصالحة برسالة عربية', () {
      expect(
        () => XlsxReader.readFirst(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Excel'),
          ),
        ),
      );
    });

    test('يقرأ النصوص المشتركة والتواريخ حسب تنسيق الخلية', () {
      final bytes = pack({
        'xl/workbook.xml': workbook('ورقة1'),
        'xl/_rels/workbook.xml.rels': _workbookRels,
        'xl/styles.xml': _styles,
        'xl/sharedStrings.xml':
            '<sst xmlns="$_main" count="1" uniqueCount="1">'
            '<si><t>قيمة مشتركة</t></si></sst>',
        'xl/worksheets/sheet1.xml':
            '<worksheet xmlns="$_main"><sheetData>'
            '<row r="1">'
            '<c r="A1" t="inlineStr"><is><t>الاسم</t></is></c>'
            '<c r="B1" t="inlineStr"><is><t>التاريخ</t></is></c>'
            '</row>'
            '<row r="2">'
            '<c r="A2" t="s"><v>0</v></c>'
            '<c r="B2" s="0"><v>45292</v></c>'
            '</row>'
            '<row r="3">'
            '<c r="A3" t="inlineStr"><is><t>مخصص</t></is></c>'
            '<c r="B3" s="1"><v>45300</v></c>'
            '</row>'
            '<row r="4">'
            '<c r="A4" t="inlineStr"><is><t>رقم</t></is></c>'
            '<c r="B4" s="2"><v>12.5</v></c>'
            '</row>'
            '</sheetData></worksheet>',
      });

      final sheet = XlsxReader.readFirst(bytes);
      expect(sheet.name, 'ورقة1');
      expect(sheet.rows[1], ['قيمة مشتركة', '2024-01-01']);
      expect(sheet.rows[2], ['مخصص', '2024-01-09']);
      expect(sheet.rows[3], ['رقم', '12.5']);
    });

    test('يتخطى الصفوف الفارغة ويحافظ على ترتيب الأعمدة', () {
      final bytes = pack({
        'xl/workbook.xml': workbook('بيانات'),
        'xl/_rels/workbook.xml.rels': _workbookRels,
        'xl/worksheets/sheet1.xml':
            '<worksheet xmlns="$_main"><sheetData>'
            '<row r="1"><c r="A1" t="inlineStr"><is><t>أ</t></is></c></row>'
            '<row r="2"/>'
            '<row r="3">'
            '<c r="C3" t="inlineStr"><is><t>ج</t></is></c>'
            '</row>'
            '</sheetData></worksheet>',
      });

      final sheet = XlsxReader.readFirst(bytes);
      expect(sheet.rows[0], ['أ']);
      expect(sheet.rows[1], isEmpty);
      expect(sheet.rows[2], [null, null, 'ج']);
    });
  });

  group('XlsxExport.money', () {
    test('يحوّل القروش إلى نص عشري بخانتين', () {
      expect(XlsxExport.money(12550), '125.50');
      expect(XlsxExport.money(0), '0.00');
      expect(XlsxExport.money(5), '0.05');
    });
  });
}
