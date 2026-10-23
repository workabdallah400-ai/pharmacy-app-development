// =============================================================================
//  طبقة بيانات التقارير والإحصائيات (امتداد على DatabaseHelper)
//  كل المبالغ بالقرش — والمرتجع يُحسب في يوم حدوثه (مثل شاشة الفواتير)
// =============================================================================

import 'database_helper.dart';
import 'db_schema.dart';

/// أعمدة الصنف المشتركة في تقارير الأداء
const String _productCols = '''
  p.id AS product_id, p.name, p.generic_name, p.sub_units_per_unit,
  c.name AS category_name, c.color AS category_color,
  u.name AS unit_name, su.name AS sub_unit_name
''';

const String _productJoins =
    '''
  LEFT JOIN ${DbSchema.categories} c  ON c.id  = p.category_id
  LEFT JOIN ${DbSchema.units}      u  ON u.id  = p.unit_id
  LEFT JOIN ${DbSchema.units}      su ON su.id = p.sub_unit_id
''';

typedef DailyRows = ({
  List<Map<String, Object?>> sales,
  List<Map<String, Object?>> refunds,
});
typedef PerformanceRows = ({
  List<Map<String, Object?>> sold,
  List<Map<String, Object?>> returned,
});

extension ReportsDao on DatabaseHelper {
  List<String> _range(DateTime from, DateTime to) => [
    DatabaseHelper.isoDate(from),
    DatabaseHelper.isoDate(to),
  ];

  /// المبيعات والمرتجعات مجمعة باليوم
  Future<DailyRows> dailyRows({
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await database;
    final range = _range(from, to);
    final sales = await db.rawQuery('''
      SELECT date(created_at) AS day, COUNT(*) AS invoices, COALESCE(SUM(total_piasters), 0) AS total
      FROM ${DbSchema.sales}
      WHERE date(created_at) BETWEEN ? AND ?
      GROUP BY day
      ''', range);
    final refunds = await db.rawQuery('''
      SELECT date(created_at) AS day, COALESCE(SUM(refund_piasters), 0) AS total
      FROM ${DbSchema.returns}
      WHERE date(created_at) BETWEEN ? AND ?
      GROUP BY day
      ''', range);
    return (sales: sales, refunds: refunds);
  }

  /// توزيع المبيعات على ساعات اليوم (ساعات الذروة)
  Future<List<Map<String, Object?>>> hourlyRows({
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await database;
    return db.rawQuery('''
      SELECT CAST(strftime('%H', created_at) AS INTEGER) AS hour,
             COUNT(*) AS invoices, COALESCE(SUM(total_piasters), 0) AS total
      FROM ${DbSchema.sales}
      WHERE date(created_at) BETWEEN ? AND ?
      GROUP BY hour
      ''', _range(from, to));
  }

  /// أداء الأصناف: المباع (الإيراد بعد نصيب البند من خصم الفاتورة + التكلفة من التشغيلة)
  /// والمرتجع (المسترد + تكلفة ما عاد للمخزون)
  Future<PerformanceRows> productPerformanceRows({
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await database;
    final range = _range(from, to);

    final sold = await db.rawQuery('''
      SELECT $_productCols,
        SUM(si.quantity) AS qty,
        SUM(CASE WHEN (s.subtotal_piasters - s.items_discount_piasters) > 0
             THEN si.line_total_piasters * 1.0 * s.total_piasters
                  / (s.subtotal_piasters - s.items_discount_piasters)
             ELSE 0 END) AS revenue,
        SUM(COALESCE(si.cost_piasters, si.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit)) AS cost,
        COUNT(DISTINCT si.sale_id) AS invoices
      FROM ${DbSchema.saleItems} si
      JOIN ${DbSchema.sales}    s ON s.id = si.sale_id
      JOIN ${DbSchema.products} p ON p.id = si.product_id
      JOIN ${DbSchema.batches}  b ON b.id = si.batch_id
      $_productJoins
      WHERE date(s.created_at) BETWEEN ? AND ?
      GROUP BY p.id
      ''', range);

    final returned = await db.rawQuery('''
      SELECT $_productCols,
        SUM(ri.quantity) AS qty,
        SUM(ri.refund_piasters) AS refund,
        SUM(CASE WHEN ri.restocked = 0 THEN 0
             WHEN si.cost_piasters IS NOT NULL AND si.quantity > 0
               THEN ri.quantity * 1.0 * si.cost_piasters / si.quantity
             ELSE ri.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit END) AS restocked_cost,
        SUM(CASE WHEN ri.restocked = 0 THEN ri.quantity ELSE 0 END) AS damaged_qty
      FROM ${DbSchema.returnItems} ri
      JOIN ${DbSchema.returns}   r  ON r.id  = ri.return_id
      JOIN ${DbSchema.saleItems} si ON si.id = ri.sale_item_id
      JOIN ${DbSchema.products} p ON p.id = ri.product_id
      JOIN ${DbSchema.batches}  b ON b.id = ri.batch_id
      $_productJoins
      WHERE date(r.created_at) BETWEEN ? AND ?
      GROUP BY p.id
      ''', range);
    return (sold: sold, returned: returned);
  }

  /// أصناف راكدة: بها رصيد صالح ولم تُبع منذ [idleDays] يوماً
  Future<List<Map<String, Object?>>> slowMoverRows({
    required int idleDays,
  }) async {
    final db = await database;
    final cutoff = DatabaseHelper.isoDate(
      DateTime.now().subtract(Duration(days: idleDays)),
    );
    return db.rawQuery(
      '''
      SELECT v.id, v.name, v.generic_name, v.category_name, v.category_color,
        v.sub_units_per_unit, v.unit_name, v.sub_unit_name,
        v.sellable_quantity, v.nearest_expiry,
        (SELECT COALESCE(SUM(b.quantity * 1.0 * b.cost_piasters / v.sub_units_per_unit), 0)
           FROM ${DbSchema.batches} b
          WHERE b.product_id = v.id AND b.quantity > 0
            AND b.expiry_date >= date('now','localtime')) AS stock_cost,
        (SELECT MAX(s.created_at)
           FROM ${DbSchema.saleItems} si JOIN ${DbSchema.sales} s ON s.id = si.sale_id
          WHERE si.product_id = v.id) AS last_sale
      FROM ${DbSchema.vProductStock} v
      WHERE v.is_active = 1 AND v.sellable_quantity > 0
        AND NOT EXISTS (
          SELECT 1 FROM ${DbSchema.saleItems} si JOIN ${DbSchema.sales} s ON s.id = si.sale_id
          WHERE si.product_id = v.id AND date(s.created_at) >= ?
        )
      ORDER BY stock_cost DESC
      ''',
      [cutoff],
    );
  }

  /// تقرير الصلاحية: التشغيلات التي بها رصيد وانتهت أو تنتهي خلال [withinDays]
  Future<List<Map<String, Object?>>> expiryRows({int withinDays = 180}) async {
    final db = await database;
    final limit = DatabaseHelper.isoDate(
      DateTime.now().add(Duration(days: withinDays)),
    );
    return db.rawQuery(
      '''
      SELECT b.id, b.batch_number, b.expiry_date, b.quantity, b.cost_piasters,
        p.id AS product_id, p.name AS product_name, p.sell_price_piasters, p.sub_units_per_unit,
        u.name AS unit_name, su.name AS sub_unit_name, sp.name AS supplier_name,
        CAST(julianday(b.expiry_date) - julianday(date('now','localtime')) AS INTEGER) AS days_left
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      LEFT JOIN ${DbSchema.units}     u  ON u.id  = p.unit_id
      LEFT JOIN ${DbSchema.units}     su ON su.id = p.sub_unit_id
      LEFT JOIN ${DbSchema.suppliers} sp ON sp.id = b.supplier_id
      WHERE b.quantity > 0 AND p.is_active = 1 AND b.expiry_date <= ?
      ORDER BY b.expiry_date
      ''',
      [limit],
    );
  }

  /// تقييم المخزون الصالح حسب التصنيف (بالتكلفة وبسعر الجمهور)
  Future<List<Map<String, Object?>>> valuationByCategoryRows() async {
    final db = await database;
    return db.rawQuery('''
      SELECT c.id AS category_id, c.name AS category_name, c.color AS category_color,
        COUNT(DISTINCT p.id) AS products,
        COALESCE(SUM(b.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit), 0) AS cost_value,
        COALESCE(SUM(b.quantity * 1.0 * p.sell_price_piasters / p.sub_units_per_unit), 0) AS retail_value
      FROM ${DbSchema.batches} b
      JOIN ${DbSchema.products} p ON p.id = b.product_id
      LEFT JOIN ${DbSchema.categories} c ON c.id = p.category_id
      WHERE b.quantity > 0 AND p.is_active = 1 AND b.expiry_date >= date('now','localtime')
      GROUP BY c.id
      ORDER BY cost_value DESC
    ''');
  }

  /// المرتجعات حسب السبب
  Future<List<Map<String, Object?>>> returnReasonRows({
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await database;
    return db.rawQuery('''
      SELECT reason, COUNT(*) AS count, COALESCE(SUM(refund_piasters), 0) AS total
      FROM ${DbSchema.returns}
      WHERE date(created_at) BETWEEN ? AND ?
      GROUP BY reason
      ORDER BY total DESC
      ''', _range(from, to));
  }
}
