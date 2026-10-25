import 'dart:convert';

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
  });

  factory DrugCatalogEntry.fromJson(Map<String, Object?> json) {
    String read(String key) => (json[key] as String? ?? '').trim();
    return DrugCatalogEntry(
      arabicName: read('ar'),
      englishName: read('en'),
      category: read('category'),
      form: read('form'),
      activeIngredient: read('active'),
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

/// تطبيع نص عربي/إنجليزي للبحث:
/// - إزالة التشكيل والتطويل
/// - توحيد الألف (أ إ آ ← ا) والتاء المربوطة (ة ← ه) والياء (ى ← ي)
/// - تحويل الأرقام الهندية إلى إنجليزية
/// - تصغير الحروف اللاتينية وحذف الترقيم الزائد
String normalizeDrugText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if ((rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 || // ألف خنجرية
        rune == 0x0640) {
      // تطويل
      continue;
    }
    switch (rune) {
      case 0x0622 || 0x0623 || 0x0625: // آ أ إ
        buffer.write('ا');
      case 0x0629: // ة
        buffer.write('ه');
      case 0x0649: // ى
        buffer.write('ي');
      case 0x0660 || 0x0661 || 0x0662 || 0x0663 || 0x0664:
      case 0x0665 || 0x0666 || 0x0667 || 0x0668 || 0x0669:
        buffer.writeCharCode(rune - 0x0660 + 0x30);
      case 0x06F0 || 0x06F1 || 0x06F2 || 0x06F3 || 0x06F4:
      case 0x06F5 || 0x06F6 || 0x06F7 || 0x06F8 || 0x06F9:
        buffer.writeCharCode(rune - 0x06F0 + 0x30);
      default:
        final ch = String.fromCharCode(rune).toLowerCase();
        final code = ch.codeUnitAt(0);
        final isWord =
            (code >= 0x0621 && code <= 0x064A) ||
            (code >= 0x30 && code <= 0x39) ||
            (code >= 0x61 && code <= 0x7A);
        buffer.write(isWord ? ch : ' ');
    }
  }
  return buffer.toString().trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// مرادفات عربية للمواد الفعالة — تسمح بالبحث «باراسيتامول» فيجد «Panadol».
/// المفاتيح مكتوبة بصيغة [normalizeDrugText] (ألف بدون همزة، ة ← ه، ى ← ي).
const Map<String, String> _ingredientAliases = {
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
    final key = normalizeDrugText(entry.arabicName);
    if (key.isEmpty || !seen.add(key)) continue;
    if (existing.contains(key)) {
      skipped++;
      continue;
    }
    rows.add({
      'name': entry.arabicName,
      'generic_name': entry.genericLine,
      'category_id': categoryIdsByName[entry.category],
      'unit_id':
          unitIdsByName[suggestedUnitName(entry.form) ?? ''] ?? fallbackUnit,
      'sub_unit_id': null,
      'sub_units_per_unit': 1,
      'sell_price_piasters': 0,
      'allow_sub_unit_sale': 0,
      'reorder_level': 0,
      'requires_prescription': 0,
      'is_active': 1,
    });
  }
  return CatalogImportPlan(rows: rows, skippedExisting: skipped);
}
