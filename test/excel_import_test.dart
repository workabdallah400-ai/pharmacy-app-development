import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/inventory/domain/excel_import.dart';

const _units = [ImportRef(id: 1, name: 'علبة'), ImportRef(id: 2, name: 'شريط')];

const _categories = [ImportRef(id: 3, name: 'مضادات حيوية')];

const _fullHeader = [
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

ExcelImportPlan plan(
  List<List<String?>> rows, {
  List<String> existingNames = const [],
  Set<String> existingBarcodes = const {},
  List<ImportRef> units = _units,
  List<ImportRef> categories = _categories,
  int? defaultUnitId,
}) => planExcelImport(
  rows: rows,
  existingNames: existingNames,
  categories: categories,
  units: units,
  existingBarcodes: existingBarcodes,
  defaultUnitId: defaultUnitId,
);

void main() {
  group('planExcelImport — صف صالح كامل', () {
    test('يقرأ كل الأعمدة ويحوّل السعر والوحدات والتصنيف', () {
      final p = plan([
        _fullHeader,
        [
          'أوجمنتين ١ جم',
          '6221000000099',
          'أموكسيسيلين',
          'GSK',
          'مضادات حيوية',
          'علبة',
          '2',
          '125.50',
          '10',
          'نعم',
        ],
      ]);

      expect(p.fileError, isNull);
      expect(p.skippedExisting, 0);
      expect(p.rows, hasLength(1));
      expect(p.validCount, 1);
      expect(p.errorCount, 0);
      expect(p.isEmpty, isFalse);

      final r = p.rows.single;
      expect(r.sourceRow, 2);
      expect(r.name, 'أوجمنتين ١ جم');
      expect(r.barcode, '6221000000099');
      expect(r.genericName, 'أموكسيسيلين');
      expect(r.manufacturer, 'GSK');
      expect(r.categoryId, 3);
      expect(r.unitId, 1);
      expect(r.perUnit, 2);
      expect(r.sellPricePiasters, 12550);
      expect(r.reorderLevel, 10);
      expect(r.requiresPrescription, isTrue);
      expect(r.isValid, isTrue);

      final row = r.toProductRow();
      expect(row['name'], 'أوجمنتين ١ جم');
      expect(row['sub_units_per_unit'], 2);
      expect(row['sell_price_piasters'], 12550);
      expect(row['requires_prescription'], 1);
      expect(row['is_active'], 1);
    });
  });

  group('planExcelImport — التخطي والأخطاء', () {
    test('يتخطى الموجود ويوقف التكرار داخل الملف ويرفض الأرقام الخطأ', () {
      final p = plan(
        [
          _fullHeader,
          [
            'دواء جديد',
            '6221000000001',
            '',
            '',
            '',
            'شريط',
            '3',
            '20',
            '4',
            'لا',
          ],
          // اسم مكرر داخل الملف (تطبيع المسافات)
          ['دواء   جديد', '', '', '', '', '', '', '', '', ''],
          // موجود مسبقًا ← يُتخطى ولا يظهر في الصفوف
          ['بانادول اكسترا', '', '', '', '', '', '', '', '', ''],
          // سعر غير صالح
          ['سعر خطأ', '', '', '', '', '', '', 'abc', '', ''],
          // عدد وحدات صغرى صفر
          ['وحدات خطأ', '', '', '', '', '', '0', '10', '', ''],
          // باركود مستخدم مسبقًا
          ['باركود مكرر', '6221000000010', '', '', '', '', '', '', '', ''],
          // صف فارغ تمامًا ← يُتجاهل
          ['', '', '', '', '', '', '', '', '', ''],
        ],
        existingNames: const ['بانادول اكسترا'],
        existingBarcodes: const {'6221000000010'},
      );

      expect(p.fileError, isNull);
      expect(p.skippedExisting, 1);
      expect(p.rows, hasLength(5));
      expect(p.validCount, 1);
      expect(p.errorCount, 4);
      expect(p.validRows.single.name, 'دواء جديد');
      expect(p.validRows.single.unitId, 2);
      expect(p.validRows.single.sellPricePiasters, 2000);

      expect(p.rows[1].error, 'الاسم مكرر داخل الملف');
      expect(p.rows[2].error, contains('سعر البيع'));
      expect(p.rows[3].error, contains('الوحدات الصغرى'));
      expect(p.rows[4].error, contains('مستخدم بالفعل'));
    });

    test('باركود مكرر داخل نفس الملف ← رسالة مختلفة', () {
      final p = plan([
        const ['الاسم', 'الباركود'],
        const ['أ', '555'],
        const ['ب', '555'],
      ]);
      expect(p.validCount, 1);
      expect(p.errorCount, 1);
      expect(p.rows[1].error, contains('مكرر داخل الملف'));
    });

    test('صف بلا اسم ← خطأ «الاسم مطلوب»', () {
      final p = plan([
        const ['الاسم', 'سعر البيع'],
        const ['', '10'],
      ]);
      expect(p.rows.single.error, 'الاسم مطلوب');
      expect(p.validCount, 0);
      expect(p.isEmpty, isTrue);
    });

    test('باركود بالصيغة العلمية وسعر بأرقام هندية', () {
      final p = plan([
        const ['الاسم', 'الباركود', 'سعر البيع'],
        const ['دواء', '6.221E+12', '١٢٫٥٠'],
      ]);
      expect(p.validCount, 1);
      expect(p.rows.single.barcode, '6221000000000');
      expect(p.rows.single.sellPricePiasters, 1250);
    });
  });

  group('planExcelImport — أعمدة وأسماء بديلة', () {
    test('عناوين إنجليزية مع وحدة افتراضية وقيم اختيارية فارغة', () {
      final p = plan(
        [
          const ['Name', 'Barcode', 'Price', 'Pack Size'],
          const ['Aspirin', '123456', '5', ''],
        ],
        units: const [ImportRef(id: 7, name: 'عبوة')],
        defaultUnitId: 7,
      );
      expect(p.fileError, isNull);
      expect(p.validCount, 1);
      final r = p.rows.single;
      expect(r.name, 'Aspirin');
      expect(r.barcode, '123456');
      expect(r.sellPricePiasters, 500);
      expect(r.perUnit, 1);
      expect(r.unitId, 7);
      expect(r.toProductRow()['generic_name'], isNull);
      expect(r.toProductRow()['barcode'], '123456');
    });

    test('وحدة غير معروفة ← الوحدة الافتراضية', () {
      final p = plan([
        const ['الاسم', 'الوحدة'],
        const ['صنف', 'كرتونة'],
      ]);
      expect(p.validCount, 1);
      expect(p.rows.single.unitId, 1);
    });
  });

  group('planExcelImport — أخطاء الملف', () {
    test('ملف فارغ', () {
      expect(plan(const []).fileError, contains('فارغ'));
    });

    test('لا يوجد عمود اسم في أول ١٠ صفوف', () {
      final p = plan([
        const ['كود', 'قيمة'],
        const ['1', '2'],
      ]);
      expect(p.fileError, contains('الاسم'));
    });

    test('لا وحدات ولا وحدة افتراضية', () {
      final p = plan([
        const ['الاسم'],
        const ['صنف'],
      ], units: const []);
      expect(p.fileError, contains('وحدات'));
    });

    test('عناوين فقط بلا بيانات ← خطة فارغة سليمة', () {
      final p = plan([
        const ['الاسم', 'سعر البيع'],
      ]);
      expect(p.fileError, isNull);
      expect(p.rows, isEmpty);
      expect(p.isEmpty, isTrue);
      expect(p.validCount, 0);
    });
  });
}
