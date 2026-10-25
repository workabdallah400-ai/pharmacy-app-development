import '../../../core/utils/formatters.dart';
import 'drug_catalog.dart';
import 'pricing_models.dart';

/// مرجع بسيط (تصنيف/وحدة) لاستخدامه في استيراد Excel.
class ImportRef {
  const ImportRef({required this.id, required this.name});
  final int id;
  final String name;
}

/// صف واحد من ملف Excel بعد التحقق.
class ExcelImportRow {
  const ExcelImportRow({
    required this.sourceRow,
    required this.name,
    required this.unitId,
    required this.perUnit,
    required this.sellPricePiasters,
    required this.reorderLevel,
    this.barcode = '',
    this.genericName = '',
    this.manufacturer = '',
    this.categoryId,
    this.requiresPrescription = false,
    this.error,
  });

  /// رقم الصف في ملف Excel (يبدأ من ١) لعرضه في رسائل الخطأ.
  final int sourceRow;
  final String name;
  final String barcode;
  final String genericName;
  final String manufacturer;
  final int? categoryId;
  final int unitId;
  final int perUnit;
  final int sellPricePiasters;
  final int reorderLevel;
  final bool requiresPrescription;

  /// رسالة الخطأ — null يعني الصف صالح للإضافة.
  final String? error;

  bool get isValid => error == null;

  Map<String, Object?> toProductRow() => {
    'name': name,
    'barcode': barcode.isEmpty ? null : barcode,
    'generic_name': genericName.isEmpty ? null : genericName,
    'manufacturer': manufacturer.isEmpty ? null : manufacturer,
    'category_id': categoryId,
    'unit_id': unitId,
    'sub_unit_id': null,
    'sub_units_per_unit': perUnit,
    'sell_price_piasters': sellPricePiasters,
    'allow_sub_unit_sale': 0,
    'reorder_level': reorderLevel,
    'requires_prescription': requiresPrescription ? 1 : 0,
    'is_active': 1,
  };
}

/// نتيجة تحليل ملف Excel قبل الحفظ.
class ExcelImportPlan {
  const ExcelImportPlan({
    this.rows = const [],
    this.skippedExisting = 0,
    this.fileError,
  });

  final List<ExcelImportRow> rows;

  /// أصناف موجودة مسبقًا (بنفس الاسم) سيتم تخطيها.
  final int skippedExisting;

  /// خطأ عام في الملف (لا يوجد عمود اسم / ملف فارغ).
  final String? fileError;

  List<ExcelImportRow> get validRows => [
    for (final r in rows)
      if (r.isValid) r,
  ];

  int get validCount => rows.where((r) => r.isValid).length;

  int get errorCount => rows.length - validCount;

  bool get isEmpty => validCount == 0;
}

/// الأعمدة المتوقعة في ملف الاستيراد — يستخدمها زر «تنزيل القالب».
const List<String> excelImportHeaders = [
  'الاسم',
  'الباركود',
  'المادة الفعالة',
  'الشركة',
  'التصنيف',
  'الوحدة',
  'الوحدات الصغرى',
  'سعر البيع',
  'حد التنبيه',
  'يتطلب روشتة',
];

/// يحلّل صفوف أول ورقة Excel إلى أصناف جاهزة للإضافة.
///
/// - يتعرّف على الأعمدة من صف العنوان (عربي/إنجليزي وبأسماء بديلة).
/// - يتخطى الموجود مسبقًا بنفس الاسم بعد التطبيع.
/// - يرفض الصفوف بلا اسم أو بأرقام غير صالحة أو بباركود مكرر.
ExcelImportPlan planExcelImport({
  required List<List<String?>> rows,
  required List<String> existingNames,
  required List<ImportRef> categories,
  required List<ImportRef> units,
  Set<String> existingBarcodes = const {},
  int? defaultUnitId,
}) {
  if (rows.isEmpty) {
    return const ExcelImportPlan(fileError: 'الملف فارغ — لا توجد صفوف');
  }

  final headerIndex = _findHeader(rows);
  if (headerIndex == null) {
    return const ExcelImportPlan(
      fileError:
          'لم أجد عمود «الاسم» في أول ١٠ صفوف. تأكد من وجود صف عنوان '
          'يحتوي على «الاسم» أو «اسم الصنف». يمكنك تنزيل القالب الجاهز.',
    );
  }

  final mapping = _mapHeaders(rows[headerIndex]);
  final nameCol = mapping['name'];
  if (nameCol == null) {
    return const ExcelImportPlan(fileError: 'صف العنوان لا يحتوي عمود «الاسم»');
  }

  final fallbackUnit = defaultUnitId ?? (units.isEmpty ? null : units.first.id);
  if (fallbackUnit == null) {
    return const ExcelImportPlan(
      fileError: 'لا توجد وحدات قياس في النظام — أضف وحدة أولًا',
    );
  }

  final normalizedExisting = {
    for (final n in existingNames) normalizeDrugText(n),
  };
  final categoryByNorm = {
    for (final c in categories) normalizeDrugText(c.name): c.id,
  };
  final unitByNorm = {for (final u in units) normalizeDrugText(u.name): u.id};
  final namesInFile = <String>{};
  final barcodesInFile = <String>{};
  final existing = {...existingBarcodes};

  final result = <ExcelImportRow>[];
  var skipped = 0;

  for (var r = headerIndex + 1; r < rows.length; r++) {
    final sourceRow = r + 1;
    final row = rows[r];
    String cell(String key) {
      final idx = mapping[key];
      if (idx == null || idx >= row.length) return '';
      return (row[idx] ?? '').trim();
    }

    final rawName = cell('name');
    final barcode = _cleanBarcode(cell('barcode'));
    final generic = cell('generic');
    final manufacturer = cell('manufacturer');
    final categoryName = cell('category');
    final unitName = cell('unit');
    final perUnitText = cell('perUnit');
    final priceText = cell('price');
    final reorderText = cell('reorder');
    final rxText = cell('rx');

    // صف فارغ تمامًا ← تجاهل
    if ([
      rawName,
      barcode,
      generic,
      manufacturer,
      categoryName,
      unitName,
      perUnitText,
      priceText,
      reorderText,
      rxText,
    ].every((v) => v.isEmpty)) {
      continue;
    }

    final name = rawName.replaceAll(RegExp(r'\s+'), ' ').trim();
    final normName = normalizeDrugText(name);

    String? error;
    if (name.isEmpty) {
      error = 'الاسم مطلوب';
    } else if (normalizedExisting.contains(normName)) {
      skipped++;
      continue;
    } else if (namesInFile.contains(normName)) {
      error = 'الاسم مكرر داخل الملف';
    }

    var perUnit = 1;
    if (perUnitText.isNotEmpty) {
      final parsed = _parseInt(perUnitText);
      if (parsed == null || parsed < 1) {
        error ??= 'عدد الوحدات الصغرى غير صالح (لازم ١ أو أكثر)';
      } else if (parsed > 9999) {
        error ??= 'عدد الوحدات الصغرى أكبر من الحد (٩٩٩٩)';
      } else {
        perUnit = parsed;
      }
    }

    var price = 0;
    if (priceText.isNotEmpty) {
      final parsed = _parseMoney(priceText);
      if (parsed == null) {
        error ??= 'سعر البيع غير صالح';
      } else if (parsed < 0 || parsed > maxSellPricePiasters) {
        error ??= 'سعر البيع خارج النطاق المسموح';
      } else {
        price = parsed;
      }
    }

    var reorder = 0;
    if (reorderText.isNotEmpty) {
      final parsed = _parseInt(reorderText);
      if (parsed == null || parsed < 0) {
        error ??= 'حد التنبيه غير صالح';
      } else {
        reorder = parsed;
      }
    }

    if (barcode.isNotEmpty) {
      if (existing.contains(barcode)) {
        error ??= 'الباركود "$barcode" مستخدم بالفعل';
      } else if (barcodesInFile.contains(barcode)) {
        error ??= 'الباركود "$barcode" مكرر داخل الملف';
      } else {
        barcodesInFile.add(barcode);
      }
    }

    if (normName.isNotEmpty) namesInFile.add(normName);

    result.add(
      ExcelImportRow(
        sourceRow: sourceRow,
        name: name,
        barcode: barcode,
        genericName: generic,
        manufacturer: manufacturer,
        categoryId: categoryByNorm[normalizeDrugText(categoryName)],
        unitId: unitByNorm[normalizeDrugText(unitName)] ?? fallbackUnit,
        perUnit: perUnit,
        sellPricePiasters: price,
        reorderLevel: reorder,
        requiresPrescription: _parseBool(rxText),
        error: error,
      ),
    );
  }

  return ExcelImportPlan(rows: result, skippedExisting: skipped);
}

// -----------------------------------------------------------------------------
//  أدوات داخلية
// -----------------------------------------------------------------------------

const Map<String, List<String>> _aliases = {
  'name': [
    'الاسم',
    'اسم الصنف',
    'اسم المنتج',
    'اسم الدواء',
    'الصنف',
    'name',
    'product',
    'product name',
    'drug',
    'drug name',
    'item',
  ],
  'barcode': ['الباركود', 'باركود', 'الكود', 'كود', 'barcode', 'code', 'ean'],
  'generic': [
    'الماده الفعاله',
    'المادة الفعالة',
    'ماده فعاله',
    'generic',
    'generic name',
    'scientific name',
    'active ingredient',
  ],
  'manufacturer': [
    'الشركه',
    'الشركة',
    'الشركة المصنعة',
    'المصنع',
    'manufacturer',
    'company',
    'brand',
  ],
  'category': ['التصنيف', 'القسم', 'المجموعة', 'category', 'group'],
  'unit': ['الوحده', 'الوحدة', 'وحدة القياس', 'unit', 'uom'],
  'perUnit': [
    'الوحدات الصغرى',
    'عدد الوحدات الصغرى',
    'الوحدات في العلبة',
    'عدد الاشرطة',
    'وحدات العبوة',
    'sub units',
    'subunits',
    'units per pack',
    'pack size',
    'per unit',
  ],
  'price': [
    'سعر البيع',
    'السعر',
    'سعر',
    'سعر التجزئه',
    'سعر التجزئة',
    'price',
    'sell price',
    'retail price',
  ],
  'reorder': [
    'حد التنبيه',
    'حد اعاده الطلب',
    'حد إعادة الطلب',
    'الحد الادنى',
    'الحد الأدنى',
    'reorder',
    'reorder level',
    'min stock',
  ],
  'rx': [
    'يتطلب روشتة',
    'روشتة',
    'روشته',
    'prescription',
    'rx',
    'requires prescription',
  ],
};

int? _findHeader(List<List<String?>> rows) {
  final limit = rows.length < 10 ? rows.length : 10;
  for (var i = 0; i < limit; i++) {
    if (_mapHeaders(rows[i]).containsKey('name')) return i;
  }
  return null;
}

Map<String, int> _mapHeaders(List<String?> row) {
  final map = <String, int>{};
  for (var i = 0; i < row.length; i++) {
    final norm = normalizeDrugText(row[i] ?? '');
    if (norm.isEmpty) continue;
    for (final entry in _aliases.entries) {
      if (map.containsKey(entry.key)) continue;
      final hit = entry.value.any((a) => normalizeDrugText(a) == norm);
      if (hit) {
        map[entry.key] = i;
        break;
      }
    }
  }
  return map;
}

int? _parseInt(String input) {
  final clean = Fmt.normalizeDigits(input).replaceAll(RegExp(r'[^0-9\-]'), '');
  if (clean.isEmpty || clean == '-') return null;
  return int.tryParse(clean);
}

int? _parseMoney(String input) {
  final clean = Fmt.normalizeDigits(input)
      .replaceAll('٫', '.')
      .replaceAll('٬', '')
      .replaceAll(',', '')
      .replaceAll(RegExp(r'[^0-9.\-]'), '');
  if (clean.isEmpty || clean == '.' || clean == '-') return null;
  final value = double.tryParse(clean);
  if (value == null) return null;
  return (value * 100).round();
}

String _cleanBarcode(String input) {
  var s = Fmt.normalizeDigits(input).trim();
  if (s.isEmpty) return '';
  // أرقام كبيرة كتبها Excel بالصيغة العلمية
  if (RegExp(r'^\d+(\.\d+)?[eE]\+?\d+$').hasMatch(s)) {
    final d = double.tryParse(s);
    if (d != null && d <= 9007199254740991) {
      s = d.toStringAsFixed(0);
    }
  }
  // لو جاء رقمًا عشريًا بسبب تنسيق: 6221000000010.0
  if (RegExp(r'^\d+\.0+$').hasMatch(s)) {
    s = s.split('.').first;
  }
  return s;
}

bool _parseBool(String input) {
  final s = normalizeDrugText(input);
  return const {'1', 'نعم', 'yes', 'y', 'true', 'صح', 'مطلوب'}.contains(s);
}
