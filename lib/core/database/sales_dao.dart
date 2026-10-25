// =============================================================================
//  طبقة بيانات المبيعات والمرتجعات (امتداد على DatabaseHelper)
//  - البحث في الفواتير وملخصات الفترات
//  - تفاصيل الفاتورة مع ما تم إرجاعه من كل بند
//  - تنفيذ المرتجع في Transaction واحدة مع إعادة الكمية لنفس التشغيلة
// =============================================================================

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'dart:math' as math;

import '../utils/money_math.dart';
import 'database_helper.dart';
import 'db_schema.dart';

const int maxSalesRows = 500;

int _int(Object? v) => (v as num?)?.round() ?? 0;

String? _clean(String? s) {
  final t = s?.trim() ?? '';
  return t.isEmpty ? null : t;
}

/// فلتر حالة الفاتورة
enum SaleStatusFilter {
  all('كل الحالات'),
  clean('بدون مرتجعات'),
  partial('مرتجع جزئي'),
  returned('مرتجعة بالكامل');

  const SaleStatusFilter(this.label);
  final String label;
}

/// بند مطلوب إرجاعه
class ReturnLineInput {
  const ReturnLineInput({
    required this.saleItemId,
    required this.quantity,
    this.restock = true,
  });

  final int saleItemId;

  /// بالوحدة الصغرى
  final int quantity;

  /// true = يعود للمخزون (لنفس التشغيلة) ، false = تالف لا يُعاد
  final bool restock;
}

/// نتيجة تنفيذ المرتجع
class ReturnResult {
  const ReturnResult({
    required this.returnId,
    required this.saleId,
    required this.returnNumber,
    required this.refundPiasters,
    required this.fullyReturned,
    required this.createdAt,
  });

  final int returnId;
  final int saleId;
  final String returnNumber;
  final int refundPiasters;

  /// هل أصبحت الفاتورة مرتجعة بالكامل؟
  final bool fullyReturned;
  final DateTime createdAt;
}

class ReturnException implements Exception {
  const ReturnException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// بيانات الفاتورة الخام من قاعدة البيانات
typedef SaleDetailsRaw = ({
  Map<String, Object?> sale,
  List<Map<String, Object?>> lines,
  List<Map<String, Object?>> returns,
  List<Map<String, Object?>> returnItems,
});

/// ملخص فترة (كل المبالغ بالقرش)
class SalesPeriodTotals {
  const SalesPeriodTotals({
    this.invoices = 0,
    this.grossPiasters = 0,
    this.discountPiasters = 0,
    this.salesPiasters = 0,
    this.cashSalesPiasters = 0,
    this.cardSalesPiasters = 0,
    this.walletSalesPiasters = 0,
    this.returnsCount = 0,
    this.refundPiasters = 0,
    this.cashRefundPiasters = 0,
    this.cogsPiasters = 0,
    this.returnedCogsPiasters = 0,
  });

  final int invoices;

  /// قبل أي خصم
  final int grossPiasters;
  final int discountPiasters;

  /// إجمالي الفواتير بعد الخصم
  final int salesPiasters;
  final int cashSalesPiasters;
  final int cardSalesPiasters;
  final int walletSalesPiasters;

  final int returnsCount;
  final int refundPiasters;
  final int cashRefundPiasters;

  /// تكلفة البضاعة المباعة / المرتجعة للمخزون
  final int cogsPiasters;
  final int returnedCogsPiasters;

  int get netPiasters => salesPiasters - refundPiasters;
  int get cashInDrawerPiasters => cashSalesPiasters - cashRefundPiasters;
  int get averageInvoicePiasters =>
      invoices == 0 ? 0 : salesPiasters ~/ invoices;

  /// الربح التقديري = صافي المبيعات − صافي التكلفة
  /// (المرتجع التالف لا تُخصم تكلفته لأنه خسارة فعلية)
  int get estimatedProfitPiasters =>
      netPiasters - (cogsPiasters - returnedCogsPiasters);
}

extension SalesDao on DatabaseHelper {
  // ===========================================================================
  //  البحث وقائمة الفواتير
  // ===========================================================================

  /// البحث في الفواتير.
  /// إن كان النص رقم مستند (INV-/RET-) يتم تجاهل نطاق التاريخ
  /// ← مسح باركود إيصال قديم يجده فوراً.
  Future<List<Map<String, Object?>>> searchSales({
    required DateTime from,
    required DateTime to,
    String search = '',
    String? paymentMethod,
    SaleStatusFilter status = SaleStatusFilter.all,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <Object?>[];
    final q = search.trim();
    final isDocNumber = RegExp(
      r'^(INV|RET)-',
      caseSensitive: false,
    ).hasMatch(q);

    if (!isDocNumber) {
      where.add('date(s.created_at) BETWEEN ? AND ?');
      args.addAll([DatabaseHelper.isoDate(from), DatabaseHelper.isoDate(to)]);
    }
    if (q.isNotEmpty) {
      final like = '%$q%';
      where.add('''(
        s.invoice_number LIKE ? OR s.customer_name LIKE ?
        OR EXISTS (SELECT 1 FROM ${DbSchema.returns} r
                   WHERE r.sale_id = s.id AND r.return_number LIKE ?)
        OR EXISTS (SELECT 1 FROM ${DbSchema.saleItems} si
                   JOIN ${DbSchema.products} p ON p.id = si.product_id
                   WHERE si.sale_id = s.id
                     AND (p.name LIKE ? OR p.generic_name LIKE ? OR p.barcode = ?))
      )''');
      args.addAll([like, like, like, like, like, q]);
    }
    if (paymentMethod != null) {
      where.add('s.payment_method = ?');
      args.add(paymentMethod);
    }
    switch (status) {
      case SaleStatusFilter.all:
        break;
      case SaleStatusFilter.clean:
        where.add(
          'NOT EXISTS (SELECT 1 FROM ${DbSchema.returns} r WHERE r.sale_id = s.id)',
        );
      case SaleStatusFilter.partial:
        where.add(
          "s.status = 'completed' AND EXISTS (SELECT 1 FROM ${DbSchema.returns} r WHERE r.sale_id = s.id)",
        );
      case SaleStatusFilter.returned:
        where.add("s.status = 'returned'");
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    return db.rawQuery('''
      SELECT s.*,
        (SELECT COUNT(DISTINCT si.product_id) FROM ${DbSchema.saleItems} si
          WHERE si.sale_id = s.id) AS products_count,
        (SELECT COUNT(*) FROM ${DbSchema.returns} r WHERE r.sale_id = s.id) AS returns_count
      FROM ${DbSchema.sales} s
      $whereSql
      ORDER BY s.id DESC
      LIMIT $maxSalesRows
      ''', args);
  }

  /// إيجاد الفاتورة برقمها أو برقم أحد مرتجعاتها (قارئ الباركود)
  Future<int?> findSaleIdByDocumentNumber(String number) async {
    final db = await database;
    final code = number.trim().toUpperCase();
    if (code.isEmpty) return null;
    final sale = await db.query(
      DbSchema.sales,
      columns: ['id'],
      where: 'invoice_number = ?',
      whereArgs: [code],
      limit: 1,
    );
    if (sale.isNotEmpty) return _int(sale.first['id']);
    final ret = await db.query(
      DbSchema.returns,
      columns: ['sale_id'],
      where: 'return_number = ?',
      whereArgs: [code],
      limit: 1,
    );
    return ret.isEmpty ? null : _int(ret.first['sale_id']);
  }

  // ===========================================================================
  //  ملخص الفترة
  // ===========================================================================

  Future<SalesPeriodTotals> salesPeriodTotals({
    required DateTime from,
    required DateTime to,
  }) async {
    final db = await database;
    final range = [DatabaseHelper.isoDate(from), DatabaseHelper.isoDate(to)];

    final sales = (await db.rawQuery('''
      SELECT
        COUNT(*) AS invoices,
        COALESCE(SUM(subtotal_piasters), 0) AS gross,
        COALESCE(SUM(items_discount_piasters + discount_piasters), 0) AS discounts,
        COALESCE(SUM(total_piasters), 0) AS total,
        COALESCE(SUM(CASE WHEN payment_method = 'cash'   THEN total_piasters - credit_piasters END), 0) AS cash,
        COALESCE(SUM(CASE WHEN payment_method = 'card'   THEN total_piasters END), 0) AS card,
        COALESCE(SUM(CASE WHEN payment_method = 'wallet' THEN total_piasters END), 0) AS wallet
      FROM ${DbSchema.sales}
      WHERE date(created_at) BETWEEN ? AND ?
      ''', range)).first;

    final refunds = (await db.rawQuery('''
      SELECT
        COUNT(*) AS returns_count,
        COALESCE(SUM(refund_piasters), 0) AS refunds,
        COALESCE(SUM(CASE WHEN refund_method = 'cash' THEN refund_piasters - credit_refund_piasters END), 0) AS cash_refunds
      FROM ${DbSchema.returns}
      WHERE date(created_at) BETWEEN ? AND ?
      ''', range)).first;

    final cogs = (await db.rawQuery('''
      SELECT COALESCE(SUM(COALESCE(si.cost_piasters,
               si.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit)), 0) AS cogs
      FROM ${DbSchema.saleItems} si
      JOIN ${DbSchema.sales}    s ON s.id = si.sale_id
      JOIN ${DbSchema.batches}  b ON b.id = si.batch_id
      JOIN ${DbSchema.products} p ON p.id = si.product_id
      WHERE date(s.created_at) BETWEEN ? AND ?
      ''', range)).first;

    final returnedCogs = (await db.rawQuery('''
      SELECT COALESCE(SUM(CASE WHEN si.cost_piasters IS NOT NULL AND si.quantity > 0
               THEN ri.quantity * 1.0 * si.cost_piasters / si.quantity
               ELSE ri.quantity * 1.0 * b.cost_piasters / p.sub_units_per_unit END), 0) AS cogs
      FROM ${DbSchema.returnItems} ri
      JOIN ${DbSchema.returns}    r  ON r.id  = ri.return_id
      JOIN ${DbSchema.saleItems}  si ON si.id = ri.sale_item_id
      JOIN ${DbSchema.batches}    b  ON b.id  = ri.batch_id
      JOIN ${DbSchema.products}   p  ON p.id  = ri.product_id
      WHERE ri.restocked = 1 AND date(r.created_at) BETWEEN ? AND ?
      ''', range)).first;

    return SalesPeriodTotals(
      invoices: _int(sales['invoices']),
      grossPiasters: _int(sales['gross']),
      discountPiasters: _int(sales['discounts']),
      salesPiasters: _int(sales['total']),
      cashSalesPiasters: _int(sales['cash']),
      cardSalesPiasters: _int(sales['card']),
      walletSalesPiasters: _int(sales['wallet']),
      returnsCount: _int(refunds['returns_count']),
      refundPiasters: _int(refunds['refunds']),
      cashRefundPiasters: _int(refunds['cash_refunds']),
      cogsPiasters: _int(cogs['cogs']),
      returnedCogsPiasters: _int(returnedCogs['cogs']),
    );
  }

  // ===========================================================================
  //  تفاصيل الفاتورة
  // ===========================================================================

  Future<SaleDetailsRaw?> getSaleDetailsRaw(int saleId) async {
    final db = await database;
    final sale = await db.query(
      DbSchema.sales,
      where: 'id = ?',
      whereArgs: [saleId],
      limit: 1,
    );
    if (sale.isEmpty) return null;

    final lines = await db.rawQuery(
      '''
      SELECT si.*,
        p.name AS product_name, p.generic_name, p.sub_units_per_unit,
        u.name AS unit_name, su.name AS sub_unit_name,
        b.batch_number, b.expiry_date,
        COALESCE((SELECT SUM(ri.quantity) FROM ${DbSchema.returnItems} ri
                  WHERE ri.sale_item_id = si.id), 0) AS returned_quantity,
        COALESCE((SELECT SUM(ri.refund_piasters) FROM ${DbSchema.returnItems} ri
                  WHERE ri.sale_item_id = si.id), 0) AS refunded_piasters
      FROM ${DbSchema.saleItems} si
      JOIN ${DbSchema.products}  p  ON p.id  = si.product_id
      JOIN ${DbSchema.batches}   b  ON b.id  = si.batch_id
      LEFT JOIN ${DbSchema.units} u  ON u.id  = p.unit_id
      LEFT JOIN ${DbSchema.units} su ON su.id = p.sub_unit_id
      WHERE si.sale_id = ?
      ORDER BY si.id
      ''',
      [saleId],
    );

    final returns = await db.query(
      DbSchema.returns,
      where: 'sale_id = ?',
      whereArgs: [saleId],
      orderBy: 'id',
    );

    final returnItems = await db.rawQuery(
      '''
      SELECT ri.*, p.name AS product_name, p.sub_units_per_unit,
             u.name AS unit_name, su.name AS sub_unit_name, b.batch_number
      FROM ${DbSchema.returnItems} ri
      JOIN ${DbSchema.returns}   r  ON r.id  = ri.return_id
      JOIN ${DbSchema.products}  p  ON p.id  = ri.product_id
      JOIN ${DbSchema.batches}   b  ON b.id  = ri.batch_id
      LEFT JOIN ${DbSchema.units} u  ON u.id  = p.unit_id
      LEFT JOIN ${DbSchema.units} su ON su.id = p.sub_unit_id
      WHERE r.sale_id = ?
      ORDER BY ri.id
      ''',
      [saleId],
    );

    return (
      sale: sale.first,
      lines: lines,
      returns: returns,
      returnItems: returnItems,
    );
  }

  // ===========================================================================
  //  ⭐ تنفيذ المرتجع
  // ===========================================================================

  /// تنفيذ مرتجع (جزئي أو كلي) — كل الخطوات في Transaction واحدة:
  /// 1) التحقق: الفاتورة موجودة وغير مرتجعة بالكامل، والكميات ≤ المتبقي من كل بند
  /// 2) حساب الاسترداد بدقة القرش: نصيب البند من خصم الفاتورة + الحساب التراكمي
  /// 3) إعادة الكمية لنفس التشغيلة التي صُرفت منها (أو تسجيلها كتالف)
  /// 4) تسجيل حركات المخزون + تحديث حالة الفاتورة
  Future<ReturnResult> processReturn({
    required int saleId,
    required List<ReturnLineInput> lines,
    PaymentMethod refundMethod = PaymentMethod.cash,
    String? reason,
    String? notes,
    bool requireOpenShift = false,
  }) async {
    final requested = lines.where((l) => l.quantity > 0).toList();
    if (requested.isEmpty) {
      throw const ReturnException('حدد كمية مرتجعة لصنف واحد على الأقل');
    }
    if (requested.map((l) => l.saleItemId).toSet().length != requested.length) {
      throw const ReturnException('يوجد بند مكرر في طلب المرتجع');
    }

    final db = await database;
    return db.transaction((txn) async {
      // ---------------- 1) الفاتورة وبنودها ----------------
      final saleRows = await txn.query(
        DbSchema.sales,
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRows.isEmpty) throw const ReturnException('الفاتورة غير موجودة');
      final sale = saleRows.first;
      if (sale['status'] == 'returned') {
        throw const ReturnException('هذه الفاتورة مرتجعة بالكامل بالفعل');
      }

      final itemRows = await txn.rawQuery(
        '''
        SELECT si.id, si.product_id, si.batch_id, si.quantity, si.line_total_piasters,
               p.name AS product_name,
               COALESCE((SELECT SUM(ri.quantity) FROM ${DbSchema.returnItems} ri
                         WHERE ri.sale_item_id = si.id), 0) AS returned_quantity
        FROM ${DbSchema.saleItems} si
        JOIN ${DbSchema.products} p ON p.id = si.product_id
        WHERE si.sale_id = ?
        ORDER BY si.id
        ''',
        [saleId],
      );

      // ---------------- 2) المدفوع الفعلي لكل بند ----------------
      // خصم الفاتورة يُوزع على البنود بالتناسب (بنفس الترتيب دائماً ← نتيجة ثابتة)
      final shares = MoneyMath.splitProportionally(
        _int(sale['discount_piasters']),
        [for (final r in itemRows) _int(r['line_total_piasters'])],
      );
      final byId = <int, ({Map<String, Object?> row, int paid})>{
        for (var i = 0; i < itemRows.length; i++)
          _int(itemRows[i]['id']): (
            row: itemRows[i],
            paid: _int(itemRows[i]['line_total_piasters']) - shares[i],
          ),
      };

      final planned =
          <({ReturnLineInput input, Map<String, Object?> row, int refund})>[];
      var totalRefund = 0;
      for (final input in requested) {
        final item = byId[input.saleItemId];
        if (item == null) {
          throw const ReturnException('بند غير موجود في هذه الفاتورة');
        }
        final sold = _int(item.row['quantity']);
        final alreadyReturned = _int(item.row['returned_quantity']);
        final remaining = sold - alreadyReturned;
        if (input.quantity > remaining) {
          throw ReturnException(
            'الكمية المرتجعة من "${item.row['product_name']}" أكبر من المتبقي في الفاتورة ($remaining)',
          );
        }
        final refund = MoneyMath.refundFor(
          paid: item.paid,
          totalQty: sold,
          alreadyReturned: alreadyReturned,
          quantity: input.quantity,
        );
        planned.add((input: input, row: item.row, refund: refund));
        totalRefund += refund;
      }

      // ---------------- 3) رأس المرتجع ----------------
      // المرتجع يُحسب على الوردية المفتوحة الآن (المبلغ يخرج من درجها هي)
      final shiftId = await DatabaseHelper.openShiftId(txn);
      if (requireOpenShift && shiftId == null) {
        throw const ReturnException(
          'لا توجد وردية مفتوحة — افتح وردية لرد المبلغ من الدرج',
        );
      }

      // فاتورة آجلة: أولًا يُخصم المرتجع من مديونية العميل (بحد أقصى رصيده)
      final customerId = (sale['customer_id'] as num?)?.toInt();
      final saleCredit = _int(sale['credit_piasters']);
      var creditRefund = 0;
      if (customerId != null && saleCredit > 0 && totalRefund > 0) {
        final balanceRow = (await txn.rawQuery(
          'SELECT COALESCE(SUM(amount_piasters), 0) AS v '
          'FROM ${DbSchema.customerLedger} WHERE customer_id = ?',
          [customerId],
        )).first;
        final debt = (balanceRow['v'] as num?)?.toInt() ?? 0;
        creditRefund = math.min(totalRefund, math.max(debt, 0));
      }

      final returnNumber = await _nextReturnNumber(txn);
      final returnId = await txn.insert(DbSchema.returns, {
        'shift_id': shiftId,
        'return_number': returnNumber,
        'sale_id': saleId,
        'refund_piasters': totalRefund,
        'credit_refund_piasters': creditRefund,
        'refund_method': refundMethod.code,
        'reason': _clean(reason),
        'notes': _clean(notes),
      });

      if (customerId != null && creditRefund > 0) {
        await txn.insert(DbSchema.customerLedger, {
          'customer_id': customerId,
          'kind': 'return',
          'amount_piasters': -creditRefund,
          'reference': returnNumber,
          'note': 'مرتجع من فاتورة آجلة',
        });
      }

      // ---------------- 4) البنود + المخزون ----------------
      for (final p in planned) {
        final productId = _int(p.row['product_id']);
        final batchId = _int(p.row['batch_id']);
        final qty = p.input.quantity;

        await txn.insert(DbSchema.returnItems, {
          'return_id': returnId,
          'sale_item_id': p.input.saleItemId,
          'product_id': productId,
          'batch_id': batchId,
          'quantity': qty,
          'refund_piasters': p.refund,
          'restocked': p.input.restock ? 1 : 0,
        });

        await txn.insert(DbSchema.stockMovements, {
          'product_id': productId,
          'batch_id': batchId,
          'type': 'return',
          'quantity': qty,
          'reference': 'مرتجع $returnNumber',
        });

        if (p.input.restock) {
          // يعود لنفس التشغيلة ← يحافظ على دقة الصلاحية و FEFO
          await txn.rawUpdate(
            'UPDATE ${DbSchema.batches} SET quantity = quantity + ? WHERE id = ?',
            [qty, batchId],
          );
        } else {
          // تالف: الوارد يُقابله إعدام فوري — الرصيد لا يتغير والسجل يبقى كاملاً
          await txn.insert(DbSchema.stockMovements, {
            'product_id': productId,
            'batch_id': batchId,
            'type': 'adjustment',
            'quantity': -qty,
            'reference': 'مرتجع تالف $returnNumber — لم يُعد للمخزون',
          });
        }
      }

      // ---------------- 5) حالة الفاتورة ----------------
      final nowReturned = {
        for (final p in planned) p.input.saleItemId: p.input.quantity,
      };
      final fullyReturned = itemRows.every(
        (r) =>
            _int(r['quantity']) -
                _int(r['returned_quantity']) -
                (nowReturned[_int(r['id'])] ?? 0) <=
            0,
      );
      await txn.update(
        DbSchema.sales,
        {
          'returned_piasters': _int(sale['returned_piasters']) + totalRefund,
          'status': fullyReturned ? 'returned' : 'completed',
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );

      await recordAudit(
        action: 'return',
        entity: 'return',
        entityId: returnId,
        details:
            '$returnNumber — فاتورة #$saleId — '
            '${(totalRefund / 100).toStringAsFixed(2)} ج.م',
        executor: txn,
      );

      return ReturnResult(
        returnId: returnId,
        saleId: saleId,
        returnNumber: returnNumber,
        refundPiasters: totalRefund,
        fullyReturned: fullyReturned,
        createdAt: DateTime.now(),
      );
    });
  }

  /// رقم مرتجع تسلسلي يومي: RET-20250115-0003
  Future<String> _nextReturnNumber(DatabaseExecutor ex) =>
      DatabaseHelper.nextDailyNumber(
        ex,
        table: DbSchema.returns,
        column: 'return_number',
        code: 'RET',
        width: 4,
      );
}
