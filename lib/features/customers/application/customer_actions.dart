import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/customer_models.dart';
import 'customer_providers.dart';

/// خطأ تحقق يُعرض للمستخدم كما هو.
class CustomerValidationException implements Exception {
  const CustomerValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// عمليات الكتابة على العملاء وحساباتهم.
class CustomerActions {
  CustomerActions(this._ref);
  final Ref _ref;

  DatabaseHelper get _db => _ref.read(databaseHelperProvider);
  void _changed() => _ref.read(customerRevisionProvider.notifier).bump();

  Future<int> saveCustomer({
    int? id,
    required String name,
    String? phone,
    String? address,
    int creditLimitPiasters = 0,
    String? notes,
    bool isActive = true,
  }) async {
    if (name.trim().isEmpty) {
      throw const CustomerValidationException('اسم العميل مطلوب');
    }
    if (creditLimitPiasters < 0 ||
        creditLimitPiasters > maxCreditLimitPiasters) {
      throw const CustomerValidationException(
        'حد الائتمان يجب أن يكون بين صفر و 1,000,000 ج.م',
      );
    }
    try {
      final saved = id == null
          ? await _db.insertCustomer(
              name: name,
              phone: phone,
              address: address,
              creditLimitPiasters: creditLimitPiasters,
              notes: notes,
            )
          : await _db
                .updateCustomer(
                  id,
                  name: name,
                  phone: phone,
                  address: address,
                  creditLimitPiasters: creditLimitPiasters,
                  notes: notes,
                  isActive: isActive,
                )
                .then((_) => id);
      _changed();
      return saved;
    } on ArgumentError catch (e) {
      throw CustomerValidationException('${e.message}');
    } on StateError catch (e) {
      throw CustomerValidationException(e.message);
    }
  }

  Future<void> deleteCustomer(int id) async {
    final deleted = await _db.deleteCustomer(id);
    if (!deleted) {
      throw const CustomerValidationException(
        'لا يمكن حذف عميل له فواتير أو حركات حساب — أوقفه بدلًا من حذفه',
      );
    }
    _changed();
  }

  Future<int> addPayment({
    required int customerId,
    required int amountPiasters,
    String? note,
  }) async {
    if (amountPiasters <= 0) {
      throw const CustomerValidationException(
        'مبلغ السداد يجب أن يكون أكبر من صفر',
      );
    }
    try {
      final id = await _db.addCustomerPayment(
        customerId: customerId,
        amountPiasters: amountPiasters,
        note: note,
      );
      _changed();
      return id;
    } on ArgumentError catch (e) {
      throw CustomerValidationException('${e.message}');
    } on StateError catch (e) {
      throw CustomerValidationException(e.message);
    }
  }

  Future<int> adjustBalance({
    required int customerId,
    required int amountPiasters,
    required String reason,
  }) async {
    if (amountPiasters == 0) {
      throw const CustomerValidationException('قيمة التسوية لا تكون صفرًا');
    }
    if (amountPiasters.abs() > maxCustomerAmountPiasters) {
      throw const CustomerValidationException('قيمة التسوية أكبر من المسموح');
    }
    if (reason.trim().isEmpty) {
      throw const CustomerValidationException('سبب التسوية مطلوب');
    }
    try {
      final id = await _db.adjustCustomerBalance(
        customerId: customerId,
        amountPiasters: amountPiasters,
        reason: reason,
      );
      _changed();
      return id;
    } on ArgumentError catch (e) {
      throw CustomerValidationException('${e.message}');
    }
  }
}

final customerActionsProvider = Provider<CustomerActions>(CustomerActions.new);
