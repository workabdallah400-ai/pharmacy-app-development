import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/db_models.dart';
import '../../../core/database/sales_dao.dart';
import '../../../core/providers/core_providers.dart';

/// عمليات الكتابة في وحدة المبيعات
class SalesActions {
  SalesActions(this._ref);
  final Ref _ref;

  /// تنفيذ مرتجع ثم تحديث: المخزون (الكاشير + المخزون + الفواتير) وملخص اليوم
  Future<ReturnResult> processReturn({
    required int saleId,
    required List<ReturnLineInput> lines,
    required PaymentMethod refundMethod,
    String? reason,
    String? notes,
  }) async {
    final settings = await _ref.read(settingsProvider.future);
    final result = await _ref
        .read(databaseHelperProvider)
        .processReturn(
          saleId: saleId,
          lines: lines,
          refundMethod: refundMethod,
          reason: reason,
          notes: notes,
          requireOpenShift: (settings['require_open_shift'] ?? '1') == '1',
        );
    _ref.read(stockRevisionProvider.notifier).bump();
    _ref.invalidate(todaySummaryProvider);
    return result;
  }
}

final salesActionsProvider = Provider<SalesActions>((ref) => SalesActions(ref));
