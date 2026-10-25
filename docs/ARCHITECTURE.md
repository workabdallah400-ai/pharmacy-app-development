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
└── shared/                ويدجتس مشتركة + تصدير CSV
```

**اتجاه الاعتماد:** `presentation → application → domain`، والكل يصل إلى
`core/database` عبر مزود واحد (`databaseHelperProvider`). لا تستدعي الواجهة
`DatabaseHelper` مباشرة في عمليات الكتابة — استخدم `*Actions`.

### دليل الأدوية (بيانات ثابتة)

`assets/data/drug_catalog.json` ملف JSON (311 عنصرًا) بأسماء الأدوية الشائعة في
مصر: `ar`, `en`, `category`, `form`, `active`. يُحمَّل مرة واحدة عبر
`drugCatalogProvider` (rootBundle) ويُبنى فوقه `DrugCatalogIndex` في
`inventory/domain/drug_catalog.dart` — بحث متسامح مع التشكيل والهمزات
(تطبيع `normalizeDrugText`) ومرادفات عربية للمواد الفعالة. الدليل **لا يمثل
مخزونًا** ولا يُدرج أي صنف تلقائيًا في قاعدة البيانات؛ يُستخدم فقط لتعبئة نموذج
الصنف. إعادة التوليد: `py tool/_gen_catalog.py` (يتحقق من عدم تكرار الأسماء).

## 2) مخطط قاعدة البيانات (v6)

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
| `sales` | `invoice_number`, `subtotal_piasters`, `discount_piasters`, `total_piasters`, `paid_piasters`, `change_piasters`, `payment_method`, `shift_id`, `returned_piasters` | مبالغ بالقرش |
| `sale_items` | `sale_id`, `product_id`, `batch_id`, `quantity`, `unit_price_piasters`, `cost_piasters` | `cost_piasters` **لقطة** وقت البيع |
| `returns` / `return_items` | `sale_id`, `reason`, `refund_piasters`, `is_damaged`, `shift_id` | الاسترداد تراكمي بدقة القرش |
| `stock_movements` | `product_id`, `batch_id`, `type`, `quantity`, `reason`, `created_at` | سجل تدقيق لكل تغيير |
| `shifts` | `cashier_name`, `opening_cash_piasters`, `opened_at`, `closed_at`, `counted_cash_piasters`, `difference_piasters` | وردية واحدة مفتوحة (فهرس فريد جزئي) |
| `cash_movements` | `shift_id`, `type`, `amount_piasters`, `reason` | إيداع/سحب/مرتجع نقدي |
| `settings` | `key`, `value` | إعدادات نصية بسيطة |

### العرض والفهارس

- `v_product_stock`: رصيد كل صنف + أقرب صلاحية + قيمة المخزون (مصدر شاشة المخزون والكاشير).
- فهارس FEFO: `idx_batches_fefo ON batches(product_id, expiry_date) WHERE quantity > 0`.
- فهارس تعبيرية لليوم: `idx_sales_day ON sales(date(created_at))`.
- `trg_products_updated`: يحدّث `updated_at` تلقائيًا.

## 3) قواعد لا يجوز كسرها

1. **المبالغ بالقرش** (`int`) — لا `double` في أي حساب مالي. استخدم `money_math.dart`.
2. **الكميات بوحدة الصرف الصغرى** — العلبة = `sub_units_per_unit`.
3. **FEFO**: الصرف من أقرب تشغيلة انتهاءً، والمنتهية لا تُباع.
4. **العملية المالية داخل Transaction واحدة** — التحقق داخل الـ Transaction لا في الواجهة.
5. **الترحيلات لا تُعدَّل بعد الإصدار** — أضف إصدارًا جديدًا آمنًا للتكرار.
6. **بعد أي كتابة**: `stockRevisionProvider.bump()` للمخزون،
   `shiftRevisionProvider.bump()` للورديات.

## 4) الترحيلات

| الإصدار | المحتوى |
|---|---|
| v1 | المخطط الأساسي |
| v2 | `sale_items.discount_piasters` + `sales.items_discount_piasters` |
| v3 | المرتجعات (`returns`, `return_items`, `sales.returned_piasters`) |
| v4 | الورديات والدرج (`shifts`, `cash_movements`) |
| v5 | `shift_id` على الفواتير والمرتجعات (توقيت صيفي آمن) |
| v6 | تصنيفات دليل الأدوية الثلاثة (قطرة العين والأذن، المسالك البولية، الغدة والهرمونات) |

قبل أي ترحيل يُنشأ نسخة أمان تلقائية: `pharmacy_before_migration_vN_*.db`.
فتح قاعدة من إصدار أحدث يُرفض برسالة عربية دون تعديل الملف.

## 5) الاختبارات

| الملف | يغطي |
|---|---|
| `test/pos_cart_test.dart` | السلة، الخصومات، توزيع الدفع |
| `test/inventory_test.dart` | الباركود، الصلاحية، الهامش، حالة الرصيد |
| `test/sales_returns_test.dart` | الاسترداد التراكمي وتوزيع خصم الفاتورة |
| `test/reports_shifts_test.dart` | السلاسل الزمنية، الدرج، الفئات النقدية |
| `test/tax_report_test.dart` | حساب الضريبة شامل/غير شامل والجمع الشهري |
| `test/drug_catalog_test.dart` | سلامة دليل الأدوية، تطبيع البحث العربي، المرادفات |
| `test/drug_catalog_dialog_test.dart` | بحث الدليل وفلتر التصنيف واختيار الصنف |
| `test/integration/database_flow_test.dart` | SQLite حقيقي: FEFO، Rollback، الترحيل، الاستعادة |
| `test/widgets_test.dart` | دخان الواجهات (تفتح الشاشات الرئيسية بلا استثناءات) |

```bash
flutter test                                   # الكل
flutter test test/integration                  # التكامل فقط
dart format --output=none --set-exit-if-changed lib test
flutter analyze
```
