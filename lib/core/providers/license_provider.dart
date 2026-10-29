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

  /// تفعيل فوري للجهاز الحالي بواسطة المطور
  Future<String> activateDirectly({
    required String licenseType,
    DateTime? expiresAt,
  }) async {
    final db = await ref.read(databaseHelperProvider).database;
    final key = await LicenseService.instance.activateDirectly(
      db: db,
      licenseType: licenseType,
      expiresAt: expiresAt,
    );
    final updated = await LicenseService.instance.checkStatus(db);
    state = AsyncValue.data(updated);
    return key;
  }

  /// إلغاء وتصفير ترخيص هذا الجهاز فوراً وقفل البرنامج
  Future<void> deactivate({String? reason}) async {
    final db = await ref.read(databaseHelperProvider).database;
    await LicenseService.instance.deactivate(db, reason: reason);
    final updated = await LicenseService.instance.checkStatus(db);
    state = AsyncValue.data(updated);
  }
}
