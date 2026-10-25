// =============================================================================
//  طبقة بيانات الورديات والنقدية بالدرج (امتداد على DatabaseHelper)
//  - وردية واحدة مفتوحة فقط (مضمون بفهرس فريد جزئي في قاعدة البيانات)
//  - مبيعات/مرتجعات الوردية تُحسب بالفترة الزمنية [وقت الفتح، وقت الإغلاق]
//  - النقدية المتوقعة = الافتتاحي + مبيعات نقدية − مرتجع نقدي + إيداعات − مسحوبات
// =============================================================================

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'database_helper.dart';
import 'db_schema.dart';

int _int(Object? v) => (v as num?)?.round() ?? 0;

String? _clean(String? s) {
  final t = s?.trim() ?? '';
  return t.isEmpty ? null : t;
}

/// الوقت الحالي بنفس صيغة SQLite: YYYY-MM-DD HH:MM:SS
String sqlNow() {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${DatabaseHelper.isoDate(n)} ${two(n.hour)}:${two(n.minute)}:${two(n.second)}';
}

class ShiftException implements Exception {
  const ShiftException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// إجماليات وردية (كل المبالغ بالقرش)
class ShiftTotals {
  const ShiftTotals({
    this.openingCashPiasters = 0,
    this.invoices = 0,
    this.salesPiasters = 0,
    this.cashSalesPiasters = 0,
    this.cardSalesPiasters = 0,
    this.walletSalesPiasters = 0,
    this.discountPiasters = 0,
    this.returnsCount = 0,
    this.refundPiasters = 0,
    this.cashRefundPiasters = 0,
    this.cardRefundPiasters = 0,
    this.walletRefundPiasters = 0,
    this.cashInPiasters = 0,
    this.cashOutPiasters = 0,
  });

  final int openingCashPiasters;
  final int invoices;
  final int salesPiasters;
  final int cashSalesPiasters;
  final int cardSalesPiasters;
  final int walletSalesPiasters;
  final int discountPiasters;
  final int returnsCount;
  final int refundPiasters;
  final int cashRefundPiasters;
  final int cardRefundPiasters;
  final int walletRefundPiasters;
  final int cashInPiasters;
  final int cashOutPiasters;

  int get netSalesPiasters => salesPiasters - refundPiasters;
  int get netCardPiasters => cardSalesPiasters - cardRefundPiasters;
  int get netWalletPiasters => walletSalesPiasters - walletRefundPiasters;

  /// ما يجب أن يكون في الدرج الآن
  int get expectedCashPiasters =>
      openingCashPiasters +
      cashSalesPiasters -
      cashRefundPiasters +
      cashInPiasters -
      cashOutPiasters;
}

extension ShiftsDao on DatabaseHelper {
  // ===========================================================================
  //  القراءة
  // ===========================================================================

  Future<Map<String, Object?>?> getOpenShiftRow() async {
    final db = await database;
    final rows = await db.query(
      DbSchema.shifts,
      where: "status = 'open'",
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, Object?>?> getShiftRow(int id) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.shifts,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, Object?>>> listShifts({int limit = 300}) async {
    final db = await database;
    return db.query(DbSchema.shifts, orderBy: 'id DESC', limit: limit);
  }

  /// الرصيد الافتتاحي لآخر وردية (اقتراح للوردية الجديدة)
  Future<int> lastOpeningCash() async {
    final db = await database;
    final rows = await db.query(
      DbSchema.shifts,
      columns: ['opening_cash_piasters'],
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? 0 : _int(rows.first['opening_cash_piasters']);
  }

  Future<List<Map<String, Object?>>> getCashMovements(int shiftId) async {
    final db = await database;
    return db.query(
      DbSchema.cashMovements,
      where: 'shift_id = ?',
      whereArgs: [shiftId],
      orderBy: 'id',
    );
  }

  Future<ShiftTotals> shiftTotals(int shiftId) async {
    final db = await database;
    final rows = await db.query(
      DbSchema.shifts,
      where: 'id = ?',
      whereArgs: [shiftId],
      limit: 1,
    );
    if (rows.isEmpty) throw const ShiftException('الوردية غير موجودة');
    return _computeShiftTotals(db, rows.first);
  }

  // ===========================================================================
  //  الكتابة
  // ===========================================================================

  /// فتح وردية جديدة برقم تسلسلي يومي: SH-20250115-01
  Future<int> openShift({
    required String cashierName,
    required int openingCashPiasters,
    String? notes,
  }) async {
    final name = cashierName.trim();
    if (name.isEmpty) throw const ShiftException('اسم الكاشير مطلوب');
    if (openingCashPiasters < 0) {
      throw const ShiftException('الرصيد الافتتاحي غير صالح');
    }

    final db = await database;
    return db.transaction((txn) async {
      final open = await txn.query(
        DbSchema.shifts,
        columns: ['shift_number'],
        where: "status = 'open'",
        limit: 1,
      );
      if (open.isNotEmpty) {
        throw ShiftException(
          'الوردية ${open.first['shift_number']} مفتوحة بالفعل — أغلقها أولاً',
        );
      }
      final number = await DatabaseHelper.nextDailyNumber(
        txn,
        table: DbSchema.shifts,
        column: 'shift_number',
        code: 'SH',
        width: 2,
      );
      return txn.insert(DbSchema.shifts, {
        'shift_number': number,
        'cashier_name': name,
        'opened_at': sqlNow(),
        'opening_cash_piasters': openingCashPiasters,
        'notes': _clean(notes),
        'status': 'open',
      });
    });
  }

  /// إيداع أو سحب نقدية من الدرج أثناء الوردية
  Future<int> addCashMovement({
    required int shiftId,
    required bool isIn,
    required int amountPiasters,
    required String reason,
  }) async {
    if (amountPiasters <= 0) {
      throw const ShiftException('أدخل مبلغاً أكبر من صفر');
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) throw const ShiftException('اكتب سبب الحركة');

    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        DbSchema.shifts,
        where: 'id = ?',
        whereArgs: [shiftId],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['status'] != 'open') {
        throw const ShiftException('لا يمكن تسجيل حركة على وردية مغلقة');
      }
      if (!isIn) {
        final totals = await _computeShiftTotals(txn, rows.first);
        if (amountPiasters > totals.expectedCashPiasters) {
          throw const ShiftException(
            'المبلغ المسحوب أكبر من النقدية المتوقعة بالدرج',
          );
        }
      }
      return txn.insert(DbSchema.cashMovements, {
        'shift_id': shiftId,
        'type': isIn ? 'in' : 'out',
        'amount_piasters': amountPiasters,
        'reason': cleanReason,
      });
    });
  }

  /// إغلاق الوردية بعد جرد الدرج — تُحفظ لقطة من الإجماليات للتاريخ
  Future<ShiftTotals> closeShift({
    required int shiftId,
    required int countedCashPiasters,
    String? notes,
  }) async {
    if (countedCashPiasters < 0) {
      throw const ShiftException('المبلغ المعدود غير صالح');
    }
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        DbSchema.shifts,
        where: 'id = ?',
        whereArgs: [shiftId],
        limit: 1,
      );
      if (rows.isEmpty) throw const ShiftException('الوردية غير موجودة');
      final shift = rows.first;
      if (shift['status'] != 'open') {
        throw const ShiftException('الوردية مغلقة بالفعل');
      }

      final closedAt = sqlNow();
      final totals = await _computeShiftTotals(txn, shift, until: closedAt);
      final mergedNotes = [
        _clean(shift['notes'] as String?),
        _clean(notes),
      ].whereType<String>().join(' — ');

      await txn.update(
        DbSchema.shifts,
        {
          'closed_at': closedAt,
          'expected_cash_piasters': totals.expectedCashPiasters,
          'counted_cash_piasters': countedCashPiasters,
          'difference_piasters':
              countedCashPiasters - totals.expectedCashPiasters,
          'sales_piasters': totals.salesPiasters,
          'refunds_piasters': totals.refundPiasters,
          'invoices_count': totals.invoices,
          'notes': mergedNotes.isEmpty ? null : mergedNotes,
          'status': 'closed',
        },
        where: 'id = ?',
        whereArgs: [shiftId],
      );
      return totals;
    });
  }
}

/// حساب إجماليات الوردية من الفواتير والمرتجعات وحركات الدرج.
///
/// الربط بـ shift_id (منذ v5) وليس بالفترة الزمنية:
/// - التوقيت الصيفي في مصر: آخر خميس في أكتوبر تتكرر ساعة كاملة بالتوقيت المحلي
/// - تغيير ساعة الجهاز يدوياً
/// كلاهما كان يسبب احتساب فاتورة في ورديتين أو إسقاطها.
/// [until] لم يعد مستخدماً في الحساب ويُترك للتوافق.
Future<ShiftTotals> _computeShiftTotals(
  DatabaseExecutor ex,
  Map<String, Object?> shift, {
  String? until,
}) async {
  final range = [shift['id']];

  final s = (await ex.rawQuery('''
    SELECT COUNT(*) AS invoices,
      COALESCE(SUM(total_piasters), 0) AS total,
      COALESCE(SUM(CASE WHEN payment_method = 'cash'   THEN total_piasters - credit_piasters END), 0) AS cash,
      COALESCE(SUM(CASE WHEN payment_method = 'card'   THEN total_piasters END), 0) AS card,
      COALESCE(SUM(CASE WHEN payment_method = 'wallet' THEN total_piasters END), 0) AS wallet,
      COALESCE(SUM(items_discount_piasters + discount_piasters), 0) AS discounts
    FROM ${DbSchema.sales}
    WHERE shift_id = ?
    ''', range)).first;

  final r = (await ex.rawQuery('''
    SELECT COUNT(*) AS c,
      COALESCE(SUM(refund_piasters), 0) AS total,
      COALESCE(SUM(CASE WHEN refund_method = 'cash'   THEN refund_piasters - credit_refund_piasters END), 0) AS cash,
      COALESCE(SUM(CASE WHEN refund_method = 'card'   THEN refund_piasters END), 0) AS card,
      COALESCE(SUM(CASE WHEN refund_method = 'wallet' THEN refund_piasters END), 0) AS wallet
    FROM ${DbSchema.returns}
    WHERE shift_id = ?
    ''', range)).first;

  final m = (await ex.rawQuery(
    '''
    SELECT
      COALESCE(SUM(CASE WHEN type = 'in'  THEN amount_piasters END), 0) AS cash_in,
      COALESCE(SUM(CASE WHEN type = 'out' THEN amount_piasters END), 0) AS cash_out
    FROM ${DbSchema.cashMovements}
    WHERE shift_id = ?
    ''',
    [shift['id']],
  )).first;

  return ShiftTotals(
    openingCashPiasters: _int(shift['opening_cash_piasters']),
    invoices: _int(s['invoices']),
    salesPiasters: _int(s['total']),
    cashSalesPiasters: _int(s['cash']),
    cardSalesPiasters: _int(s['card']),
    walletSalesPiasters: _int(s['wallet']),
    discountPiasters: _int(s['discounts']),
    returnsCount: _int(r['c']),
    refundPiasters: _int(r['total']),
    cashRefundPiasters: _int(r['cash']),
    cardRefundPiasters: _int(r['card']),
    walletRefundPiasters: _int(r['wallet']),
    cashInPiasters: _int(m['cash_in']),
    cashOutPiasters: _int(m['cash_out']),
  );
}
