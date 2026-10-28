import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../app_info.dart';
import 'app_update_manifest.dart';

/// حالة فحص التحديث
enum UpdateCheckStatus {
  /// يوجد إصدار جديد متاح للترقية
  available,

  /// البرنامج على أحدث إصدار بالفعل
  upToDate,

  /// حدث خطأ في الاتصال بالإنترنت أو الخادم
  networkError,

  /// حدث خطأ في بنية البيانات المستلمة
  formatError,
}

/// نتيجة فحص التحديثات
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    this.manifest,
    this.errorMessage,
    this.checkedAt,
  });

  final UpdateCheckStatus status;
  final AppUpdateManifest? manifest;
  final String? errorMessage;
  final DateTime? checkedAt;

  bool get isAvailable => status == UpdateCheckStatus.available;
  bool get isUpToDate => status == UpdateCheckStatus.upToDate;
  bool get hasError =>
      status == UpdateCheckStatus.networkError ||
      status == UpdateCheckStatus.formatError;

  factory AppUpdateCheckResult.available(
    AppUpdateManifest manifest, {
    DateTime? checkedAt,
  }) => AppUpdateCheckResult(
    status: UpdateCheckStatus.available,
    manifest: manifest,
    checkedAt: checkedAt ?? DateTime.now(),
  );

  factory AppUpdateCheckResult.upToDate({DateTime? checkedAt}) =>
      AppUpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        checkedAt: checkedAt ?? DateTime.now(),
      );

  factory AppUpdateCheckResult.networkError(
    String message, {
    DateTime? checkedAt,
  }) => AppUpdateCheckResult(
    status: UpdateCheckStatus.networkError,
    errorMessage: message,
    checkedAt: checkedAt ?? DateTime.now(),
  );

  factory AppUpdateCheckResult.formatError(
    String message, {
    DateTime? checkedAt,
  }) => AppUpdateCheckResult(
    status: UpdateCheckStatus.formatError,
    errorMessage: message,
    checkedAt: checkedAt ?? DateTime.now(),
  );
}

/// بيانات تقدم التنزيل
class UpdateDownloadProgress {
  const UpdateDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
    required this.progress,
    required this.speedBytesPerSec,
  });

  final int receivedBytes;
  final int totalBytes;

  /// النسبة المئوية من 0.0 إلى 1.0 (أو null إذا كان الحجم الكلي غير معلوم)
  final double? progress;

  /// سرعة التنزيل بالبايت في الثانية
  final double speedBytesPerSec;

  /// النسبة كـ int من 0 إلى 100
  int get percentInt =>
      progress != null ? (progress! * 100).clamp(0, 100).round() : 0;

  /// تنسيق حجم ما تم تنزيله (م.ب)
  String get formattedReceived => _formatBytes(receivedBytes);

  /// تنسيق الحجم الإجمالي (م.ب)
  String get formattedTotal =>
      totalBytes > 0 ? _formatBytes(totalBytes) : '...';

  /// تنسيق السرعة (م.ب/ث أو ك.ب/ث)
  String get formattedSpeed {
    if (speedBytesPerSec < 1024) {
      return '${speedBytesPerSec.toStringAsFixed(0)} بايت/ث';
    }
    final kb = speedBytesPerSec / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} ك.ب/ث';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} م.ب/ث';
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes بايت';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} ك.ب';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} م.ب';
  }
}

/// استثناء إلغاء التنزيل
class UpdateCancelledException implements Exception {
  final String message;
  const UpdateCancelledException([this.message = 'تم إلغاء تنزيل التحديث']);
  @override
  String toString() => message;
}

/// استثناء عدم تطابق البصمة المشفرة
class UpdateVerificationException implements Exception {
  final String message;
  const UpdateVerificationException(this.message);
  @override
  String toString() => message;
}

/// خدمة إدارة التحديث الأونلاين (Online Auto-Update)
class AppUpdater {
  const AppUpdater({this.client});

  final HttpClient? client;

  HttpClient _createClient() {
    final c = client ?? HttpClient();
    c.connectionTimeout = const Duration(seconds: 10);
    return c;
  }

  /// فحص وجود تحديث جديد عبر رابط ملف version.json
  Future<AppUpdateCheckResult> checkForUpdate({
    String? manifestUrl,
    String? currentVersion,
    int? currentBuildNumber,
  }) async {
    final url = manifestUrl?.trim().isNotEmpty == true
        ? manifestUrl!.trim()
        : AppInfo.defaultUpdateUrl;

    final uri = Uri.tryParse(url);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return AppUpdateCheckResult.formatError('رابط التحديث غير صالح: $url');
    }

    final localVer = currentVersion ?? AppInfo.version;
    final localBuild = currentBuildNumber ?? AppInfo.buildNumber;

    HttpClient? httpClient;
    try {
      httpClient = _createClient();
      final request = await httpClient.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'PharmacyPOS/$localVer+$localBuild (${Platform.operatingSystem})',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');

      final response = await request.close().timeout(
        const Duration(seconds: 12),
        onTimeout: () => throw TimeoutException('انتهت مهلة الاتصال بالخادم'),
      );

      if (response.statusCode != HttpStatus.ok) {
        return AppUpdateCheckResult.networkError(
          'استجاب الخادم برمز خطأ (${response.statusCode})',
        );
      }

      final body = await response.transform(utf8.decoder).join();
      final decoded = json.decode(body);
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateCheckResult.formatError(
          'بنية ملف التحديث غير صحيحة (توقع كائن JSON)',
        );
      }

      final manifest = AppUpdateManifest.fromJson(decoded);

      if (manifest.downloadUrl.isEmpty) {
        return AppUpdateCheckResult.formatError(
          'ملف التحديث لا يحتوي على رابط تنزيل صالح',
        );
      }

      // مقارنة الإصدار الحالي بالإصدار المتوفر
      final diff = compareSemanticVersions(
        manifest.version,
        localVer,
        manifest.buildNumber,
        localBuild,
      );

      if (diff > 0) {
        return AppUpdateCheckResult.available(manifest);
      } else {
        return AppUpdateCheckResult.upToDate();
      }
    } on SocketException catch (e) {
      return AppUpdateCheckResult.networkError(
        'تعذر الاتصال بالإنترنت أو الخادم: ${e.osError?.message ?? e.message}',
      );
    } on TimeoutException {
      return AppUpdateCheckResult.networkError(
        'انتهت مهلة محاولة الاتصال بخادم التحديثات',
      );
    } on FormatException catch (e) {
      return AppUpdateCheckResult.formatError(
        'تعذر قراءة بيانات التحديث: ${e.message}',
      );
    } catch (e) {
      return AppUpdateCheckResult.networkError('خطأ أثناء فحص التحديثات: $e');
    } finally {
      if (client == null) {
        httpClient?.close(force: true);
      }
    }
  }

  /// تنزيل حزمة التحديث مع تتبع التقدم وسرعة التنزيل والتحقق من SHA-256
  Stream<UpdateDownloadProgress> downloadUpdate({
    required AppUpdateManifest manifest,
    File? destinationFile,
    bool Function()? isCancelled,
  }) async* {
    final uri = Uri.tryParse(manifest.downloadUrl);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      throw FormatException(
        'رابط تنزيل الحزمة غير صالح: ${manifest.downloadUrl}',
      );
    }

    final target = destinationFile ?? await defaultInstallerLocation(manifest);
    if (!target.parent.existsSync()) {
      target.parent.createSync(recursive: true);
    }
    if (target.existsSync()) {
      try {
        target.deleteSync();
      } catch (_) {}
    }

    final sink = target.openWrite();
    final httpClient = _createClient();

    try {
      final request = await httpClient.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'PharmacyPOS/${AppInfo.fullVersion} Updater',
      );

      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'فشل تنزيل ملف التحديث (رمز الخطأ: ${response.statusCode})',
          uri: uri,
        );
      }

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : (manifest.fileSizeBytes ?? 0);

      var receivedBytes = 0;
      var lastTime = DateTime.now();
      var lastReceived = 0;
      var speed = 0.0;

      await for (final chunk in response) {
        if (isCancelled?.call() == true) {
          throw const UpdateCancelledException();
        }

        sink.add(chunk);
        receivedBytes += chunk.length;

        final now = DateTime.now();
        final elapsedMs = now.difference(lastTime).inMilliseconds;
        if (elapsedMs >= 400 || receivedBytes == totalBytes) {
          if (elapsedMs > 0) {
            final bytesSinceLast = receivedBytes - lastReceived;
            speed = (bytesSinceLast * 1000.0) / elapsedMs;
          }
          lastTime = now;
          lastReceived = receivedBytes;

          final progress = totalBytes > 0
              ? (receivedBytes / totalBytes).clamp(0.0, 1.0)
              : null;

          yield UpdateDownloadProgress(
            receivedBytes: receivedBytes,
            totalBytes: totalBytes,
            progress: progress,
            speedBytesPerSec: speed,
          );
        }
      }

      await sink.flush();
      await sink.close();

      // التحقق من البصمة المشفرة SHA-256 إن وُجدت في الـ Manifest
      if (manifest.sha256 != null && manifest.sha256!.isNotEmpty) {
        final calculatedHash = await calculateFileSha256(target);
        if (calculatedHash.toLowerCase() != manifest.sha256!.toLowerCase()) {
          try {
            target.deleteSync();
          } catch (_) {}
          throw UpdateVerificationException(
            'فشل التحقق من سلامة الملف: البصمة المشفرة لا تطابق خادم التحديثات.\n'
            'المتوقع: ${manifest.sha256}\nالفعلي: $calculatedHash',
          );
        }
      }
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (target.existsSync()) {
        try {
          target.deleteSync();
        } catch (_) {}
      }
      rethrow;
    } finally {
      if (client == null) {
        httpClient.close(force: true);
      }
    }
  }

  /// حساب بصمة SHA-256 لملف عبر Stream لتفادي استهلاك الذاكرة
  static Future<String> calculateFileSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// المسار الافتراضي لحفظ ملف المثبّت المنزّل
  static Future<File> defaultInstallerLocation(
    AppUpdateManifest manifest,
  ) async {
    final tempDir = Directory.systemTemp.path;
    final cleanVer = manifest.version.replaceAll(
      RegExp(r'[^a-zA-Z0-9\.\-_]'),
      '',
    );
    final filename = 'PharmacyPOS-Setup-$cleanVer.exe';
    final updatesDir = Directory(p.join(tempDir, 'pharmacy_pos_updates'));
    if (!updatesDir.existsSync()) {
      updatesDir.createSync(recursive: true);
    }
    return File(p.join(updatesDir.path, filename));
  }

  /// تشغيل ملف التثبيت ثم إغلاق التطبيق الحالي بسلاسة لإتمام التحديث
  Future<void> launchInstallerAndRestart(
    File installerFile, {
    bool silent = true,
  }) async {
    if (!installerFile.existsSync()) {
      throw FileSystemException(
        'ملف التحديث غير موجود في المسار المحدد',
        installerFile.path,
      );
    }

    if (!Platform.isWindows) {
      // للمنصات الأخرى
      debugPrint('Auto-update is currently supported for Windows desktop.');
      return;
    }

    final currentExe = Platform.resolvedExecutable;
    final runnerBat = File(
      p.join(Directory.systemTemp.path, 'pharmacy_pos_updater.bat'),
    );

    // سكريبت Batch لتحديث البرنامج:
    // 1. ينتظر ثانيتين ليضمن إغلاق نافذة فلاتر وتحرير ملفات الـ DLL
    // 2. يشغّل المثبّت المحدث (مع معلمات التثبيت التلقائي / الصامت)
    // 3. يعيد تشغيل البرنامج المحدّث تلقائياً فور انتهاء التثبيت
    // 4. يحذف السكربت المؤقت ذاتياً
    final silentArgs = silent
        ? '/SILENT /CLOSEAPPLICATIONS /NORESTART'
        : '/CLOSEAPPLICATIONS /NORESTART';

    final batScript =
        '''
@echo off
chcp 65001 > nul
timeout /t 2 /nobreak > nul
"%~1" $silentArgs
if %ERRORLEVEL% EQU 0 (
  start "" "%~2"
)
del "%~f0"
''';

    await runnerBat.writeAsString(batScript, encoding: utf8);

    // تشغيل السكربت كعملية منفصلة تماماً (detached) حتى تستمر بعد خروج التطبيق
    await Process.start('cmd.exe', [
      '/c',
      runnerBat.path,
      installerFile.path,
      currentExe,
    ], mode: ProcessStartMode.detached);

    // إنهاء التطبيق الحالي لتحرير قفل الملفات
    exit(0);
  }
}
