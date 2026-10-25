import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// ورقة واحدة مقروءة من ملف Excel.
class XlsxSheet {
  const XlsxSheet({required this.name, required this.rows});

  final String name;

  /// الصفوف كما هي. الخلايا الناقصة تمثل بـ null.
  /// خلايا التاريخ تتحول إلى نص `yyyy-MM-dd`.
  final List<List<String?>> rows;

  bool get isEmpty =>
      rows.isEmpty ||
      rows.every((r) => r.every((c) => c == null || c.trim().isEmpty));
}

/// قراءة ملفات Excel ‏(.xlsx) — يدعم النصوص المشتركة والنصوص المباشرة
/// والأرقام والتواريخ (حسب تنسيق الخلية) والصيغ النصية.
abstract final class XlsxReader {
  /// يقرأ أول ورقة في الملف.
  static XlsxSheet readFirst(Uint8List bytes) {
    final sheets = readAll(bytes);
    if (sheets.isEmpty) throw const FormatException('الملف لا يحتوي أوراقًا');
    return sheets.first;
  }

  /// يقرأ كل أوراق الملف بالترتيب.
  static List<XlsxSheet> readAll(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: false);
    } catch (_) {
      throw const FormatException('الملف ليس ملف Excel صالحًا (.xlsx)');
    }
    final files = <String, ArchiveFile>{};
    for (final f in archive.files) {
      if (!f.isFile) continue;
      files[f.name.replaceAll('\\', '/').toLowerCase()] = f;
    }
    if (!files.containsKey('xl/workbook.xml')) {
      throw const FormatException('الملف ليس مصنف Excel صالحًا');
    }

    final shared = _sharedStrings(files);
    final dateStyles = _dateStyleIndexes(files);
    final names = _sheetNames(files);
    final sheetPaths = _sheetPaths(files, names.length);

    final result = <XlsxSheet>[];
    for (var i = 0; i < sheetPaths.length; i++) {
      final path = sheetPaths[i].toLowerCase();
      final file = files[path];
      if (file == null) continue;
      final doc = _parse(file);
      final rows = _parseRows(doc, shared, dateStyles);
      result.add(
        XlsxSheet(
          name: i < names.length ? names[i] : 'ورقة ${i + 1}',
          rows: rows,
        ),
      );
    }
    if (result.isEmpty) {
      throw const FormatException('لا توجد أوراق بيانات في الملف');
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  //  أجزاء المصنف
  // ---------------------------------------------------------------------------

  static XmlDocument _parse(ArchiveFile file, [String? label]) {
    try {
      return XmlDocument.parse(utf8.decode(file.content));
    } on FormatException {
      throw FormatException('تعذّر قراءة ${label ?? file.name}: ملف XML تالف');
    }
  }

  static ArchiveFile? _find(Map<String, ArchiveFile> files, String path) =>
      files[path.replaceAll('\\', '/').toLowerCase()];

  static List<String> _sharedStrings(Map<String, ArchiveFile> files) {
    final file = _find(files, 'xl/sharedStrings.xml');
    if (file == null) return const [];
    try {
      final doc = _parse(file);
      return [
        for (final si in doc.findAllElements('si'))
          si.findAllElements('t').map((t) => t.innerText).join(),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// فهارس تنسيقات cellXfs التي تمثل تواريخ.
  static Set<int> _dateStyleIndexes(Map<String, ArchiveFile> files) {
    final file = _find(files, 'xl/styles.xml');
    if (file == null) return const {};
    try {
      final doc = _parse(file);
      final custom = <int>{};
      final numFmts = _first(doc.findAllElements('numFmts'));
      if (numFmts != null) {
        for (final f in numFmts.findElements('numFmt')) {
          final id = int.tryParse(f.getAttribute('numFmtId') ?? '');
          final code = f.getAttribute('formatCode') ?? '';
          if (id != null && _isDateFormat(code)) custom.add(id);
        }
      }
      final result = <int>{};
      final xfs = _first(doc.findAllElements('cellXfs'));
      if (xfs != null) {
        var index = 0;
        for (final xf in xfs.findElements('xf')) {
          final id = int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0;
          if (_builtinDateFormats.contains(id) || custom.contains(id)) {
            result.add(index);
          }
          index++;
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  static const Set<int> _builtinDateFormats = {
    14,
    15,
    16,
    17,
    18,
    19,
    20,
    21,
    22,
    27,
    28,
    29,
    30,
    31,
    32,
    33,
    34,
    35,
    36,
    45,
    46,
    47,
    50,
    51,
    52,
    53,
    54,
    55,
    56,
    57,
    58,
  };

  static bool _isDateFormat(String code) {
    // إزالة النصوص الحرفية بين علامات التنصيص ثم البحث عن رموز التاريخ
    final clean = code
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .toLowerCase();
    return RegExp(r'[dmyhs]').hasMatch(clean) &&
        !RegExp(r'^[#0.,%\s]+$').hasMatch(clean);
  }

  static List<String> _sheetNames(Map<String, ArchiveFile> files) {
    final file = _find(files, 'xl/workbook.xml');
    if (file == null) return const [];
    try {
      final doc = _parse(file);
      return [
        for (final s in doc.findAllElements('sheet'))
          s.getAttribute('name') ?? '',
      ];
    } catch (_) {
      return const [];
    }
  }

  static List<String> _sheetPaths(
    Map<String, ArchiveFile> files,
    int sheetCount,
  ) {
    final relsFile = _find(files, 'xl/_rels/workbook.xml.rels');
    final targets = <String, String>{};
    if (relsFile != null) {
      try {
        final doc = _parse(relsFile);
        for (final r in doc.findAllElements('Relationship')) {
          final id = r.getAttribute('Id');
          final target = r.getAttribute('Target');
          if (id != null && target != null) {
            targets[id] = target.startsWith('/')
                ? target.substring(1)
                : 'xl/$target';
          }
        }
      } catch (_) {
        // تجاهل والاعتماد على أسماء الملفات
      }
    }

    final fromWorkbook = <String>[];
    final wb = _find(files, 'xl/workbook.xml');
    if (wb != null && targets.isNotEmpty) {
      try {
        final doc = _parse(wb);
        for (final s in doc.findAllElements('sheet')) {
          final rid =
              s.getAttribute('r:id') ??
              s.getAttribute('id') ??
              s.getAttribute('relationshipId');
          final target = rid == null ? null : targets[rid];
          if (target != null) fromWorkbook.add(target);
        }
      } catch (_) {
        // تجاهل
      }
    }
    if (fromWorkbook.isNotEmpty) return fromWorkbook;

    // احتياطي: كل ملفات أوراق العمل مرتبة
    final fallback =
        [
          for (final k in files.keys)
            if (RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(k)) k,
        ]..sort((a, b) {
          int num(String s) =>
              int.tryParse(
                RegExp(r'sheet(\d+)\.xml$').firstMatch(s)?.group(1) ?? '',
              ) ??
              0;
          return num(a).compareTo(num(b));
        });
    if (fallback.isNotEmpty) return fallback;
    return [for (var i = 1; i <= sheetCount; i++) 'xl/worksheets/sheet$i.xml'];
  }

  // ---------------------------------------------------------------------------
  //  الخلايا
  // ---------------------------------------------------------------------------

  static List<List<String?>> _parseRows(
    XmlDocument doc,
    List<String> shared,
    Set<int> dateStyles,
  ) {
    final rows = <List<String?>>[];
    final sheetData = _first(doc.findAllElements('sheetData'));
    if (sheetData == null) return rows;
    for (final row in sheetData.findElements('row')) {
      final cells = <int, String?>{};
      var autoIndex = 0;
      for (final c in row.findElements('c')) {
        final ref = c.getAttribute('r');
        final index = ref == null ? autoIndex : _columnIndex(ref);
        autoIndex = index + 1;
        final value = _cellValue(c, shared: shared, dateStyles: dateStyles);
        if (value != null) cells[index] = value;
      }
      if (cells.isEmpty) {
        rows.add(const []);
        continue;
      }
      final width = cells.keys.reduce((a, b) => a > b ? a : b) + 1;
      rows.add([for (var i = 0; i < width; i++) cells[i]]);
    }
    return rows;
  }

  static String? _cellValue(
    XmlElement cell, {
    required List<String> shared,
    required Set<int> dateStyles,
  }) {
    final type = cell.getAttribute('t');
    final style = int.tryParse(cell.getAttribute('s') ?? '');
    final v = _first(cell.findElements('v'))?.innerText;

    String? text;
    if (type == 'inlineStr') {
      text = cell
          .findAllElements('is')
          .expand((e) => e.findAllElements('t'))
          .map((t) => t.innerText)
          .join();
    } else if (type == 's') {
      final idx = int.tryParse(v ?? '');
      if (idx != null && idx >= 0 && idx < shared.length) {
        text = shared[idx];
      }
    } else if (type == 'b') {
      text = v == '1' ? 'نعم' : 'لا';
    } else if (type == 'e') {
      text = v;
    } else {
      text = v;
      if (text != null &&
          type != 'str' &&
          style != null &&
          dateStyles.contains(style)) {
        final serial = double.tryParse(text);
        final date = serial == null ? null : _excelDate(serial);
        if (date != null) text = _isoDate(date);
      }
    }
    if (text == null) return null;
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static DateTime? _excelDate(double serial) {
    if (serial < 0 || serial > 2958465) return null; // 9999-12-31
    final base = DateTime(1899, 12, 30);
    final days = serial.floor();
    final fraction = serial - days;
    return base
        .add(Duration(days: days))
        .add(Duration(milliseconds: (fraction * 86400000).round()));
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// يحوّل مرجع الخلية (A1 / AB12) إلى فهرس عمود يبدأ من صفر.
  static int _columnIndex(String ref) {
    var value = 0;
    for (final rune in ref.toUpperCase().runes) {
      if (rune < 65 || rune > 90) break;
      value = value * 26 + (rune - 64);
    }
    return value <= 0 ? 0 : value - 1;
  }

  static T? _first<T>(Iterable<T> items) => items.isEmpty ? null : items.first;
}
