import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:xml/xml.dart';

import '../widgets/app_snackbar.dart';

/// رقم صريح داخل ورقة Excel (يُكتب كرقم لا كنص).
class XlsxNumber {
  const XlsxNumber(this.value, {this.decimals = 2});
  final num value;
  final int decimals;
}

/// بناء ملفات Excel ‏(.xlsx) حقيقية بلا اعتماد على Internet.
///
/// الملف الناتج يحتوي على ورقة واحدة باتجاه من اليمين لليسار، صف رأس مثبّت
/// بخلفية داكنة، عرض أعمدة تلقائي، وتصفية تلقائية. تُكتب الأرقام كأرقام
/// (قابلة للجمع في Excel) والنصوص كنصوص — مع الحفاظ على الباركود الذي يبدأ
/// بصفر أو يتجاوز ١٥ رقمًا كنص.
abstract final class XlsxExport {
  static const _mainNs =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const _relNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _pkgRelNs =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  static const _contentTypesNs =
      'http://schemas.openxmlformats.org/package/2006/content-types';

  /// يبني ملف .xlsx كاملًا ويعيد بايتاته.
  static Uint8List build(
    List<String> headers,
    Iterable<List<Object?>> rows, {
    String sheetName = 'البيانات',
  }) {
    final data = [for (final r in rows) r.toList(growable: false)];
    final sheet = _sheetXml(headers, data);
    final safeName = _safeSheetName(sheetName);
    final files = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(_contentTypes()),
      '_rels/.rels': utf8.encode(_rootRels()),
      'xl/workbook.xml': utf8.encode(_workbook(safeName)),
      'xl/_rels/workbook.xml.rels': utf8.encode(_workbookRels()),
      'xl/styles.xml': utf8.encode(_styles()),
      'xl/worksheets/sheet1.xml': utf8.encode(sheet),
    };
    final archive = Archive();
    for (final e in files.entries) {
      archive.addFile(ArchiveFile.bytes(e.key, e.value));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// المبالغ كأرقام عشرية عادية (بدون رمز العملة) ليجمعها Excel تلقائيًا.
  static String money(int piasters) => (piasters / 100).toStringAsFixed(2);

  // ---------------------------------------------------------------------------
  //  XML parts
  // ---------------------------------------------------------------------------

  static String _contentTypes() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'Types',
      attributes: {'xmlns': _contentTypesNs},
      nest: () {
        b.element(
          'Default',
          attributes: {
            'Extension': 'rels',
            'ContentType':
                'application/vnd.openxmlformats-package.relationships+xml',
          },
        );
        b.element(
          'Default',
          attributes: {'Extension': 'xml', 'ContentType': 'application/xml'},
        );
        b.element(
          'Override',
          attributes: {
            'PartName': '/xl/workbook.xml',
            'ContentType':
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml',
          },
        );
        b.element(
          'Override',
          attributes: {
            'PartName': '/xl/worksheets/sheet1.xml',
            'ContentType':
                'application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml',
          },
        );
        b.element(
          'Override',
          attributes: {
            'PartName': '/xl/styles.xml',
            'ContentType':
                'application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml',
          },
        );
      },
    );
    return b.buildDocument().toXmlString();
  }

  static String _rootRels() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'Relationships',
      attributes: {'xmlns': _pkgRelNs},
      nest: () {
        b.element(
          'Relationship',
          attributes: {
            'Id': 'rId1',
            'Type':
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
            'Target': 'xl/workbook.xml',
          },
        );
      },
    );
    return b.buildDocument().toXmlString();
  }

  static String _workbook(String sheetName) {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'workbook',
      attributes: {'xmlns': _mainNs, 'xmlns:r': _relNs},
      nest: () {
        b.element(
          'sheets',
          nest: () {
            b.element(
              'sheet',
              attributes: {'name': sheetName, 'sheetId': '1', 'r:id': 'rId1'},
            );
          },
        );
      },
    );
    return b.buildDocument().toXmlString();
  }

  static String _workbookRels() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'Relationships',
      attributes: {'xmlns': _pkgRelNs},
      nest: () {
        b.element(
          'Relationship',
          attributes: {
            'Id': 'rId1',
            'Type':
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet',
            'Target': 'worksheets/sheet1.xml',
          },
        );
        b.element(
          'Relationship',
          attributes: {
            'Id': 'rId2',
            'Type':
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles',
            'Target': 'styles.xml',
          },
        );
      },
    );
    return b.buildDocument().toXmlString();
  }

  static String _styles() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'styleSheet',
      attributes: {'xmlns': _mainNs},
      nest: () {
        b.element(
          'numFmts',
          attributes: {'count': '1'},
          nest: () {
            b.element(
              'numFmt',
              attributes: {'numFmtId': '164', 'formatCode': '#,##0.00'},
            );
          },
        );
        b.element(
          'fonts',
          attributes: {'count': '2'},
          nest: () {
            b.element(
              'font',
              nest: () {
                b.element('sz', attributes: {'val': '11'});
                b.element('name', attributes: {'val': 'Calibri'});
              },
            );
            b.element(
              'font',
              nest: () {
                b.element('b');
                b.element('sz', attributes: {'val': '11'});
                b.element('color', attributes: {'rgb': 'FFFFFFFF'});
                b.element('name', attributes: {'val': 'Calibri'});
              },
            );
          },
        );
        b.element(
          'fills',
          attributes: {'count': '3'},
          nest: () {
            b.element(
              'fill',
              nest: () {
                b.element('patternFill', attributes: {'patternType': 'none'});
              },
            );
            b.element(
              'fill',
              nest: () {
                b.element(
                  'patternFill',
                  attributes: {'patternType': 'gray125'},
                );
              },
            );
            b.element(
              'fill',
              nest: () {
                b.element(
                  'patternFill',
                  attributes: {'patternType': 'solid'},
                  nest: () {
                    b.element('fgColor', attributes: {'rgb': 'FF0F766E'});
                    b.element('bgColor', attributes: {'indexed': '64'});
                  },
                );
              },
            );
          },
        );
        b.element(
          'borders',
          attributes: {'count': '1'},
          nest: () {
            b.element(
              'border',
              nest: () {
                b.element('left');
                b.element('right');
                b.element('top');
                b.element('bottom');
                b.element('diagonal');
              },
            );
          },
        );
        b.element(
          'cellStyleXfs',
          attributes: {'count': '1'},
          nest: () {
            b.element(
              'xf',
              attributes: {
                'numFmtId': '0',
                'fontId': '0',
                'fillId': '0',
                'borderId': '0',
              },
            );
          },
        );
        b.element(
          'cellXfs',
          attributes: {'count': '3'},
          nest: () {
            b.element(
              'xf',
              attributes: {
                'numFmtId': '0',
                'fontId': '0',
                'fillId': '0',
                'borderId': '0',
                'xfId': '0',
              },
            );
            b.element(
              'xf',
              attributes: {
                'numFmtId': '0',
                'fontId': '1',
                'fillId': '2',
                'borderId': '0',
                'xfId': '0',
                'applyFont': '1',
                'applyFill': '1',
                'applyAlignment': '1',
              },
              nest: () {
                b.element(
                  'alignment',
                  attributes: {
                    'horizontal': 'center',
                    'vertical': 'center',
                    'wrapText': '1',
                  },
                );
              },
            );
            b.element(
              'xf',
              attributes: {
                'numFmtId': '164',
                'fontId': '0',
                'fillId': '0',
                'borderId': '0',
                'xfId': '0',
                'applyNumberFormat': '1',
              },
            );
          },
        );
        b.element(
          'cellStyles',
          attributes: {'count': '1'},
          nest: () {
            b.element(
              'cellStyle',
              attributes: {'name': 'Normal', 'xfId': '0', 'builtinId': '0'},
            );
          },
        );
      },
    );
    return b.buildDocument().toXmlString();
  }

  static String _sheetXml(List<String> headers, List<List<Object?>> rows) {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    final lastCol = _colName((headers.isEmpty ? 1 : headers.length) - 1);
    final lastRow = rows.length + 1;
    b.element(
      'worksheet',
      attributes: {'xmlns': _mainNs},
      nest: () {
        b.element('dimension', attributes: {'ref': 'A1:$lastCol$lastRow'});
        b.element(
          'sheetViews',
          nest: () {
            b.element(
              'sheetView',
              attributes: {
                'rightToLeft': '1',
                'tabSelected': '1',
                'workbookViewId': '0',
              },
              nest: () {
                b.element(
                  'pane',
                  attributes: {
                    'ySplit': '1',
                    'topLeftCell': 'A2',
                    'activePane': 'bottomLeft',
                    'state': 'frozen',
                  },
                );
              },
            );
          },
        );
        b.element('sheetFormatPr', attributes: {'defaultRowHeight': '18'});
        b.element(
          'cols',
          nest: () {
            for (var c = 0; c < headers.length; c++) {
              var width = headers[c].runes.length;
              for (final r in rows) {
                if (c < r.length) {
                  final len = (r[c]?.toString() ?? '').runes.length;
                  if (len > width) width = len;
                }
              }
              final clamped = (width + 4).clamp(10, 55);
              b.element(
                'col',
                attributes: {
                  'min': '${c + 1}',
                  'max': '${c + 1}',
                  'width': '$clamped',
                  'customWidth': '1',
                },
              );
            }
          },
        );
        b.element(
          'sheetData',
          nest: () {
            b.element(
              'row',
              attributes: {'r': '1', 'ht': '26', 'customHeight': '1'},
              nest: () {
                for (var c = 0; c < headers.length; c++) {
                  _textCell(b, '${_colName(c)}1', headers[c], style: '1');
                }
              },
            );
            for (var i = 0; i < rows.length; i++) {
              final r = rows[i];
              b.element(
                'row',
                attributes: {'r': '${i + 2}'},
                nest: () {
                  for (var c = 0; c < r.length; c++) {
                    final ref = '${_colName(c)}${i + 2}';
                    _cell(b, ref, r[c]);
                  }
                },
              );
            }
          },
        );
        if (headers.isNotEmpty && rows.isNotEmpty) {
          b.element('autoFilter', attributes: {'ref': 'A1:$lastCol$lastRow'});
        }
      },
    );
    return b.buildDocument().toXmlString();
  }

  static void _cell(XmlBuilder b, String ref, Object? value) {
    if (value == null) return;
    if (value is XlsxNumber) {
      _numberCell(b, ref, value.value, style: '2');
      return;
    }
    if (value is num) {
      _numberCell(b, ref, value);
      return;
    }
    if (value is bool) {
      _numberCell(b, ref, value ? 1 : 0);
      return;
    }
    final text = value.toString();
    if (text.isEmpty) return;
    // مبالغ ونسب وصلت كنص منسّق: أرقام عشرية فقط ← نكتبها كرقم
    if (RegExp(r'^-?\d+\.\d{1,4}$').hasMatch(text)) {
      final d = double.tryParse(text);
      if (d != null) {
        _numberCell(b, ref, d, style: '2');
        return;
      }
    }
    _textCell(b, ref, text);
  }

  static void _numberCell(
    XmlBuilder b,
    String ref,
    num value, {
    String? style,
  }) {
    b.element(
      'c',
      attributes: {'r': ref, 's': ?style},
      nest: () {
        b.element('v', nest: () => b.text(_numText(value)));
      },
    );
  }

  static void _textCell(
    XmlBuilder b,
    String ref,
    String text, {
    String? style,
  }) {
    final clean = _sanitize(text);
    b.element(
      'c',
      attributes: {'r': ref, 't': 'inlineStr', 's': ?style},
      nest: () {
        b.element(
          'is',
          nest: () {
            b.element('t', nest: () => b.text(clean));
          },
        );
      },
    );
  }

  static String _numText(num value) {
    if (value is int) return '$value';
    final text = value.toString();
    return text.contains('e') ? value.toStringAsFixed(10) : text;
  }

  static String _sanitize(String input) {
    final b = StringBuffer();
    for (final r in input.runes) {
      final invalid = r < 0x20 && r != 0x09 && r != 0x0A && r != 0x0D;
      if (!invalid) b.writeCharCode(r);
    }
    return b.toString();
  }

  static String _safeSheetName(String name) {
    var clean = name.replaceAll(RegExp(r'[\[\]\:\*\?\/\\]'), ' ').trim();
    if (clean.isEmpty) clean = 'البيانات';
    if (clean.length > 31) clean = clean.substring(0, 31);
    return clean;
  }

  /// اسم العمود (0 ← A، 26 ← AA)
  static String _colName(int index) {
    var i = index + 1;
    final b = StringBuffer();
    while (i > 0) {
      final rem = (i - 1) % 26;
      b.write(String.fromCharCode(65 + rem));
      i = (i - 1) ~/ 26;
    }
    return String.fromCharCodes(b.toString().codeUnits.reversed);
  }
}

/// اختيار مكان الحفظ ثم كتابة ملف Excel وعرض النتيجة.
Future<void> exportExcel(
  BuildContext context, {
  required String fileName,
  required List<String> headers,
  required Iterable<List<Object?>> rows,
  String sheetName = 'البيانات',
}) async {
  try {
    final location = await getSaveLocation(
      suggestedName: '$fileName.xlsx',
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'ملف Excel',
          extensions: ['xlsx'],
          uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet'],
        ),
      ],
      confirmButtonText: 'حفظ',
    );
    if (location == null) return;
    var path = location.path;
    if (!path.toLowerCase().endsWith('.xlsx')) path = '$path.xlsx';
    final bytes = XlsxExport.build(headers, rows, sheetName: sheetName);
    await File(path).writeAsBytes(bytes, flush: true);
    if (context.mounted) {
      showAppSnack(context, 'تم التصدير إلى: $path', kind: SnackKind.success);
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'تعذر التصدير: $e', kind: SnackKind.error);
    }
  }
}

class ExportExcelButton extends StatelessWidget {
  const ExportExcelButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.file_download_outlined, size: 18),
      label: const Text('تصدير Excel'),
    );
  }
}
