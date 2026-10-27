# البنية التقنية — صيدليتي

> مرجع سريع للمطوّر: طبقات المشروع، مخطط قاعدة البيانات، وقواعد العمل الحرجة.

## 1) الطبقات

```
lib/
├── main.dart              نقطة الدخول: RTL + التعريب + الثيم + تهيئة النافذة والسجل
├── app/                   الهيكل (AppShell) والتوجيه الداخلي (NavigationNotifier)
├── core/                  البنية التحتية المشتركة
│   ├── database/          SQLite: المخطط + الترحيلات + الاستعلامات
│   ├── providers/         مزودات الجذر (قاعدة البيانات، الساعة، الإعدادات)
│   ├── theme/             الألوان والثيم (Material 3)
│   └── utils/             التنسيق، حساب المبالغ، السجل، حفظ النافذة
├── features/<module>/
│   ├── domain/            نماذج نقية + قواعد حسابية (قابلة للاختبار بلا Flutter)
│   ├── application/       Riverpod Notifiers + عمليات الكتابة والتحقق
│   └── presentation/      الشاشات والحوارات والويدجتس
└── shared/                ويدجتس مشتركة + تصدير Excel (.xlsx) واستيراده
```

**اتجاه الاعتماد:** `presentation → application → domain`، والكل يصل إلى
`core/database` عبر مزود واحد (`databaseHelperProvider`). لا تستدعي الواجهة
`DatabaseHelper` مباشرة في عمليات الكتابة — استخدم `*Actions`.

### دليل الأدوية (بيانات ثابتة)

`assets/data/drug_catalog.json` ملف JSON (311 عنصرًا) بأسماء الأدوية الشائعة في
مصر: `ar`, `en`, `category`, `form`, `active`. يُحمَّل مرة واحدة عبر
`drugCatalogProvider` (rootBundle) ويُبنى فوقه `DrugCatalogIndex` في
`inventory/domain/drug_catalog.dart` — بحث متسامح مع التشكيل والهمزات
(تطبيع `normalizeDrugText`) ومرادفات عربية للمواد الفعالة. إعادة التوليد:
`py tool/_gen_catalog.py` (يتحقق من عدم تكرار الأسماء).

الدليل نفسه **لا يمثل مخزونًا**، لكن يمكن تحويله إلى أصناف فعلية بطريقتين:

1. **من الواجهة** — زر «دليل الأدوية» في شريط المخزون يفتح
   `presentation/widgets/drug_catalog_import_dialog.dart`: اختيار تصنيف، معاينة
   `planCatalogImport` (العدد المضاف/المتخطى) ثم `InventoryActions.importCatalogEntries`.
2. **سطر أوامر** — `dart run tool/import_catalog.dart [--db PATH] [--dry-run]`
   لنفس المنطق على قاعدة بيانات مغلقة (للدعم الفني والترحيل الجماعي).

قواعد الإدراج (`planCatalogImport` في `domain/drug_catalog.dart`):

- `sell_price_piasters = 0` و**لا تُنشأ تشغيلات** ← `sellable_quantity = 0`.
- `category_id` بالمطابقة الاسمية (يبقى `NULL` إن لم يوجد التصنيف).
- `unit_id` من `suggestedUnitName(form)` (أقراص/كبسولات ← علبة، شراب/قطرة ←
  زجاجة، كريم ← أنبوب، …) مع «علبة» كبديل.
- الأسماء الموجودة تُقارن بعد `normalizeDrugText` فتُتخطى، والاسم المكرر داخل
  الدليل لا يُدرج مرتين ⇒ **الاستيراد آمن للتكرار**.
- الإدراج دفعة واحدة في Transaction عبر `DatabaseHelper.insertProductsBulk`
  ثم `stockRevisionProvider.bump()`.
- طبقة الكاشير (`CartNotifier.addProduct`) ترفض أي صنف بـ
  `sell_price_piasters <= 0` أو `sellable_quantity = 0`، فلا تُباع أصناف
  الدليل مجانًا قبل التسعير والاستلام.

## 2) البحث والملفات (Excel)

- **تطبيع عربي واحد** في `core/utils/arabic_search.dart`: الهمزات (أ إ آ ← ا)،
  التاء المربوطة (ة ← ه)، الألف المقصورة (ى ← ي)، حذف التشكيل والتطويل،
  والأرقام الهندية/الفارسية ← إنجليزية. يستخدمه الفهرس والبحث واستيراد Excel.
- **فهرس FTS5** (`products_fts(product_id UNINDEXED, body)`) غير مرتبط برقم
  إصدار المخطط: يُنشأ ويُعاد بناؤه عند كل فتح (`_ensureSearchIndex`)، ويُحدَّث
  فورًا عند إضافة/تعديل صنف (`_indexProduct`)، ويُعاد بعد الاستيراد الجماعي.
  استعلام المستخدم يتحوّل إلى بادئات لكل كلمة مع `AND` (`buildFtsQuery`)، مع
  احتياطي `LIKE` للباركود الجزئي — وإن غاب FTS5 يعود كل البحث إلى `LIKE`.
- **Excel محلي بالكامل**: `shared/export/xlsx_export.dart` يبني حزمة OOXML
  (ZIP + XML عبر `archive` و`xml`) بورقة واحدة RTL ورأس مثبّت وتصفية تلقائية؛
  الأرقام العشرية تُكتب كخلايا رقمية والباركود كنص. `shared/import/xlsx_reader.dart`
  يقرأ أول ورقة (inline/shared strings + تواريخ حسب `numFmt`).
- **استيراد الأصناف**: التخطيط والتحقق في `inventory/domain/excel_import.dart`
  (`planExcelImport`) بلا واجهة، ثم `InventoryActions.importExcelRows` يضيف
  الصالح فقط برصيد صفر وبلا تشغيلات.

## 3) مخطط قاعدة البيانات (v10)

```mermaid
erDiagram
    categories ||--o{ products : "تصنيف"
    units      ||--o{ products : "وحدة"
    suppliers  ||--o{ batches  : "توريد"
    products   ||--o{ batches  : "تشغيلات"
    products   ||--o{ sale_items : "بنود"
    products   ||--o{ stock_movements : "حركات"
    batches    ||--o{ sale_items : "صرف FEFO"
    sales      ||--o{ sale_items : "بنود"
    sales      ||--o{ returns    : "مرتجعات"
    sale_items ||--o{ return_items : "بنود مرتجع"
    returns    ||--o{ return_items : "بنود"
    shifts     ||--o{ sales      : "وردية"
    shifts     ||--o{ returns    : "وردية"
    shifts     ||--o{ cash_movements : "درج"
    suppliers  ||--o{ purchase_invoices : "مشتريات"
    purchase_invoices ||--o{ purchase_items : "بنود"
    suppliers  ||--o{ supplier_payments : "دفعات"
    suppliers  ||--o{ supplier_returns : "مرتجعات"
    customers  ||--o{ sales      : "بيع آجل"
    customers  ||--o{ customer_ledger : "حساب"
    users      ||--o{ audit_log  : "تدقيق"
    products   ||--|| products_fts : "فهرس بحث"
    settings {
        TEXT key PK
        TEXT value
    }
```

### الجداول

| الجدول | أهم الأعمدة | ملاحظات |
|---|---|---|
| `products` | `barcode`, `name`, `generic_name`, `category_id`, `unit_id`, `sub_units_per_unit`, `cost_piasters`, `sell_price_piasters`, `is_active` | لا حذف — إيقاف فقط |
| `batches` | `product_id`, `supplier_id`, `batch_number`, `expiry_date`, `quantity`, `initial_quantity`, `cost_piasters`, `received_at` | الكمية بوحدة الصرف الصغرى |
| `sales` | `invoice_number`, `subtotal_piasters`, `discount_piasters`, `total_piasters`, `paid_piasters`, `change_piasters`, `payment_method`, `shift_id`, `returned_piasters`, `customer_id`, `credit_piasters` | مبالغ بالقرش؛ الآجل يُخزَّن كـ `cash` مع `paid = 0` |
| `sale_items` | `sale_id`, `product_id`, `batch_id`, `quantity`, `unit_price_piasters`, `cost_piasters` | `cost_piasters` **لقطة** وقت البيع |
| `returns` / `return_items` | `sale_id`, `reason`, `refund_piasters`, `is_damaged`, `shift_id`, `credit_refund_piasters` | الاسترداد تراكمي بدقة القرش؛ الجزء الآجل يُخصم من الحساب |
| `stock_movements` | `product_id`, `batch_id`, `type`, `quantity`, `reason`, `created_at` | سجل تدقيق لكل تغيير (`purchase`/`sale`/`return`/`adjustment`/`expired`/`supplier_return`) |
| `shifts` | `cashier_name`, `opening_cash_piasters`, `opened_at`, `closed_at`, `counted_cash_piasters`, `difference_piasters` | وردية واحدة مفتوحة (فهرس فريد جزئي) |
| `cash_movements` | `shift_id`, `type`, `amount_piasters`, `reason` | إيداع/سحب/مرتجع نقدي |
| `purchase_invoices` / `purchase_items` | `invoice_number`, `supplier_id`, `total_piasters`, `paid_piasters`, `batch_number`, `expiry_date`, `quantity`, `cost_piasters` | بند الشراء يُدمج في تشغيلة الصنف |
| `supplier_payments` / `supplier_returns` | `supplier_id`, `amount_piasters`, `method`, `batch_id`, `quantity` | رصيد المورد = مشتريات − دفعات − مرتجعات |
| `customers` / `customer_ledger` | `name`, `phone`, `credit_limit_piasters`, `kind`, `amount_piasters` | الرصيد موجب = مديونية على العميل |
| `held_carts` | `label`, `customer_name`, `items_json`, `total_piasters`, `item_count` | لقطات JSON تُعاد قراءتها بأسعار حية |
| `users` | `name`, `pin_hash`, `pin_salt`, `role`, `is_active` | PIN ببصمة SHA-256 وملح مستقل؛ الأدوار admin/manager/cashier (موظف) |
| `audit_log` | `user_id`, `user_name`, `action`, `entity`, `entity_id`, `details` | يُسجَّل عبر `recordAudit` باسم المستخدم الحالي |
| `products_fts` | `product_id UNINDEXED`, `body` | جدول FTS5 بلا إصدار؛ يُعاد بناؤه عند كل فتح |
| `settings` | `key`, `value` | إعدادات نصية بسيطة |

### العرض والفهارس

- `v_product_stock`: رصيد كل صنف + أقرب صلاحية + قيمة المخزون (مصدر شاشة المخزون والكاشير).
- فهارس FEFO: `idx_batches_fefo ON batches(product_id, expiry_date) WHERE quantity > 0`.
- فهارس تعبيرية لليوم: `idx_sales_day ON sales(date(created_at))`.
- `trg_products_updated`: يحدّث `updated_at` تلقائيًا.

## 4) قواعد لا يجوز كسرها

1. **المبالغ بالقرش** (`int`) — لا `double` في أي حساب مالي. استخدم `money_math.dart`.
2. **الكميات بوحدة الصرف الصغرى** — العلبة = `sub_units_per_unit`.
3. **FEFO**: الصرف من أقرب تشغيلة انتهاءً، والمنتهية لا تُباع.
4. **العملية المالية داخل Transaction واحدة** — التحقق داخل الـ Transaction لا في الواجهة.
5. **الترحيلات لا تُعدَّل بعد الإصدار** — أضف إصدارًا جديدًا آمنًا للتكرار.
6. **بعد أي كتابة**: `stockRevisionProvider.bump()` للمخزون،
   `shiftRevisionProvider.bump()` للورديات، `customerRevisionProvider.bump()`
   للعملاء، `heldCartsRevisionProvider.bump()` للسلات المعلّقة.
7. **رصيد المورد** = مجموع المشتريات − الدفعات − مرتجعات المشتريات، ويُحسب من
   الجداول لا من عمود مخزَّن.
8. **الآجل لا يمسّ الدرج**: `sales.payment_method` يبقى `cash`، والجزء الآجل في
   `credit_piasters`؛ كل تجميعات النقد تطرحه.
9. **كل عملية حساسة** تُسجَّل في `audit_log` عبر `recordAudit` (داخل المعاملة
   باستخدام `executor: txn`) — لا تُسجَّل الحركات بلا مستخدم.

## 5) الترحيلات

| الإصدار | المحتوى |
|---|---|
| v1 | المخطط الأساسي |
| v2 | `sale_items.discount_piasters` + `sales.items_discount_piasters` |
| v3 | المرتجعات (`returns`, `return_items`, `sales.returned_piasters`) |
| v4 | الورديات والدرج (`shifts`, `cash_movements`) |
| v5 | `shift_id` على الفواتير والمرتجعات (توقيت صيفي آمن) |
| v6 | تصنيفات دليل الأدوية الثلاثة (قطرة العين والأذن، المسالك البولية، الغدة والهرمونات) |
| v7 | المشتريات: `purchase_invoices`, `purchase_items`, `supplier_payments`, `supplier_returns` + إعادة بناء `stock_movements` لإضافة `supplier_return` |
| v8 | العملاء والآجل: `customers`, `customer_ledger`, `sales.customer_id`, `sales.credit_piasters`, `returns.credit_refund_piasters` |
| v9 | تعليق السلات: `held_carts` (عناصر JSON + الإجمالي والعدد) |
| v10 | المستخدمون والصلاحيات: `users` (PIN مُملَّح) و`audit_log` وإعداد `require_login` |
| v11 | إعدادات العرض: `theme_mode` (dark/light) و`backup_after_each_operation` |

قبل أي ترحيل يُنشأ نسخة أمان تلقائية: `pharmacy_before_migration_vN_*.db`.
فتح قاعدة من إصدار أحدث يُرفض برسالة عربية دون تعديل الملف.

### الصلاحيات والدخول (1.2)

- `AppPermission` تضم الآن `dashboard` و`pos` و`inventory` و`pricing` و`stocktake`
  و`purchasing` و`sales` و`reports` و`customers` و`manageUsers` وغيرها.
- `UserRole.manager` يملك كل الصلاحيات، و`UserRole.cashier` (يُعرض باسم
  «موظف») يملك `pos + inventory + discount` فقط.
- `AuthNotifier.load()` يجعل `loginRequired = activeUsers > 0`؛ أي أن الدخول
  إلزامي بمجرد وجود مستخدم نشط. إعداد `require_login` بقي في المخطط للتوافق
  فقط ولا يؤثر على المنطق. صفر مستخدمين = شاشة إنشاء حساب المدير.
- الحماية على طبقتين: `AppSection.visibleFor` / `SettingsSection.visibleFor`
  تخفي الشاشات، و`InventoryActions._require` ترفض العملية نفسها (أسعار، جرد،
  مشتريات، موردون) حتى لو نودي عليها برمجيًا. تعديل الموظف لصنف يُبقي
  `sell_price_piasters` الحالي كما هو، والصنف الجديد يُنشأ بسعر صفر.

### العرض (داكن/فاتح) والنسخ بعد كل عملية (1.3)

- `AppPalette` يحمل لوحة كاملة (خلفيات، أسطح، نصوص، حالات، تصنيفات) في نسختين:
  `AppPalette.dark` و`AppPalette.light`. `AppColors` يعرض كل لون كـ getter يقرأ
  اللوحة النشطة حسب `AppColors.brightness`، لذلك لا تحتاج الشاشات أي تعديل عند
  تبديل الوضع — يكفي إعادة بناء الجذر.
- `ThemeModeController` (`themeModeProvider`) يحفظ الاختيار في الذاكرة، و`main()`
  يقرأ `theme_mode` من الإعدادات قبل `runApp` ويضبط `AppColors.brightness`،
  و`PharmacyApp` يعيد ضبطها ويبني `theme: AppTheme.light` / `darkTheme`.
  `AppTheme._build(palette, brightness)` يبني الثيم من اللوحة مباشرة، لذلك بناء
  الثيمين لا يتأثر بالوضع العام.
- النسخ بعد كل عملية: `DatabaseHelper.recordAudit()` (نقطة الكتابة المركزية)
  ينادي `scheduleOperationBackup()`، الذي يجدول نسخة بعد
  `operationBackupDebounce` (3 ثوانٍ) لدمج العمليات المتتابعة. النسخة تُحفظ في
  `backups/operations/pharmacy_op_<stamp>.db` ويُحتفظ بآخر 30 مع تدوير.
  الإعداد يُقرأ عند بدء التشغيل وعند تغييره عبر `setSetting`، و`close()` يلغي
  أي مؤقّت معلّق.

## 6) الاختبارات
| الملف | يغطي |
|---|---|
| `test/pos_cart_test.dart` | السلة، الخصومات، توزيع الدفع |
| `test/inventory_test.dart` | الباركود، الصلاحية، الهامش، حالة الرصيد |
| `test/sales_returns_test.dart` | الاسترداد التراكمي وتوزيع خصم الفاتورة |
| `test/reports_shifts_test.dart` | السلاسل الزمنية، الدرج، الفئات النقدية |
| `test/tax_report_test.dart` | حساب الضريبة شامل/غير شامل والجمع الشهري |
| `test/drug_catalog_test.dart` | سلامة دليل الأدوية، تطبيع البحث العربي، المرادفات |
| `test/drug_catalog_dialog_test.dart` | بحث الدليل وفلتر التصنيف واختيار الصنف |
| `test/drug_catalog_import_dialog_test.dart` | معاينة الاستيراد، التخطي، وتعطيل الزر |
| `test/product_form_catalog_test.dart` | تعبئة نموذج الصنف من الدليل |
| `test/xlsx_test.dart` | بناء/قراءة `.xlsx`، النصوص المشتركة والتواريخ، التنسيق |
| `test/excel_import_test.dart` | تخطيط استيراد Excel: الأعمدة البديلة، التكرار، الأخطاء |
| `test/arabic_search_test.dart` | تطبيع النص العربي وبناء استعلام FTS5 |
| `test/startup_alerts_test.dart` | حصر المنتهي/قريب الانتهاء/منخفض الرصيد وترتيبه |
| `test/integration/database_flow_test.dart` | SQLite حقيقي: FEFO، Rollback، الترحيل، الاستعادة، المشتريات، الآجل، السلات، المستخدمون، Excel، FTS5 |
| `test/widgets_test.dart` | دخان الواجهات (تفتح الشاشات الرئيسية بلا استثناءات) |
| `test/theme_mode_test.dart` | لوحة الألوان، الثيم الفاتح/الداكن، تحويل وضع العرض |
| `test/operation_backup_test.dart` | النسخ بعد كل عملية: التفعيل، الدمج، التدوير |
| `test/login_gate_test.dart` | أول تشغيل، شاشة الدخول، الانتقال بعد الدخول |

```bash
flutter test                                   # الكل
flutter test test/integration                  # التكامل فقط
dart format --output=none --set-exit-if-changed lib test
flutter analyze
```
