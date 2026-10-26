import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/database/users_dao.dart';
import '../../../core/providers/core_providers.dart';
import 'users_providers.dart';

/// إدارة المستخدمين من الواجهة: كل عملية تُسجَّل في سجل التدقيق.
class UsersActions {
  UsersActions(this._ref);
  final Ref _ref;

  DatabaseHelper get _db => _ref.read(databaseHelperProvider);

  Future<void> _refresh() async {
    _ref.read(usersRevisionProvider.notifier).bump();
    await _ref.read(authProvider.notifier).load();
  }

  Future<int> create({
    required String name,
    required String pin,
    required String role,
    bool isActive = true,
  }) async {
    final id = await _db.createUser(
      name: name,
      pin: pin,
      role: role,
      isActive: isActive,
    );
    await _db.recordAudit(
      action: 'user_create',
      entity: 'user',
      entityId: id,
      details: '${name.trim()} — $role',
    );
    await _refresh();
    return id;
  }

  Future<void> update(
    int id, {
    required String name,
    required String role,
    required bool isActive,
    String? pin,
  }) async {
    final changedPin = pin != null && pin.isNotEmpty;
    await _db.updateUser(
      id,
      name: name,
      role: role,
      isActive: isActive,
      pin: pin,
    );
    await _db.recordAudit(
      action: 'user_update',
      entity: 'user',
      entityId: id,
      details:
          '${name.trim()} — $role${isActive ? '' : ' (موقوف)'}'
          '${changedPin ? ' — تغيير الرقم السري' : ''}',
    );
    await _refresh();
  }

  Future<void> delete(int id, {required String name}) async {
    final removed = await _db.deleteUser(id);
    if (!removed) {
      throw StateError('المستخدم غير موجود');
    }
    await _db.recordAudit(
      action: 'user_delete',
      entity: 'user',
      entityId: id,
      details: name,
    );
    await _refresh();
  }

  /// تغيير الرقم السري للمستخدم الحالي (يتحقق من القديم).
  Future<bool> changeOwnPin({
    required int userId,
    required String currentPin,
    required String newPin,
  }) async {
    final ok = await _db.changeOwnPin(
      userId: userId,
      currentPin: currentPin,
      newPin: newPin,
    );
    if (ok) {
      await _db.recordAudit(
        action: 'user_pin_change',
        entity: 'user',
        entityId: userId,
        details: 'تغيير الرقم السري',
      );
      await _refresh();
    }
    return ok;
  }
}

final usersActionsProvider = Provider<UsersActions>(UsersActions.new);
