import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../pos/application/cart_notifier.dart';
import '../../sales/application/sales_providers.dart';
import '../../shifts/application/shift_providers.dart';
import '../../users/application/users_providers.dart';
import '../../users/domain/user_models.dart';

/// أقسام شاشة الإعدادات
enum SettingsSection {
  shift('الوردية الحالية', Icons.point_of_sale_outlined, 'الورديات'),
  shiftsHistory('سجل الورديات', Icons.history, 'الورديات'),
  pharmacy('بيانات الصيدلية', Icons.storefront_outlined, 'الإعدادات'),
  preferences('البيع والطباعة والمخزون', Icons.tune, 'الإعدادات'),
  backup('النسخ الاحتياطي والاستعادة', Icons.backup_outlined, 'النظام'),
  users('المستخدمون والصلاحيات', Icons.manage_accounts_outlined, 'النظام'),
  audit('سجل التدقيق', Icons.policy_outlined, 'النظام'),
  about('حول البرنامج', Icons.info_outline, 'النظام');

  const SettingsSection(this.label, this.icon, this.group);
  final String label;
  final IconData icon;
  final String group;
}

extension SettingsSectionAccess on SettingsSection {
  AppPermission get permission => switch (this) {
    SettingsSection.shift => AppPermission.pos,
    SettingsSection.shiftsHistory => AppPermission.reports,
    SettingsSection.pharmacy ||
    SettingsSection.preferences => AppPermission.settings,
    SettingsSection.backup => AppPermission.backup,
    SettingsSection.users => AppPermission.manageUsers,
    SettingsSection.audit => AppPermission.auditLog,
    SettingsSection.about => AppPermission.settings,
  };

  bool visibleFor(AuthState auth) => auth.can(permission);
}

class SettingsSectionNotifier extends Notifier<SettingsSection> {
  @override
  SettingsSection build() => SettingsSection.shift;

  void select(SettingsSection s) => state = s;
}

final settingsSectionProvider =
    NotifierProvider<SettingsSectionNotifier, SettingsSection>(
      SettingsSectionNotifier.new,
    );

typedef BackupFile = ({String path, DateTime modified, int size});

final backupsListProvider = FutureProvider<List<BackupFile>>(
  (ref) => ref.watch(databaseHelperProvider).listBackups(),
);

typedef DatabaseInfo = ({
  String path,
  int sizeBytes,
  Map<String, int> counts,
  String backupsDir,
});

final databaseInfoProvider = FutureProvider<DatabaseInfo>((ref) async {
  ref.watch(stockRevisionProvider);
  final db = ref.watch(databaseHelperProvider);
  final path = await db.databasePath;
  final file = File(path);
  final size = await file.exists() ? await file.length() : 0;
  return (
    path: path,
    sizeBytes: size,
    counts: await db.databaseCounts(),
    backupsDir: await db.backupsDirectory,
  );
});

String formatBytes(int bytes) {
  if (bytes < 1024) return '${Fmt.number(bytes)} بايت';
  final kb = bytes / 1024;
  if (kb < 1024) return '${Fmt.digits(kb.toStringAsFixed(1))} ك.ب';
  return '${Fmt.digits((kb / 1024).toStringAsFixed(1))} م.ب';
}

/// عمليات الإعدادات والنسخ الاحتياطي
class SettingsActions {
  SettingsActions(this._ref);
  final Ref _ref;

  DatabaseHelper get _db => _ref.read(databaseHelperProvider);

  /// حفظ مجموعة إعدادات ثم تحديث كل الشاشات المعتمدة عليها
  Future<void> save(Map<String, String> values) async {
    for (final e in values.entries) {
      await _db.setSetting(e.key, e.value.trim());
    }
    if (values.containsKey('use_arabic_digits')) {
      Fmt.useArabicDigits = values['use_arabic_digits'] == '1';
    }
    await _db.recordAudit(
      action: 'settings_update',
      entity: 'settings',
      details: values.keys.join(', '),
    );
    _ref.invalidate(settingsProvider);
    _ref.read(stockRevisionProvider.notifier).bump();
    // إلزام الدخول قد تغيّر ← إعادة تقييم بوابة الدخول
    if (values.containsKey('require_login')) {
      await _ref.read(authProvider.notifier).load();
    }
  }

  /// نسخة داخل مجلد النسخ الاحتياطية
  Future<String> backupNow() async {
    final path = await _db.createBackup(prefix: 'manual');
    await _db.recordAudit(
      action: 'backup_create',
      entity: 'database',
      details: path.split(Platform.pathSeparator).last,
    );
    _ref.invalidate(backupsListProvider);
    return path;
  }

  /// حفظ نسخة في مكان يختاره المستخدم (فلاشة USB مثلاً)
  Future<String?> backupToChosenLocation() async {
    final location = await getSaveLocation(
      suggestedName: 'pharmacy_backup_${DatabaseHelper.today}.db',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'نسخة احتياطية', extensions: ['db']),
      ],
      confirmButtonText: 'حفظ',
    );
    if (location == null) return null;
    var path = location.path;
    if (!path.toLowerCase().endsWith('.db')) path = '$path.db';
    await _db.backupTo(path);
    await _db.recordAudit(
      action: 'backup_export',
      entity: 'database',
      details: path.split(Platform.pathSeparator).last,
    );
    return path;
  }

  Future<String?> pickBackupFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'نسخة احتياطية', extensions: ['db']),
      ],
      confirmButtonText: 'استعادة',
    );
    return file?.path;
  }

  /// استعادة نسخة ثم إعادة تحميل كل البيانات في التطبيق
  Future<void> restore(String path) async {
    await _db.restoreFrom(path);
    try {
      await _db.recordAudit(
        action: 'backup_restore',
        entity: 'database',
        details: path.split(Platform.pathSeparator).last,
      );
    } catch (_) {
      // قد يكون المستخدم الحالي غير موجود في النسخة المستعادة
    }
    final settings = await _db.getSettings();
    Fmt.useArabicDigits = settings['use_arabic_digits'] == '1';
    _ref.invalidate(settingsProvider);
    _ref.invalidate(cartProvider);
    _ref.invalidate(todaySummaryProvider);
    _ref.invalidate(backupsListProvider);
    // المعرّفات المحددة تخص القاعدة القديمة — قد تشير لصنف/فاتورة غير موجودة أو مختلفة
    _ref.read(selectedProductIdProvider.notifier).clear();
    _ref.read(selectedSaleIdProvider.notifier).clear();
    _ref.read(stockRevisionProvider.notifier).bump();
    _ref.read(shiftRevisionProvider.notifier).bump();
    _ref.read(usersRevisionProvider.notifier).bump();
    await _ref.read(authProvider.notifier).load();
  }

  /// فتح مجلد في مستكشف الملفات الخاص بالنظام
  Future<void> openFolder(String path) async {
    final command = Platform.isWindows
        ? 'explorer'
        : Platform.isMacOS
        ? 'open'
        : 'xdg-open';
    await Process.run(command, [path]);
  }
}

final settingsActionsProvider = Provider<SettingsActions>(
  (ref) => SettingsActions(ref),
);
