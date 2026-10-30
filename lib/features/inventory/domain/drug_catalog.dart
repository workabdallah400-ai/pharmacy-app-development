import 'dart:convert';

import '../../../core/utils/arabic_search.dart';

/// عنصر واحد في دليل الأدوية الشائع في الصيدليات المصرية.
///
/// الدليل ملف بيانات ثابت (`assets/data/drug_catalog.json`) — لا يمثل مخزونًا،
/// بل يُستخدم لتعبئة بيانات الصنف بسرعة بدل كتابة الاسم والمادة الفعالة يدويًا.
class DrugCatalogEntry {
  const DrugCatalogEntry({
    required this.arabicName,
    required this.englishName,
    required this.category,
    required this.form,
    required this.activeIngredient,
    this.manufacturer = '',
  });

  factory DrugCatalogEntry.fromJson(Map<String, Object?> json) {
    String read(String key) => (json[key] as String? ?? '').trim();
    return DrugCatalogEntry(
      arabicName: read('ar'),
      englishName: read('en'),
      category: read('category'),
      form: read('form'),
      activeIngredient: read('active'),
      manufacturer: read('mfr'),
    );
  }

  /// الاسم التجاري بالعربية — يُوضع في حقل «الاسم التجاري».
  final String arabicName;

  /// الاسم التجاري بالإنجليزية.
  final String englishName;

  /// التصنيف الدوائي (يطابق أسماء التصنيفات في قاعدة البيانات).
  final String category;

  /// الشكل الدوائي (أقراص، شراب، كريم ...).
  final String form;

  /// المادة الفعالة والتركيز.
  final String activeIngredient;

  /// الشركة المصنعة (إن وُجدت).
  final String manufacturer;

  /// الاسم الثنائي الموحد (عربي + إنجليزي معاً)
  String get displayName {
    if (englishName.isNotEmpty &&
        arabicName.trim().toUpperCase() != englishName.trim().toUpperCase()) {
      return '$arabicName - $englishName';
    }
    return arabicName.isNotEmpty ? arabicName : englishName;
  }

  /// وصف مختصر يظهر تحت الاسم في قائمة الاختيار.
  String get summary => [
    if (form.isNotEmpty) form,
    if (activeIngredient.isNotEmpty) activeIngredient,
  ].join(' — ');

  /// السطر الذي يُكتب في حقل «المادة الفعالة» عند اختيار هذا الصنف.
  String get genericLine => [
    if (englishName.isNotEmpty) englishName,
    if (activeIngredient.isNotEmpty) activeIngredient,
  ].join(' · ');
}

/// فهرس بحث فوق دليل الأدوية — بحث عربي/إنجليزي متسامح مع التشكيل والهمزات.
class DrugCatalogIndex {
  DrugCatalogIndex(List<DrugCatalogEntry> entries)
    : entries = List.unmodifiable(entries),
      _blobs = [
        for (final e in entries)
          normalizeDrugText(
            '${e.arabicName} ${e.englishName} '
            '${e.activeIngredient} ${e.category} ${e.form}',
          ),
      ];

  /// يقرأ الدليل من نص JSON (يُستخدم مع الأصل أو في الاختبارات).
  factory DrugCatalogIndex.parse(String source) {
    final decoded = json.decode(source);
    if (decoded is! List) {
      throw const FormatException('دليل الأدوية يجب أن يكون قائمة JSON');
    }
    return DrugCatalogIndex([
      for (final item in decoded)
        if (item is Map<String, Object?>)
          DrugCatalogEntry.fromJson(item)
        else if (item is Map)
          DrugCatalogEntry.fromJson(item.cast<String, Object?>()),
    ]);
  }

  final List<DrugCatalogEntry> entries;
  final List<String> _blobs;

  /// التصنيفات المتاحة مرتبة حسب ترتيب ظهورها في الدليل.
  List<String> get categories {
    final seen = <String>{};
    return [
      for (final e in entries)
        if (e.category.isNotEmpty && seen.add(e.category)) e.category,
    ];
  }

  /// يبحث عن الأعلى صلة أولاً.
  ///
  /// [query] تُقسَّم بكلمات، ويجب أن توجد كل الكلمات في (العربي + الإنجليزي +
  /// المادة الفعالة + التصنيف + الشكل). الترتيب: تطابق تام ← يبدأ بالاسم ←
  /// بداية كلمة ← أي موضع.
  List<DrugCatalogEntry> search(
    String query, {
    String? category,
    int limit = 400,
  }) {
    final tokens = normalizeDrugText(
      query,
    ).split(' ').where((t) => t.isNotEmpty).toList();
    final scope = <int>[];
    final groups = [
      for (final t in tokens)
        [t, if (_ingredientAliases[t] != null) _ingredientAliases[t]!],
    ];
    for (var i = 0; i < entries.length; i++) {
      if (category != null && entries[i].category != category) continue;
      if (tokens.isEmpty || _matches(_blobs[i], groups)) scope.add(i);
    }
    if (tokens.isEmpty) {
      return [for (final i in scope.take(limit)) entries[i]];
    }
    scope.sort((a, b) {
      final scoreDiff = _score(b, tokens).compareTo(_score(a, tokens));
      if (scoreDiff != 0) return scoreDiff;
      return entries[a].arabicName.compareTo(entries[b].arabicName);
    });
    return [for (final i in scope.take(limit)) entries[i]];
  }

  /// كل كلمة تُطابق بنفسها أو بمرادفها الإنجليزي (بحث بالمادة الفعالة بالعربي).
  static bool _matches(String blob, List<List<String>> groups) {
    for (final alternatives in groups) {
      if (!alternatives.any(blob.contains)) return false;
    }
    return true;
  }

  int _score(int index, List<String> tokens) {
    final e = entries[index];
    final ar = normalizeDrugText(e.arabicName);
    final en = normalizeDrugText(e.englishName);
    final joined = tokens.join(' ');
    if (ar == joined || en == joined) return 100;
    if (ar.startsWith(joined)) return 80;
    if (en.startsWith(joined)) return 70;
    if (ar.split(' ').any((w) => w.startsWith(tokens.first))) return 50;
    if (en.split(' ').any((w) => w.startsWith(tokens.first))) return 40;
    return 10;
  }
}

/// تطبيع نص عربي/إنجليزي للبحث (انظر [normalizeArabicText]).
String normalizeDrugText(String input) => normalizeArabicText(input);

/// مرادفات عربية للمواد الفعالة — تسمح بالبحث «باراسيتامول» فيجد «Panadol».
/// المفاتيح مكتوبة بصيغة [normalizeDrugText] (ألف بدون همزة، ة ← ه، ى ← ي).
const Map<String, String> _ingredientAliases = {
  'بنادول': 'panadol',
  'بانادول': 'panadol',
  'باراسيتامول': 'paracetamol',
  'ايبوبروفين': 'ibuprofen',
  'ديكلوفيناك': 'diclofenac',
  'اسبرين': 'acetylsalicylic',
  'كيتوبروفين': 'ketoprofen',
  'بيروكسيكام': 'piroxicam',
  'ترامادول': 'tramadol',
  'اموكسيسيلين': 'amoxicillin',
  'كلافولانيك': 'clavulanic',
  'ازيثرومايسين': 'azithromycin',
  'كلاريثرومايسين': 'clarithromycin',
  'سيبروفلوكساسين': 'ciprofloxacin',
  'ليفوفلوكساسين': 'levofloxacin',
  'ميترونيدازول': 'metronidazole',
  'دوكسيسيكلين': 'doxycycline',
  'سيفيكسيم': 'cefixime',
  'سيفيوروكسيم': 'cefuroxime',
  'سيفترياكسون': 'ceftriaxone',
  'كليندامايسين': 'clindamycin',
  'نيستاتين': 'nystatin',
  'فلوكونازول': 'fluconazole',
  'بيسوبرولول': 'bisoprolol',
  'اتينولول': 'atenolol',
  'كابتوبريل': 'captopril',
  'اينالابريل': 'enalapril',
  'ليزينوبريل': 'lisinopril',
  'لوسارتان': 'losartan',
  'فالسارتان': 'valsartan',
  'تلميسارتان': 'telmisartan',
  'املوديبين': 'amlodipine',
  'ميثيلدوبا': 'methyldopa',
  'فوروسيميد': 'furosemide',
  'سبيرونولاكتون': 'spironolactone',
  'كلوبيدوجريل': 'clopidogrel',
  'اتورفاستاتين': 'atorvastatin',
  'روسوفاستاتين': 'rosuvastatin',
  'سيمفاستاتين': 'simvastatin',
  'اميودارون': 'amiodarone',
  'ابيكسابان': 'apixaban',
  'ريفاروكسابان': 'rivaroxaban',
  'اينوكسابارين': 'enoxaparin',
  'ميتفورمين': 'metformin',
  'جليكلازيد': 'gliclazide',
  'جليمبيريد': 'glimepiride',
  'جليبينكلاميد': 'glibenclamide',
  'سيتاجليبتين': 'sitagliptin',
  'فيلداجليبتين': 'vildagliptin',
  'امباجليفلوزين': 'empagliflozin',
  'داباجليفلوزين': 'dapagliflozin',
  'انسولين': 'insulin',
  'سيماجلوتيد': 'semaglutide',
  'سيتريزين': 'cetirizine',
  'سيتيريزين': 'cetirizine',
  'لوراتادين': 'loratadine',
  'فيكسوفينادين': 'fexofenadine',
  'ليفوسيتريزين': 'levocetirizine',
  'كلورفينيرامين': 'chlorpheniramine',
  'ديكسكلورفينيرامين': 'dexchlorpheniramine',
  'مونتيلوكاست': 'montelukast',
  'اوميبرازول': 'omeprazole',
  'ايسوميبرازول': 'esomeprazole',
  'بانتوبرازول': 'pantoprazole',
  'دومبيريدون': 'domperidone',
  'ميتوكلوبراميد': 'metoclopramide',
  'ميبيفيرين': 'mebeverine',
  'لوبيراميد': 'loperamide',
  'لاكتولوز': 'lactulose',
  'سيلدينافيل': 'sildenafil',
  'تادالافيل': 'tadalafil',
  'فيناستيريد': 'finasteride',
  'ليفوثيروكسين': 'levothyroxine',
  'بريدنيزولون': 'prednisolone',
  'ديكساميثازون': 'dexamethasone',
  'بيتاميثازون': 'betamethasone',
  'هيدروكورتيزون': 'hydrocortisone',
  'موبيروسين': 'mupirocin',
  'فوسيديك': 'fusidic',
  'كلوتريمازول': 'clotrimazole',
  'تيربينافين': 'terbinafine',
  'كيتوكونازول': 'ketoconazole',
  'بنزويل': 'benzoyl',
  'ادابالين': 'adapalene',
  'ايزوتريتينوين': 'isotretinoin',
  'سالمبوتامول': 'salbutamol',
  'بوديسونيد': 'budesonide',
  'فلوتيكازون': 'fluticasone',
  'اوميجا': 'omega',
  'كالسيوم': 'calcium',
  'زنك': 'zinc',
  'ماغنسيوم': 'magnesium',
  'حديد': 'ferrous',
  'فيتامين': 'vitamin',
};

/// الشكل الدوائي ← اسم الوحدة الكبرى المقترحة (من وحدات `SeedData.units`).
String? suggestedUnitName(String form) => switch (form) {
  'أقراص' || 'كبسولات' || 'لبوس' => 'علبة',
  'شراب' ||
  'معلق' ||
  'قطرة' ||
  'بخاخ' ||
  'غسول' ||
  'لوشن' ||
  'محلول' => 'زجاجة',
  'كريم' || 'مرهم' || 'جيل' => 'أنبوب',
  'أكياس' || 'بودرة' => 'كيس',
  'أمبول' || 'حقن' => 'أمبول',
  'فيال' => 'فيال',
  'قطعة' => 'قطعة',
  _ => null,
};

/// استنتاج ذكي لعدد الشرائط داخل علبة الدواء
int detectStripsPerBox(String name) {
  final clean = name.toLowerCase();

  // 1. تحديد صريح لعدد الشرائط
  final stripMatch = RegExp(
    r'(\d+)\s*(?:شريط|شرائط|أشرطة|اشرطة|strips?|strip)',
  ).firstMatch(clean);
  if (stripMatch != null) {
    final n = int.tryParse(stripMatch.group(1)!);
    if (n != null && n >= 1 && n <= 20) return n;
  }

  // 2. عدد الأقراص أو الكبسولات الشائعة
  final countMatch = RegExp(
    r'(\d+)\s*(?:قرص|أقراص|اقراص|كبسولة|كبسولات|حبة|حبات|f\.?c\.?\s*tabs?|tabs?|caps?|caplets?|tablets?|capsules?)',
  ).firstMatch(clean);
  if (countMatch != null) {
    final count = int.tryParse(countMatch.group(1)!);
    if (count != null) {
      if (count == 30 || count == 21 || count == 15) return 3;
      if (count == 20 ||
          count == 24 ||
          count == 14 ||
          count == 12 ||
          count == 16 ||
          count == 28) {
        return 2;
      }
      if (count == 10 || count == 6 || count == 7 || count == 8) return 1;
      if (count >= 40) return count ~/ 10;
    }
  }

  // 3. أدوية شائعة جداً في مصر بـ 3 شرائط
  if (clean.contains('بروفين') ||
      clean.contains('brufen') ||
      clean.contains('جلوكوفاج') ||
      clean.contains('glucophage') ||
      clean.contains('كونكور') ||
      clean.contains('concor') ||
      clean.contains('الفينترن') ||
      clean.contains('ألفينترن') ||
      clean.contains('alphintern')) {
    return 3;
  }

  // الافتراضي القياسي للعلبة في مصر شريطان
  return 2;
}

/// خطة إضافة أصناف الدليل إلى المخزون (برصيد صفر).
class CatalogImportPlan {
  const CatalogImportPlan({required this.rows, required this.skippedExisting});

  /// صفوف جاهزة للإدراج في جدول `products` — بلا أي تشغيلات (الرصيد صفر).
  final List<Map<String, Object?>> rows;

  /// عدد الأصناف التي كانت موجودة بالفعل (تُتخطى ولا تتكرر).
  final int skippedExisting;

  int get count => rows.length;
  bool get isEmpty => rows.isEmpty;
}

/// يبني صفوف الأصناف من الدليل بعد استبعاد الموجود فعلاً.
///
/// - المقارنة بالاسم العربي بعد [normalizeDrugText] (يتجاهل التشكيل والهمزات).
/// - السعر = 0 والرصيد = 0 (لا تُنشأ تشغيلات) — السعر والكمية يُدخلان لاحقًا.
/// - التصنيف والوحدة يُطابَقان بالاسم؛ إن لم يوجد تصنيف يبقى `null`،
///   وإن لم توجد وحدة مناسبة تُستخدم «علبة» أو أول وحدة متاحة.
CatalogImportPlan planCatalogImport({
  required List<DrugCatalogEntry> entries,
  required Iterable<String> existingProductNames,
  required Map<String, int> categoryIdsByName,
  required Map<String, int> unitIdsByName,
}) {
  if (unitIdsByName.isEmpty) {
    return const CatalogImportPlan(rows: [], skippedExisting: 0);
  }
  final existing = {
    for (final name in existingProductNames) normalizeDrugText(name),
  };
  final fallbackUnit = unitIdsByName['علبة'] ?? unitIdsByName.values.first;
  final seen = <String>{};
  final rows = <Map<String, Object?>>[];
  var skipped = 0;

  for (final entry in entries) {
    final combinedName = entry.displayName;
    final key = normalizeDrugText(combinedName);
    final arKey = normalizeDrugText(entry.arabicName);
    final enKey = normalizeDrugText(entry.englishName);
    if (key.isEmpty || !seen.add(key)) continue;
    if (existing.contains(key) ||
        (arKey.isNotEmpty && existing.contains(arKey)) ||
        (enKey.isNotEmpty && existing.contains(enKey))) {
      skipped++;
      continue;
    }
    final suggestedUnit = suggestedUnitName(entry.form) ?? '';
    final isBox =
        suggestedUnit == 'علبة' ||
        entry.form == 'أقراص' ||
        entry.form == 'كبسولات' ||
        entry.form == 'لبوس';
    final perUnit = isBox ? detectStripsPerBox(combinedName) : 1;
    final subUnitId = isBox ? unitIdsByName['شريط'] : null;

    rows.add({
      'name': combinedName,
      'generic_name': entry.activeIngredient.isNotEmpty
          ? entry.activeIngredient
          : entry.genericLine,
      'manufacturer': entry.manufacturer.isNotEmpty ? entry.manufacturer : null,
      'category_id': categoryIdsByName[entry.category],
      'unit_id': unitIdsByName[suggestedUnit] ?? fallbackUnit,
      'sub_unit_id': subUnitId,
      'sub_units_per_unit': perUnit,
      'sell_price_piasters': 0,
      'allow_sub_unit_sale': isBox ? 1 : 0,
      'reorder_level': 0,
      'requires_prescription': 0,
      'is_active': 1,
    });
  }
  return CatalogImportPlan(rows: rows, skippedExisting: skipped);
}
