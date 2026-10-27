import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../security/license_service.dart';
import 'core_providers.dart';

/// حالة ترخيص البرنامج على الجهاز الحالي.
final licenseProvider = AsyncNotifierProvider<LicenseNotifier, LicenseInfo>(
  LicenseNotifier.new,
);

class LicenseNotifier extends AsyncNotifier<LicenseInfo> {
  @override
  Future<LicenseInfo> build() async {
    final dbHelper = ref.watch(databaseHelperProvider);
    final db = await dbHelper.database;
    return LicenseService.instance.checkStatus(db);
  }

  /// إعادة فحص حالة الترخيص
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final db = await ref.read(databaseHelperProvider).database;
      return LicenseService.instance.checkStatus(db);
    });
  }

  /// تفعيل البرنامج باستخدام كود التفعيل
  Future<bool> activate(String enteredKey) async {
    final db = await ref.read(databaseHelperProvider).database;
    final success = await LicenseService.instance.activate(db, enteredKey);
    if (success) {
      final updated = await LicenseService.instance.checkStatus(db);
      state = AsyncValue.data(updated);
    }
    return success;
  }
}
