import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../app_info.dart';
import '../database/db_schema.dart';
import 'hardware_id.dart';
import 'license_codec.dart';
import 'master_key_service.dart';

/// معلومات وحالة الترخيص للجهاز الحالي.
class LicenseInfo {
  const LicenseInfo({
    required this.isActivated,
    required this.primaryMachineId,
    this.licenseKey,
    this.activatedAt,
    this.licenseType = 'LIFETIME',
    this.expiresAt,
    this.isExpired = false,
    this.isClockManipulated = false,
    this.isRevoked = false,
    this.remainingDays,
  });

  final bool isActivated;
  final String primaryMachineId;
  final String? licenseKey;
  final String? activatedAt;
  final String licenseType;
  final DateTime? expiresAt;
  final bool isExpired;
  final bool isClockManipulated;
  final bool isRevoked;
  final int? remainingDays;

  bool get canAccessApp =>
      isActivated && !isExpired && !isClockManipulated && !isRevoked;
  bool get isLifetime => licenseType == 'LIFETIME';

  String get formattedExpiry {
    if (isLifetime) return 'مدى الحياة';
    if (expiresAt == null) return 'غير محدد';
    final y = expiresAt!.year.toString().padLeft(4, '0');
    final m = expiresAt!.month.toString().padLeft(2, '0');
    final d = expiresAt!.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  String get statusDescription {
    if (isRevoked) {
      return 'تم إيقاف أو إلغاء ترخيص هذا الجهاز من قبل المطور (م/ عبد الله جميل)';
    }
    if (isClockManipulated) {
      return 'تم اكتشاف تلاعب أو اختلاف في تاريخ ووقت النظام';
    }
    if (!isActivated) {
      return 'البرنامج غير مفعّل على هذا الجهاز';
    }
    if (isLifetime) {
      return 'تفعيل دائم مدى الحياة (غير محدود)';
    }
    if (isExpired) {
      return 'انتهت فترة الترخيص في $formattedExpiry';
    }
    final days = remainingDays ?? 0;
    if (days <= 0) {
      return 'ينتهي الترخيص اليوم ($formattedExpiry)';
    }
    return 'متبقٍ $days يوم (حتى $formattedExpiry)';
  }

  LicenseInfo copyWith({
    bool? isActivated,
    String? primaryMachineId,
    String? licenseKey,
    String? activatedAt,
    String? licenseType,
    DateTime? expiresAt,
    bool? isExpired,
    bool? isClockManipulated,
    bool? isRevoked,
    int? remainingDays,
  }) {
    return LicenseInfo(
      isActivated: isActivated ?? this.isActivated,
      primaryMachineId: primaryMachineId ?? this.primaryMachineId,
      licenseKey: licenseKey ?? this.licenseKey,
      activatedAt: activatedAt ?? this.activatedAt,
      licenseType: licenseType ?? this.licenseType,
      expiresAt: expiresAt ?? this.expiresAt,
      isExpired: isExpired ?? this.isExpired,
      isClockManipulated: isClockManipulated ?? this.isClockManipulated,
      isRevoked: isRevoked ?? this.isRevoked,
      remainingDays: remainingDays ?? this.remainingDays,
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
    DateTime? expiresAt,
  }) => LicenseCodec.generateKey(
    rawMachineCode,
    licenseType: licenseType,
    expiresAt: expiresAt,
  );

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
    String? lastSeenStr;
    String? revokedStr;

    try {
      final rows = await db.query(
        DbSchema.settings,
        where: 'key IN (?, ?, ?, ?)',
        whereArgs: [
          'license_key',
          'license_activated_at',
          'license_last_seen',
          'license_revoked',
        ],
      );
      final map = {
        for (final r in rows) r['key'] as String: r['value'] as String?,
      };
      storedKey = map['license_key'];
      activatedAt = map['license_activated_at'];
      lastSeenStr = map['license_last_seen'];
      revokedStr = map['license_revoked'];
    } catch (_) {}

    // إذا كان الترخيص ملغى صراحة بواسطة المطور
    if (revokedStr != null && revokedStr.isNotEmpty) {
      return LicenseInfo(
        isActivated: false,
        primaryMachineId: primaryId,
        isRevoked: true,
      );
    }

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
          }
        }
      } catch (_) {}
    }

    // استخراج أحدث تاريخ مسجل لمكافحة تقديم/تأخير الساعة
    DateTime? lastKnownDate;
    if (lastSeenStr != null && lastSeenStr.isNotEmpty) {
      lastKnownDate = DateTime.tryParse(lastSeenStr);
    }
    try {
      final saleRows = await db.rawQuery(
        'SELECT MAX(created_at) AS last_sale FROM ${DbSchema.sales}',
      );
      if (saleRows.isNotEmpty && saleRows.first['last_sale'] != null) {
        final saleDate = DateTime.tryParse(
          saleRows.first['last_sale'] as String,
        );
        if (saleDate != null) {
          if (lastKnownDate == null || saleDate.isAfter(lastKnownDate)) {
            lastKnownDate = saleDate;
          }
        }
      }
    } catch (_) {}

    // 3. التحقق من صلاحية الكود المخزن بالنسبة لهذا الجهاز
    if (storedKey != null && storedKey.isNotEmpty) {
      final result = LicenseCodec.verifyKeyDetails(
        storedKey,
        allIds,
        lastKnownDate: lastKnownDate,
      );

      if (result.isValid) {
        // تحديث آخر وقت ظهور
        final now = DateTime.now().toIso8601String();
        try {
          await db.insert(DbSchema.settings, {
            'key': 'license_last_seen',
            'value': now,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        } catch (_) {}

        return LicenseInfo(
          isActivated: true,
          primaryMachineId: primaryId,
          licenseKey: storedKey,
          activatedAt: activatedAt,
          licenseType: result.licenseType,
          expiresAt: result.expiresAt,
          isExpired: false,
          isClockManipulated: false,
          remainingDays: result.remainingDays,
        );
      } else {
        // الكود موجود لكنه غير صالح أو منتهي أو به تلاعب
        return LicenseInfo(
          isActivated: false,
          primaryMachineId: primaryId,
          licenseKey: storedKey,
          activatedAt: activatedAt,
          licenseType: result.licenseType,
          expiresAt: result.expiresAt,
          isExpired: result.isExpired,
          isClockManipulated: result.isClockManipulated,
          remainingDays: result.remainingDays,
        );
      }
    }

    return LicenseInfo(isActivated: false, primaryMachineId: primaryId);
  }

  /// محاولة تفعيل البرنامج باستخدام كود التفعيل المدخل.
  Future<bool> activate(DatabaseExecutor db, String enteredKey) async {
    final trimmed = enteredKey.trim();

    // إذا أدخل المطور كلمة سر المطور في خانة التفعيل مباشرة ← تفعيل فوري مدى الحياة!
    if (MasterKeyService.isMasterPass(trimmed)) {
      await activateDirectly(db: db, licenseType: 'LIFETIME');
      return true;
    }

    final allIds = await HardwareId.getAllHardwareIds();

    // فحص هل الكود المدخل هو كود إلغاء / إيقاف ترخيص لهذا الجهاز (Revocation Kill-Switch)
    if (LicenseCodec.isRevocationKey(trimmed, allIds)) {
      await deactivate(db, reason: 'REVOKED_BY_CODE');
      return false;
    }

    final result = LicenseCodec.verifyKeyDetails(enteredKey, allIds);
    if (!result.isValid) return false;

    // مسح علامة الإلغاء السابقة إن وجدت عند التفعيل بكود صالح
    try {
      await db.delete(
        DbSchema.settings,
        where: 'key = ?',
        whereArgs: ['license_revoked'],
      );
    } catch (_) {}

    final formattedKey = enteredKey.trim().toUpperCase();
    final now = DateTime.now().toIso8601String();
    final expiresAtStr = result.expiresAt?.toIso8601String() ?? '';

    await _saveLocally(db, formattedKey, now, result.licenseType, expiresAtStr);
    return true;
  }

  /// إلغاء وتصفير ترخيص هذا الجهاز فوراً وقفل البرنامج
  Future<void> deactivate(DatabaseExecutor db, {String? reason}) async {
    try {
      final batch = db.batch();
      batch.delete(
        DbSchema.settings,
        where: 'key IN (?, ?, ?, ?)',
        whereArgs: [
          'license_key',
          'license_activated_at',
          'license_type',
          'license_expires_at',
        ],
      );
      batch.insert(DbSchema.settings, {
        'key': 'license_revoked',
        'value': reason ?? 'REVOKED',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    } catch (_) {}

    try {
      final file = await _getLicenseFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// تفعيل فوري للجهاز الحالي بواسطة المطور بالمدة المطلوبة
  Future<String> activateDirectly({
    required DatabaseExecutor db,
    required String licenseType,
    DateTime? expiresAt,
  }) async {
    final primaryId = await HardwareId.getPrimaryId();
    final key = LicenseCodec.generateKey(
      primaryId,
      licenseType: licenseType,
      expiresAt: expiresAt,
    );
    final ok = await activate(db, key);
    if (!ok) {
      throw StateError('فشل تفعيل الجهاز مباشرة');
    }
    return key;
  }

  /// حفظ بيانات الترخيص في جدول settings والملف المحلي.
  Future<void> _saveLocally(
    DatabaseExecutor db,
    String key,
    String activatedAt,
    String licenseType,
    String expiresAt,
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
      batch.insert(DbSchema.settings, {
        'key': 'license_expires_at',
        'value': expiresAt,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      batch.insert(DbSchema.settings, {
        'key': 'license_last_seen',
        'value': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    } catch (_) {}

    try {
      final file = await _getLicenseFile();
      await file.writeAsString('$key|$activatedAt|$licenseType|$expiresAt');
    } catch (_) {}
  }

  /// فحص سحابي سريع للتحقق مما إذا كان هذا الجهاز تم إدراجه في قائمة الإلغاء أونلاين.
  /// يرجع `true` إذا كان الجهاز ملغى، ويقوم بمسح الترخيص محلياً فوراً.
  Future<bool> checkRemoteRevocation({
    DatabaseExecutor? db,
    String? updateUrl,
  }) async {
    try {
      final url = updateUrl ?? AppInfo.defaultUpdateUrl;
      final uri = Uri.tryParse(url);
      if (uri == null) return false;

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10)
        ..badCertificateCallback = (cert, host, port) => true;

      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 10));
      if (resp.statusCode != HttpStatus.ok) {
        client.close(force: true);
        return false;
      }

      final body = await resp.transform(utf8.decoder).join();
      client.close(force: true);

      final decoded = json.decode(body);
      if (decoded is! Map<String, dynamic>) return false;

      final rawRevoked =
          decoded['revoked_machines'] ?? decoded['revoked_machine_ids'];
      if (rawRevoked is! List || rawRevoked.isEmpty) return false;

      final revokedSet = rawRevoked
          .map((e) => LicenseCodec.cleanMachineId(e.toString()))
          .toSet();

      final allIds = await HardwareId.getAllHardwareIds();
      final isRevoked = allIds.any((id) {
        final clean = LicenseCodec.cleanMachineId(id);
        return revokedSet.contains(clean);
      });

      if (isRevoked && db != null) {
        await deactivate(db, reason: 'REMOTE_REVOKED');
      }
      return isRevoked;
    } catch (_) {
      return false;
    }
  }
}
