import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/database/shifts_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/shift_models.dart';

/// إشارة تغيّر الورديات (فتح / إغلاق / حركة نقدية)
class ShiftRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final shiftRevisionProvider = NotifierProvider<ShiftRevisionNotifier, int>(
  ShiftRevisionNotifier.new,
);

/// الوردية المفتوحة حالياً (null = لا توجد)
final currentShiftProvider = FutureProvider<Shift?>((ref) async {
  ref.watch(shiftRevisionProvider);
  final row = await ref.watch(databaseHelperProvider).getOpenShiftRow();
  return row == null ? null : Shift.fromRow(row);
});

/// إجماليات وردية — تتحدث مع كل بيع أو مرتجع (stockRevisionProvider)
final shiftTotalsProvider = FutureProvider.autoDispose.family<ShiftTotals, int>(
  (ref, shiftId) {
    ref.watch(shiftRevisionProvider);
    ref.watch(stockRevisionProvider);
    return ref.watch(databaseHelperProvider).shiftTotals(shiftId);
  },
);

final cashMovementsProvider = FutureProvider.autoDispose
    .family<List<CashMovement>, int>((ref, shiftId) async {
      ref.watch(shiftRevisionProvider);
      final rows = await ref
          .watch(databaseHelperProvider)
          .getCashMovements(shiftId);
      return rows.map(CashMovement.fromRow).toList(growable: false);
    });

final shiftsHistoryProvider = FutureProvider<List<Shift>>((ref) async {
  ref.watch(shiftRevisionProvider);
  final rows = await ref.watch(databaseHelperProvider).listShifts();
  return rows.map(Shift.fromRow).toList(growable: false);
});

/// هل يتطلب البيع وردية مفتوحة؟ (الإعدادات — الافتراضي نعم)
final requireOpenShiftProvider = Provider<bool>((ref) {
  return (ref.watch(settingsProvider).value?['require_open_shift'] ?? '1') ==
      '1';
});

/// عمليات الكتابة على الورديات
class ShiftActions {
  ShiftActions(this._ref);
  final Ref _ref;

  DatabaseHelper get _db => _ref.read(databaseHelperProvider);
  void _changed() => _ref.read(shiftRevisionProvider.notifier).bump();

  Future<int> open({
    required String cashierName,
    required int openingCashPiasters,
    String? notes,
  }) async {
    final id = await _db.openShift(
      cashierName: cashierName,
      openingCashPiasters: openingCashPiasters,
      notes: notes,
    );
    await _db.setSetting('last_cashier_name', cashierName.trim());
    _ref.invalidate(settingsProvider);
    _changed();
    return id;
  }

  Future<int> addMovement({
    required int shiftId,
    required bool isIn,
    required int amountPiasters,
    required String reason,
  }) async {
    final id = await _db.addCashMovement(
      shiftId: shiftId,
      isIn: isIn,
      amountPiasters: amountPiasters,
      reason: reason,
    );
    _changed();
    return id;
  }

  Future<ShiftTotals> close({
    required int shiftId,
    required int countedCashPiasters,
    String? notes,
  }) async {
    final totals = await _db.closeShift(
      shiftId: shiftId,
      countedCashPiasters: countedCashPiasters,
      notes: notes,
    );
    _changed();
    return totals;
  }
}

final shiftActionsProvider = Provider<ShiftActions>((ref) => ShiftActions(ref));
