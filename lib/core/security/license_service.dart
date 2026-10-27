import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../database/db_schema.dart';
import 'hardware_id.dart';
import 'license_codec.dart';

/// معلومات وحالة الترخيص للجهاز الحالي.
class LicenseInfo {
  const LicenseInfo({
    required this.isActivated,
    required this.primaryMachineId,
    this.licenseKey,
    this.activatedAt,
    this.licenseType = 'LIFETIME',
  });

  final bool isActivated;
  final String primaryMachineId;
  final String? licenseKey;
  final String? activatedAt;
  final String licenseType;

  LicenseInfo copyWith({
    bool? isActivated,
    String? primaryMachineId,
    String? licenseKey,
    String? activatedAt,
    String? licenseType,
  }) {
    return LicenseInfo(
      isActivated: isActivated ?? this.isActivated,
      primaryMachineId: primaryMachineId ?? this.primaryMachineId,
      licenseKey: licenseKey ?? this.licenseKey,
      activatedAt: activatedAt ?? this.activatedAt,
      licenseType: licenseType ?? this.licenseType,
    );
  }
}

/// خدمة إدارة وتوليد والتحقق من تراخيص الأجهزة في التطبيق.
class LicenseService {
  LicenseService._();
  static final LicenseService instance = LicenseService._();

  static String generateKey(
    String rawMachineCode, {
    String licenseType = 'LIFETIME',
  }) => LicenseCodec.generateKey(rawMachineCode, licenseType: licenseType);

  static bool verifyKey(
    String enteredKey,
    List<String> availableMachineIds, {
    String licenseType = 'LIFETIME',
  }) => LicenseCodec.verifyKey(
    enteredKey,
    availableMachineIds,
    licenseType: licenseType,
  );

  /// مسار ملف الترخيص المحلي الاحتياطي على القرص.
  Future<File> _getLicenseFile() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return File(p.join(dir.path, 'pharmacy_license.sig'));
    } catch (_) {
      return File('pharmacy_license.sig');
    }
  }

  /// فحص حالة الترخيص الحالية للجهاز.
  Future<LicenseInfo> checkStatus(DatabaseExecutor db) async {
    final primaryId = await HardwareId.getPrimaryId();
    final allIds = await HardwareId.getAllHardwareIds();

    // 1. محاولة القراءة من جدول الإعدادات بقاعدة البيانات
    String? storedKey;
    String? activatedAt;
    String? licenseType;

    try {
      final rows = await db.query(
        DbSchema.settings,
        where: 'key IN (?, ?, ?)',
        whereArgs: ['license_key', 'license_activated_at', 'license_type'],
      );
      final map = {
        for (final r in rows) r['key'] as String: r['value'] as String?,
      };
      storedKey = map['license_key'];
      activatedAt = map['license_activated_at'];
      licenseType = map['license_type'] ?? 'LIFETIME';
    } catch (_) {}

    // 2. إذا لم يكن بالقاعدة، نحاول القراءة من الملف الاحتياطي على القرص
    if (storedKey == null || storedKey.isEmpty) {
      try {
        final file = await _getLicenseFile();
        if (await file.exists()) {
          final content = (await file.readAsString()).trim();
          final parts = content.split('|');
          if (parts.isNotEmpty && parts[0].isNotEmpty) {
            storedKey = parts[0];
            if (parts.length > 1) activatedAt = parts[1];
            if (parts.length > 2) licenseType = parts[2];
          }
        }
      } catch (_) {}
    }

    // 3. التحقق من صلاحية الكود المخزن بالنسبة لهذا الجهاز
    if (storedKey != null && storedKey.isNotEmpty) {
      final isValid = verifyKey(
        storedKey,
        allIds,
        licenseType: licenseType ?? 'LIFETIME',
      );
      if (isValid) {
        await _saveLocally(
          db,
          storedKey,
          activatedAt ?? DateTime.now().toIso8601String(),
          licenseType ?? 'LIFETIME',
        );
        return LicenseInfo(
          isActivated: true,
          primaryMachineId: primaryId,
          licenseKey: storedKey,
          activatedAt: activatedAt,
          licenseType: licenseType ?? 'LIFETIME',
        );
      }
    }

    return LicenseInfo(isActivated: false, primaryMachineId: primaryId);
  }

  /// محاولة تفعيل البرنامج باستخدام كود التفعيل المدخل.
  Future<bool> activate(DatabaseExecutor db, String enteredKey) async {
    final allIds = await HardwareId.getAllHardwareIds();
    const type = 'LIFETIME';

    final isValid = verifyKey(enteredKey, allIds, licenseType: type);
    if (!isValid) return false;

    final formattedKey = LicenseCodec.cleanKey(enteredKey);
    final prettyKey =
        '${formattedKey.substring(0, 4)}-${formattedKey.substring(4, 8)}-${formattedKey.substring(8, 12)}-${formattedKey.substring(12, 16)}';
    final now = DateTime.now().toIso8601String();

    await _saveLocally(db, prettyKey, now, type);
    return true;
  }

  /// حفظ بيانات الترخيص في جدول settings والملف المحلي.
  Future<void> _saveLocally(
    DatabaseExecutor db,
    String key,
    String activatedAt,
    String licenseType,
  ) async {
    try {
      final batch = db.batch();
      batch.insert(DbSchema.settings, {
        'key': 'license_key',
        'value': key,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      batch.insert(DbSchema.settings, {
        'key': 'license_activated_at',
        'value': activatedAt,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      batch.insert(DbSchema.settings, {
        'key': 'license_type',
        'value': licenseType,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    } catch (_) {}

    try {
      final file = await _getLicenseFile();
      await file.writeAsString('$key|$activatedAt|$licenseType');
    } catch (_) {}
  }
}
