/// مخطط قاعدة البيانات (SQLite)
///
/// قواعد التصميم:
/// - جميع المبالغ المالية مخزنة كأعداد صحيحة بالـ "قرش" (1 جنيه = 100 قرش)
///   لتجنب أخطاء الكسور العشرية في الحسابات.
/// - جميع الكميات في جدول التشغيلات (batches) مخزنة بـ "الوحدة الصغرى"
///   (مثلاً: الشريط)، ويتم التحويل للوحدة الكبرى (العلبة) عبر
///   products.sub_units_per_unit
/// - التواريخ بصيغة ISO-8601 نصية: YYYY-MM-DD أو YYYY-MM-DD HH:MM:SS
abstract final class DbSchema {
  /// v1: الإصدار الأول
  /// v2: دعم خصم الأصناف (sale_items.discount_piasters + sales.items_discount_piasters)
  /// v3: المرتجعات (returns + return_items + sales.returned_piasters)
  /// v4: الورديات وحركات النقدية بالدرج (shifts + cash_movements)
  /// v5: ربط الفواتير والمرتجعات بالوردية (shift_id) + لقطة تكلفة البند وقت البيع
  ///     + فهارس الأداء للتقارير
  /// v6: تصنيفات دليل الأدوية المصرية (قطرة العين والأذن، المسالك البولية،
  ///     الغدة والهرمونات)
  ///
  /// ⚠️ قواعد كتابة الترحيلات (تُنفذ أيضاً عند الإنشاء الجديد — يجب أن تكون آمنة للتكرار):
  ///   - CREATE TABLE/INDEX دائماً مع IF NOT EXISTS
  ///   - ALTER TABLE ... ADD COLUMN يتخطاها المنفذ تلقائياً إن كان العمود موجوداً
  ///   - INSERT دائماً OR IGNORE ، و UPDATE للتعبئة يجب أن يكون شرطياً (WHERE ... IS NULL)
  ///   - لا تعدّل أبداً ترحيلاً سبق إصداره — أضف إصداراً جديداً
  /// v12: دعم خصم بنود المشتريات وإجمالي الفاتورة وتصفير الباركود الافتراضي
  /// v13: حفظ الأرقام السرية المشفرة للمطور + تواريخ الترخيص المؤقت
  /// v14: دعم صور الأدوية (image_path) + سعر مخصص لبيع الشريط (sub_unit_price_piasters)
  /// v15: تحويل تلقائي شامل لأي علبة أدوية لتباع بالشريط تلقائياً وتحديد عدد الشرائط الذكي
  static const int version = 15;

  /// ترحيلات الإصدارات — المفتاح = رقم الإصدار الجديد
  static const Map<int, List<String>> migrations = {
    2: [
      'ALTER TABLE sale_items ADD COLUMN discount_piasters INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE sales ADD COLUMN items_discount_piasters INTEGER NOT NULL DEFAULT 0',
    ],
    3: [
      'ALTER TABLE sales ADD COLUMN returned_piasters INTEGER NOT NULL DEFAULT 0',
      _createReturns,
      _createReturnItems,
      ..._returnsIndexes,
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('return_window_days', '14')",
    ],
    4: [
      _createShifts,
      _createCashMovements,
      ..._shiftsIndexes,
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('require_open_shift', '1')",
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('receipt_format', 'roll80')",
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('auto_print_after_sale', '0')",
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('auto_backup', '1')",
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('tax_number', '')",
      "INSERT OR IGNORE INTO settings (key, value) VALUES ('commercial_register', '')",
    ],
    5: [
      // ربط مباشر بالوردية بدل المطابقة بالوقت (التوقيت الصيفي في مصر يكرر ساعة كل أكتوبر)
      'ALTER TABLE sales ADD COLUMN shift_id INTEGER',
      'ALTER TABLE returns ADD COLUMN shift_id INTEGER',
      // تكلفة البند وقت البيع (إعادة استلام نفس التشغيلة بتكلفة جديدة لا تغيّر أرباح الماضي)
      'ALTER TABLE sale_items ADD COLUMN cost_piasters INTEGER',
      // تعبئة البيانات القديمة (أفضل تقدير بالوقت — مرة واحدة فقط)
      '''
      UPDATE sales SET shift_id = (
        SELECT sh.id FROM shifts sh
        WHERE sales.created_at >= sh.opened_at
          AND sales.created_at <= COALESCE(sh.closed_at, '9999-12-31 23:59:59')
        ORDER BY sh.id DESC LIMIT 1)
      WHERE shift_id IS NULL
      ''',
      '''
      UPDATE returns SET shift_id = (
        SELECT sh.id FROM shifts sh
        WHERE returns.created_at >= sh.opened_at
          AND returns.created_at <= COALESCE(sh.closed_at, '9999-12-31 23:59:59')
        ORDER BY sh.id DESC LIMIT 1)
      WHERE shift_id IS NULL
      ''',
      '''
      UPDATE sale_items SET cost_piasters = (
        SELECT CAST(ROUND(sale_items.quantity * 1.0 * b.cost_piasters / MAX(p.sub_units_per_unit, 1)) AS INTEGER)
        FROM batches b JOIN products p ON p.id = b.product_id
        WHERE b.id = sale_items.batch_id)
      WHERE cost_piasters IS NULL
      ''',
      'CREATE INDEX IF NOT EXISTS idx_sales_shift         ON sales(shift_id)',
      'CREATE INDEX IF NOT EXISTS idx_returns_shift       ON returns(shift_id)',
      // فهارس تعبيرية تطابق date(created_at) في استعلامات التقارير حرفياً
      'CREATE INDEX IF NOT EXISTS idx_sales_day           ON sales(date(created_at))',
      'CREATE INDEX IF NOT EXISTS idx_returns_day         ON returns(date(created_at))',
      'CREATE INDEX IF NOT EXISTS idx_sale_items_product  ON sale_items(product_id)',
      'CREATE INDEX IF NOT EXISTS idx_sale_items_batch    ON sale_items(batch_id)',
      'CREATE INDEX IF NOT EXISTS idx_return_items_product ON return_items(product_id)',
    ],
    6: [
      // تصنيفات دليل الأدوية — تُضاف لقواعد موجودة (INSERT OR IGNORE آمن للتكرار)
      "INSERT OR IGNORE INTO $categories (name, color, sort_order) VALUES ('قطرة العين والأذن', 1, 11)",
      "INSERT OR IGNORE INTO $categories (name, color, sort_order) VALUES ('أدوية المسالك البولية', 7, 12)",
      "INSERT OR IGNORE INTO $categories (name, color, sort_order) VALUES ('أدوية الغدة والهرمونات', 5, 13)",
    ],
    7: [
      // فواتير المشتريات + مدفوعات الموردين + مرتجعات الموردين
      _createPurchaseInvoices,
      _createPurchaseItems,
      _createSupplierPayments,
      _createSupplierReturns,
      ..._purchasesIndexes,
      // إعادة بناء حركات المخزون لإضافة نوع «مرتجع مورد» إلى قيد CHECK
      '''
      CREATE TABLE IF NOT EXISTS ${stockMovements}_v7 (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id  INTEGER NOT NULL REFERENCES $products(id) ON DELETE CASCADE,
        batch_id    INTEGER REFERENCES $batches(id) ON DELETE SET NULL,
        type        TEXT    NOT NULL
                    CHECK (type IN ('purchase','sale','return','adjustment','expired','supplier_return')),
        quantity    INTEGER NOT NULL,
        reference   TEXT,
        created_at  TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
      )
      ''',
      '''
      INSERT OR IGNORE INTO ${stockMovements}_v7
        (id, product_id, batch_id, type, quantity, reference, created_at)
      SELECT id, product_id, batch_id, type, quantity, reference, created_at
      FROM $stockMovements
      ''',
      'DROP TABLE $stockMovements',
      'ALTER TABLE ${stockMovements}_v7 RENAME TO $stockMovements',
      'CREATE INDEX IF NOT EXISTS idx_movements_product ON $stockMovements(product_id, created_at)',
    ],
    8: [
      _createCustomers,
      _createCustomerLedger,
      // ربط الفاتورة بالعميل + الجزء الآجل منها (بدون تغيير قيد payment_method)
      'ALTER TABLE $sales ADD COLUMN customer_id INTEGER REFERENCES $customers(id)',
      'ALTER TABLE $sales ADD COLUMN credit_piasters INTEGER NOT NULL DEFAULT 0',
      // مرتجع يخصم من مديونية العميل بدل رد نقدي من الدرج
      'ALTER TABLE $returns ADD COLUMN credit_refund_piasters INTEGER NOT NULL DEFAULT 0',
      ..._customersIndexes,
      "INSERT OR IGNORE INTO $settings (key, value) VALUES ('enforce_credit_limit', '1')",
    ],
    9: [
      _createHeldCarts,
      'CREATE INDEX IF NOT EXISTS idx_held_carts_created ON $heldCarts(created_at)',
    ],
    10: [
      _createUsers,
      _createAuditLog,
      ..._usersIndexes,
      "INSERT OR IGNORE INTO $settings (key, value) VALUES ('require_login', '0')",
    ],
    11: [
      "INSERT OR IGNORE INTO $settings (key, value) VALUES ('theme_mode', 'dark')",
      "INSERT OR IGNORE INTO $settings (key, value) VALUES ('backup_after_each_operation', '0')",
    ],
    12: [
      'ALTER TABLE $purchaseItems ADD COLUMN discount_percent REAL NOT NULL DEFAULT 0',
      'ALTER TABLE $purchaseInvoices ADD COLUMN discount_piasters INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE $purchaseInvoices ADD COLUMN subtotal_piasters INTEGER NOT NULL DEFAULT 0',
      'UPDATE $products SET barcode = NULL WHERE barcode LIKE \'62210000000%\'',
    ],
    13: [
      'ALTER TABLE $users ADD COLUMN pin_encrypted TEXT',
      "INSERT OR IGNORE INTO $settings (key, value) VALUES ('license_expires_at', '')",
      "INSERT OR IGNORE INTO $settings (key, value) VALUES ('license_last_seen', '')",
    ],
    14: [
      'ALTER TABLE $products ADD COLUMN image_path TEXT',
      'ALTER TABLE $products ADD COLUMN sub_unit_price_piasters INTEGER',
      'DROP VIEW IF EXISTS $vProductStock',
      _createVProductStock,
    ],
    15: [
      // 1. تعيين الوحدة الصغرى (شريط) والسماح بالبيع بالتجزئة لأي صنف وحدته الكبرى علبة
      '''
      UPDATE $products
      SET sub_unit_id = (SELECT id FROM $units WHERE name = 'شريط' LIMIT 1),
          allow_sub_unit_sale = 1
      WHERE unit_id = (SELECT id FROM $units WHERE name = 'علبة' LIMIT 1)
        AND (sub_unit_id IS NULL OR allow_sub_unit_sale = 0);
      ''',
      // 2. ضبط عدد الشرائط = 3 للأصناف التي تحتوي على 3 شرائط أو 30 قرص أو 21 قرص
      '''
      UPDATE $products
      SET sub_units_per_unit = 3
      WHERE unit_id = (SELECT id FROM $units WHERE name = 'علبة' LIMIT 1)
        AND (sub_units_per_unit <= 1)
        AND (name LIKE '%30%' OR name LIKE '%3 شريط%' OR name LIKE '%3 شرائط%' OR name LIKE '%21%' OR name LIKE '%15%');
      ''',
      // 3. ضبط عدد الشرائط = 4 للأصناف التي تحتوي على 4 شرائط أو 40 قرص
      '''
      UPDATE $products
      SET sub_units_per_unit = 4
      WHERE unit_id = (SELECT id FROM $units WHERE name = 'علبة' LIMIT 1)
        AND (sub_units_per_unit <= 1)
        AND (name LIKE '%40%' OR name LIKE '%4 شريط%' OR name LIKE '%4 شرائط%');
      ''',
      // 4. ضبط شريطين كافتراضي قياسي لجميع العلب الأخرى التي لم يُحدد عدد شرائطها
      '''
      UPDATE $products
      SET sub_units_per_unit = 2
      WHERE unit_id = (SELECT id FROM $units WHERE name = 'علبة' LIMIT 1)
        AND (sub_units_per_unit <= 1);
      ''',
      'DROP VIEW IF EXISTS $vProductStock',
      _createVProductStock,
    ],
  };

  static const String shifts = 'shifts';
  static const String cashMovements = 'cash_movements';

  /// الورديات — وردية واحدة مفتوحة فقط في أي وقت (فهرس فريد جزئي)
  static const String _createShifts =
      '''
    CREATE TABLE IF NOT EXISTS $shifts (
      id                     INTEGER PRIMARY KEY AUTOINCREMENT,
      shift_number           TEXT    NOT NULL UNIQUE,          -- SH-20250115-01
      cashier_name           TEXT    NOT NULL,
      opened_at              TEXT    NOT NULL,
      closed_at              TEXT,
      opening_cash_piasters  INTEGER NOT NULL DEFAULT 0 CHECK (opening_cash_piasters >= 0),
      expected_cash_piasters INTEGER,
      counted_cash_piasters  INTEGER,
      difference_piasters    INTEGER,                          -- موجب = زيادة ، سالب = عجز
      sales_piasters         INTEGER,                          -- لقطة عند الإغلاق
      refunds_piasters       INTEGER,
      invoices_count         INTEGER,
      notes                  TEXT,
      status                 TEXT    NOT NULL DEFAULT 'open' CHECK (status IN ('open','closed'))
    )
  ''';

  /// الإيداعات والمسحوبات النقدية أثناء الوردية (فكة، مصروفات، دفع لمورد ...)
  static const String _createCashMovements =
      '''
    CREATE TABLE IF NOT EXISTS $cashMovements (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      shift_id         INTEGER NOT NULL REFERENCES $shifts(id) ON DELETE CASCADE,
      type             TEXT    NOT NULL CHECK (type IN ('in','out')),
      amount_piasters  INTEGER NOT NULL CHECK (amount_piasters > 0),
      reason           TEXT    NOT NULL,
      created_at       TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  static const List<String> _shiftsIndexes = [
    "CREATE UNIQUE INDEX IF NOT EXISTS idx_shifts_single_open ON $shifts(status) WHERE status = 'open'",
    'CREATE INDEX IF NOT EXISTS idx_shifts_opened        ON $shifts(opened_at)',
    'CREATE INDEX IF NOT EXISTS idx_cash_movements_shift ON $cashMovements(shift_id)',
  ];

  static const String returns = 'returns';
  static const String returnItems = 'return_items';

  /// إيصالات المرتجع — كل مرتجع مرتبط بفاتورة بيع أصلية
  static const String _createReturns =
      '''
    CREATE TABLE IF NOT EXISTS $returns (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      return_number    TEXT    NOT NULL UNIQUE,              -- RET-20250115-0001
      sale_id          INTEGER NOT NULL REFERENCES $sales(id),
      refund_piasters  INTEGER NOT NULL CHECK (refund_piasters >= 0),
      refund_method    TEXT    NOT NULL DEFAULT 'cash'
                       CHECK (refund_method IN ('cash','card','wallet')),
      credit_refund_piasters INTEGER NOT NULL DEFAULT 0,   -- خُصم من مديونية العميل
      reason           TEXT,
      notes            TEXT,
      created_at       TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  /// بنود المرتجع — مرتبطة ببند البيع (وبالتالي بالتشغيلة الأصلية)
  static const String _createReturnItems =
      '''
    CREATE TABLE IF NOT EXISTS $returnItems (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id        INTEGER NOT NULL REFERENCES $returns(id) ON DELETE CASCADE,
      sale_item_id     INTEGER NOT NULL REFERENCES $saleItems(id),
      product_id       INTEGER NOT NULL REFERENCES $products(id),
      batch_id         INTEGER NOT NULL REFERENCES $batches(id),
      quantity         INTEGER NOT NULL CHECK (quantity > 0),   -- بالوحدة الصغرى
      refund_piasters  INTEGER NOT NULL,
      restocked        INTEGER NOT NULL DEFAULT 1                -- 0 = تالف لم يُعد للمخزون
    )
  ''';

  static const List<String> _returnsIndexes = [
    'CREATE INDEX IF NOT EXISTS idx_returns_sale        ON $returns(sale_id)',
    'CREATE INDEX IF NOT EXISTS idx_returns_created     ON $returns(created_at)',
    'CREATE INDEX IF NOT EXISTS idx_return_items_line   ON $returnItems(sale_item_id)',
    'CREATE INDEX IF NOT EXISTS idx_return_items_return ON $returnItems(return_id)',
  ];

  // ---------------------------------------------------------------------------
  // فواتير المشتريات والموردون (v7)
  // ---------------------------------------------------------------------------

  /// رأس فاتورة مشتريات من المورد — تجمع عدة أصناف/تشغيلات في مستند واحد.
  static const String _createPurchaseInvoices =
      '''
    CREATE TABLE IF NOT EXISTS $purchaseInvoices (
      id                 INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_number     TEXT    NOT NULL,
      supplier_id        INTEGER REFERENCES $suppliers(id) ON DELETE SET NULL,
      invoice_date       TEXT    NOT NULL,
      subtotal_piasters  INTEGER NOT NULL DEFAULT 0 CHECK (subtotal_piasters >= 0),
      discount_piasters  INTEGER NOT NULL DEFAULT 0 CHECK (discount_piasters >= 0),
      total_piasters     INTEGER NOT NULL DEFAULT 0 CHECK (total_piasters >= 0),
      paid_piasters      INTEGER NOT NULL DEFAULT 0 CHECK (paid_piasters >= 0),
      notes              TEXT,
      created_at         TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  /// بنود الفاتورة — كل بند مرتبط بتشغيلة أنشئت/دُمجت عند الاستلام.
  static const String _createPurchaseItems =
      '''
    CREATE TABLE IF NOT EXISTS $purchaseItems (
      id                  INTEGER PRIMARY KEY AUTOINCREMENT,
      purchase_invoice_id INTEGER NOT NULL REFERENCES $purchaseInvoices(id) ON DELETE CASCADE,
      product_id          INTEGER NOT NULL REFERENCES $products(id),
      batch_id            INTEGER REFERENCES $batches(id) ON DELETE SET NULL,
      batch_number        TEXT    NOT NULL,
      expiry_date         TEXT    NOT NULL,
      quantity            INTEGER NOT NULL CHECK (quantity > 0),   -- بالوحدة الصغرى
      bonus_quantity      INTEGER NOT NULL DEFAULT 0,               -- بونص مجاني
      discount_percent    REAL    NOT NULL DEFAULT 0,               -- نسبة الخصم %
      cost_piasters       INTEGER NOT NULL CHECK (cost_piasters >= 0)  -- للوحدة الكبرى
    )
  ''';

  /// دفعة مسددة للمورد (نقدي/تحويل) — تُخصم من رصيده.
  static const String _createSupplierPayments =
      '''
    CREATE TABLE IF NOT EXISTS $supplierPayments (
      id             INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id    INTEGER NOT NULL REFERENCES $suppliers(id) ON DELETE CASCADE,
      amount_piasters INTEGER NOT NULL CHECK (amount_piasters > 0),
      method         TEXT NOT NULL DEFAULT 'cash'
                     CHECK (method IN ('cash','transfer','check')),
      note           TEXT,
      paid_at        TEXT NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  /// مرتجع إلى المورد (بضاعة منتهية/تالفة) — يُخصم من رصيد المورد ويُخرج من المخزون.
  static const String _createSupplierReturns =
      '''
    CREATE TABLE IF NOT EXISTS $supplierReturns (
      id              INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id     INTEGER REFERENCES $suppliers(id) ON DELETE SET NULL,
      product_id      INTEGER NOT NULL REFERENCES $products(id),
      batch_id        INTEGER NOT NULL REFERENCES $batches(id),
      quantity        INTEGER NOT NULL CHECK (quantity > 0),   -- بالوحدة الصغرى
      amount_piasters INTEGER NOT NULL DEFAULT 0 CHECK (amount_piasters >= 0),
      reason          TEXT,
      created_at      TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  static const List<String> _purchasesIndexes = [
    'CREATE INDEX IF NOT EXISTS idx_purchases_supplier ON $purchaseInvoices(supplier_id, invoice_date)',
    'CREATE INDEX IF NOT EXISTS idx_purchase_items_inv ON $purchaseItems(purchase_invoice_id)',
    'CREATE INDEX IF NOT EXISTS idx_purchase_items_prd ON $purchaseItems(product_id)',
    'CREATE INDEX IF NOT EXISTS idx_supplier_payments  ON $supplierPayments(supplier_id, paid_at)',
    'CREATE INDEX IF NOT EXISTS idx_supplier_returns   ON $supplierReturns(supplier_id, created_at)',
  ];

  // ---------------------------------------------------------------------------
  // العملاء والبيع الآجل (v8)
  // ---------------------------------------------------------------------------

  /// عميل الصيدلية — البيع الآجل مرتبط به، وله حد ائتمان اختياري.
  static const String _createCustomers =
      '''
    CREATE TABLE IF NOT EXISTS $customers (
      id                   INTEGER PRIMARY KEY AUTOINCREMENT,
      name                 TEXT    NOT NULL UNIQUE,
      phone                TEXT,
      address              TEXT,
      credit_limit_piasters INTEGER NOT NULL DEFAULT 0
                           CHECK (credit_limit_piasters >= 0),  -- 0 = بلا حد
      notes                TEXT,
      is_active            INTEGER NOT NULL DEFAULT 1,
      created_at           TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  /// دفتر حساب العميل — كل حركة بمبلغ موقّع:
  /// موجب = زادت مديونيته (فاتورة آجلة)، سالب = سدّد أو رُدّ له.
  static const String _createCustomerLedger =
      '''
    CREATE TABLE IF NOT EXISTS $customerLedger (
      id              INTEGER PRIMARY KEY AUTOINCREMENT,
      customer_id     INTEGER NOT NULL REFERENCES $customers(id) ON DELETE CASCADE,
      kind            TEXT    NOT NULL
                      CHECK (kind IN ('sale','payment','return','adjustment')),
      amount_piasters INTEGER NOT NULL,       -- + مديونية / − سداد
      reference       TEXT,
      note            TEXT,
      created_at      TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  static const List<String> _customersIndexes = [
    'CREATE INDEX IF NOT EXISTS idx_customers_name ON $customers(name)',
    'CREATE INDEX IF NOT EXISTS idx_customer_ledger_cust ON $customerLedger(customer_id, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_sales_customer ON $sales(customer_id)',
  ];

  // ---------------------------------------------------------------------------
  // الفواتير المعلّقة (v9) — استكمال البيع لاحقًا
  // ---------------------------------------------------------------------------

  static const String _createHeldCarts =
      '''
    CREATE TABLE IF NOT EXISTS $heldCarts (
      id              INTEGER PRIMARY KEY AUTOINCREMENT,
      label           TEXT    NOT NULL,
      customer_name   TEXT,
      items_json      TEXT    NOT NULL,
      total_piasters  INTEGER NOT NULL DEFAULT 0,
      item_count      INTEGER NOT NULL DEFAULT 0,
      created_at      TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  // ---------------------------------------------------------------------------
  // المستخدمون وسجل التدقيق (v10)
  // ---------------------------------------------------------------------------

  /// مستخدم النظام — الرقم السري مُخزَّن كبصمة SHA-256 بملح عشوائي لكل مستخدم.
  static const String _createUsers =
      '''
    CREATE TABLE IF NOT EXISTS $users (
      id            INTEGER PRIMARY KEY AUTOINCREMENT,
      name          TEXT    NOT NULL UNIQUE,
      pin_hash      TEXT    NOT NULL,
      pin_salt      TEXT    NOT NULL,
      pin_encrypted TEXT,
      role          TEXT    NOT NULL DEFAULT 'cashier'
                    CHECK (role IN ('admin','manager','cashier')),
      is_active     INTEGER NOT NULL DEFAULT 1,
      last_login_at TEXT,
      created_at    TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  /// كل عملية حساسة تُسجَّل هنا: من فعلها، وماذا، وأي سجل تأثر.
  static const String _createAuditLog =
      '''
    CREATE TABLE IF NOT EXISTS $auditLog (
      id         INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id    INTEGER,
      user_name  TEXT,
      action     TEXT    NOT NULL,
      entity     TEXT,
      entity_id  INTEGER,
      details    TEXT,
      created_at TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
  ''';

  static const List<String> _usersIndexes = [
    'CREATE INDEX IF NOT EXISTS idx_audit_created ON $auditLog(created_at)',
    'CREATE INDEX IF NOT EXISTS idx_audit_user ON $auditLog(user_id)',
    'CREATE INDEX IF NOT EXISTS idx_audit_action ON $auditLog(action)',
  ];

  // ---------------------------------------------------------------------------
  // أسماء الجداول
  // ---------------------------------------------------------------------------
  static const String categories = 'categories';
  static const String units = 'units';
  static const String suppliers = 'suppliers';
  static const String products = 'products';
  static const String batches = 'batches';
  static const String sales = 'sales';
  static const String saleItems = 'sale_items';
  static const String stockMovements = 'stock_movements';
  static const String settings = 'settings';
  static const String vProductStock = 'v_product_stock';
  static const String purchaseInvoices = 'purchase_invoices';
  static const String purchaseItems = 'purchase_items';
  static const String supplierPayments = 'supplier_payments';
  static const String supplierReturns = 'supplier_returns';
  static const String customers = 'customers';
  static const String customerLedger = 'customer_ledger';
  static const String heldCarts = 'held_carts';
  static const String users = 'users';
  static const String auditLog = 'audit_log';

  // ---------------------------------------------------------------------------
  // جمل الإنشاء — تنفذ بالترتيب
  // ---------------------------------------------------------------------------
  static const List<String> createStatements = [
    // التصنيفات الدوائية
    '''
    CREATE TABLE $categories (
      id          INTEGER PRIMARY KEY AUTOINCREMENT,
      name        TEXT    NOT NULL UNIQUE,
      color       INTEGER,
      sort_order  INTEGER NOT NULL DEFAULT 0,
      created_at  TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
    ''',

    // وحدات القياس (علبة، شريط، أمبول، زجاجة ...)
    '''
    CREATE TABLE $units (
      id      INTEGER PRIMARY KEY AUTOINCREMENT,
      name    TEXT NOT NULL UNIQUE
    )
    ''',

    // الموردين / شركات التوزيع
    '''
    CREATE TABLE $suppliers (
      id          INTEGER PRIMARY KEY AUTOINCREMENT,
      name        TEXT NOT NULL UNIQUE,
      phone       TEXT,
      address     TEXT,
      created_at  TEXT NOT NULL DEFAULT (datetime('now','localtime'))
    )
    ''',

    // الأصناف
    '''
    CREATE TABLE $products (
      id                     INTEGER PRIMARY KEY AUTOINCREMENT,
      barcode                TEXT UNIQUE,
      name                   TEXT    NOT NULL,              -- الاسم التجاري
      generic_name           TEXT,                          -- المادة الفعالة
      manufacturer           TEXT,                          -- الشركة المنتجة
      category_id            INTEGER REFERENCES $categories(id) ON DELETE SET NULL,
      unit_id                INTEGER NOT NULL REFERENCES $units(id),  -- الوحدة الكبرى
      sub_unit_id            INTEGER REFERENCES $units(id),           -- الوحدة الصغرى
      sub_units_per_unit     INTEGER NOT NULL DEFAULT 1 CHECK (sub_units_per_unit >= 1),
      sell_price_piasters    INTEGER NOT NULL DEFAULT 0 CHECK (sell_price_piasters >= 0),
      allow_sub_unit_sale    INTEGER NOT NULL DEFAULT 0,    -- السماح ببيع الشريط
      reorder_level          INTEGER NOT NULL DEFAULT 0,    -- حد إعادة الطلب (بالوحدة الصغرى)
      requires_prescription  INTEGER NOT NULL DEFAULT 0,    -- يصرف بروشتة
      sub_unit_price_piasters INTEGER,                       -- سعر بيع الوحدة الصغرى (الشريط) المخصص
      image_path             TEXT,                          -- مسار أو رابط صورة الصنف
      is_active              INTEGER NOT NULL DEFAULT 1,
      created_at             TEXT NOT NULL DEFAULT (datetime('now','localtime')),
      updated_at             TEXT NOT NULL DEFAULT (datetime('now','localtime'))
    )
    ''',

    // التشغيلات (الدفعات) — أساس منطق FEFO
    '''
    CREATE TABLE $batches (
      id                INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id        INTEGER NOT NULL REFERENCES $products(id) ON DELETE CASCADE,
      supplier_id       INTEGER REFERENCES $suppliers(id) ON DELETE SET NULL,
      batch_number      TEXT    NOT NULL,
      expiry_date       TEXT    NOT NULL,                     -- YYYY-MM-DD
      quantity          INTEGER NOT NULL DEFAULT 0 CHECK (quantity >= 0),  -- بالوحدة الصغرى
      initial_quantity  INTEGER NOT NULL DEFAULT 0,
      cost_piasters     INTEGER NOT NULL DEFAULT 0,           -- تكلفة الوحدة الكبرى
      received_at       TEXT    NOT NULL DEFAULT (date('now','localtime')),
      UNIQUE (product_id, batch_number)
    )
    ''',

    // فواتير البيع
    '''
    CREATE TABLE $sales (
      id                 INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_number     TEXT    NOT NULL UNIQUE,
      subtotal_piasters  INTEGER NOT NULL,                 -- الإجمالي قبل أي خصم
      items_discount_piasters INTEGER NOT NULL DEFAULT 0,  -- مجموع خصومات الأصناف
      discount_piasters  INTEGER NOT NULL DEFAULT 0,       -- خصم الفاتورة الإضافي
      total_piasters     INTEGER NOT NULL,
      paid_piasters      INTEGER NOT NULL,
      change_piasters    INTEGER NOT NULL DEFAULT 0,
      returned_piasters  INTEGER NOT NULL DEFAULT 0,       -- مجموع ما رُدّ للعميل
      payment_method     TEXT    NOT NULL DEFAULT 'cash'
                         CHECK (payment_method IN ('cash','card','wallet')),
      customer_id        INTEGER REFERENCES $customers(id),
      customer_name      TEXT,
      credit_piasters    INTEGER NOT NULL DEFAULT 0,       -- الجزء الآجل من الفاتورة
      notes              TEXT,
      status             TEXT    NOT NULL DEFAULT 'completed'
                         CHECK (status IN ('completed','returned')),
      created_at         TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
    ''',

    // بنود الفاتورة — بند لكل تشغيلة تم الصرف منها
    '''
    CREATE TABLE $saleItems (
      id                   INTEGER PRIMARY KEY AUTOINCREMENT,
      sale_id              INTEGER NOT NULL REFERENCES $sales(id) ON DELETE CASCADE,
      product_id           INTEGER NOT NULL REFERENCES $products(id),
      batch_id             INTEGER NOT NULL REFERENCES $batches(id),
      quantity             INTEGER NOT NULL CHECK (quantity > 0),   -- بالوحدة الصغرى
      unit_price_piasters  INTEGER NOT NULL,                        -- سعر الوحدة الصغرى
      discount_piasters    INTEGER NOT NULL DEFAULT 0,              -- نصيب البند من خصم الصنف
      line_total_piasters  INTEGER NOT NULL                         -- الصافي بعد الخصم
    )
    ''',

    // المرتجعات (v3)
    _createReturns,
    _createReturnItems,
    ..._returnsIndexes,

    // الورديات (v4)
    _createShifts,
    _createCashMovements,
    ..._shiftsIndexes,

    // حركات المخزون (سجل تدقيق كامل)
    '''
    CREATE TABLE $stockMovements (
      id          INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id  INTEGER NOT NULL REFERENCES $products(id) ON DELETE CASCADE,
      batch_id    INTEGER REFERENCES $batches(id) ON DELETE SET NULL,
      type        TEXT    NOT NULL
                  CHECK (type IN ('purchase','sale','return','adjustment','expired','supplier_return')),
      quantity    INTEGER NOT NULL,          -- موجب = وارد ، سالب = صادر
      reference   TEXT,
      created_at  TEXT    NOT NULL DEFAULT (datetime('now','localtime'))
    )
    ''',

    // المشتريات والموردون (v7)
    _createPurchaseInvoices,
    _createPurchaseItems,
    _createSupplierPayments,
    _createSupplierReturns,
    ..._purchasesIndexes,

    // العملاء والبيع الآجل (v8)
    _createCustomers,
    _createCustomerLedger,
    ..._customersIndexes,

    // الفواتير المعلّقة (v9)
    _createHeldCarts,

    // المستخدمون وسجل التدقيق (v10)
    _createUsers,
    _createAuditLog,
    ..._usersIndexes,

    // الإعدادات العامة (اسم الصيدلية، العنوان ...)
    '''
    CREATE TABLE $settings (
      key    TEXT PRIMARY KEY,
      value  TEXT
    )
    ''',

    // ---------------- الفهارس ----------------
    'CREATE INDEX idx_products_name     ON $products(name)',
    'CREATE INDEX idx_products_generic  ON $products(generic_name)',
    'CREATE INDEX idx_products_category ON $products(category_id)',
    // فهرس FEFO: يسرّع جلب التشغيلات حسب أقرب تاريخ انتهاء
    'CREATE INDEX idx_batches_fefo      ON $batches(product_id, expiry_date) WHERE quantity > 0',
    'CREATE INDEX idx_batches_expiry    ON $batches(expiry_date)',
    'CREATE INDEX idx_sales_created     ON $sales(created_at)',
    'CREATE INDEX idx_sale_items_sale   ON $saleItems(sale_id)',
    'CREATE INDEX idx_movements_product ON $stockMovements(product_id, created_at)',

    // ---------------- Trigger: تحديث updated_at تلقائياً ----------------
    '''
    CREATE TRIGGER trg_products_updated
    AFTER UPDATE ON $products
    FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
    BEGIN
      UPDATE $products SET updated_at = datetime('now','localtime') WHERE id = NEW.id;
    END
    ''',

    // ---------------- View: رصيد الأصناف المجمّع ----------------
    _createVProductStock,
  ];

  static const String _createVProductStock =
      '''
    CREATE VIEW $vProductStock AS
    SELECT
      p.*,
      c.name  AS category_name,
      c.color AS category_color,
      u.name  AS unit_name,
      su.name AS sub_unit_name,
      COALESCE(SUM(CASE WHEN b.expiry_date >= date('now','localtime') THEN b.quantity END), 0)
        AS sellable_quantity,
      COALESCE(SUM(CASE WHEN b.expiry_date <  date('now','localtime') THEN b.quantity END), 0)
        AS expired_quantity,
      MIN(CASE WHEN b.quantity > 0 AND b.expiry_date >= date('now','localtime')
               THEN b.expiry_date END)
        AS nearest_expiry,
      COUNT(CASE WHEN b.quantity > 0 THEN 1 END) AS active_batches
    FROM $products p
    LEFT JOIN $categories c ON c.id  = p.category_id
    LEFT JOIN $units      u ON u.id  = p.unit_id
    LEFT JOIN $units     su ON su.id = p.sub_unit_id
    LEFT JOIN $batches    b ON b.product_id = p.id
    GROUP BY p.id
  ''';
}
