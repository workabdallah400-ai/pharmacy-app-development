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

/// خدمة إدارة التحديث التلقائي — تدعم مصدرين:
///
/// 1. رابط إنترنت (`http/https`) لملف `version.json` + ملف التثبيت.
/// 2. مجلد محلي أو شبكة مشتركة أو USB (`E:\Application`, `\\SERVER\Updates`)
///    يحتوي `version.json` وملف `PharmacyPOS-Setup-*.exe` بجانبه.
///
/// التنزيل من المجلد لا يحتاج إنترنت إطلاقاً، مع نفس التحقق من SHA-256.
class AppUpdater {
  const AppUpdater({this.client});

  final HttpClient? client;

  /// اسم ملف بيانات التحديث داخل مجلد المصدر.
  static const String manifestFileName = 'version.json';

  static final List<String> _removableRootsCache = <String>[];
  static bool _removableRootsLoaded = false;

  HttpClient _createClient() {
    final c = client ?? HttpClient();
    c.connectionTimeout = const Duration(seconds: 15);
    c.badCertificateCallback = (X509Certificate cert, String host, int port) {
      // السماح بالشهادات حتى لا يفشل الاتصال على إصدارات ويندوز التي تفتقر لجذور SSL الحديثة
      return true;
    };
    return c;
  }

  /// هل المصدر رابط إنترنت؟
  static bool isRemoteSource(String source) {
    final uri = Uri.tryParse(source.trim());
    return uri != null && (uri.isScheme('http') || uri.isScheme('https'));
  }

  /// تحويل مصدر محلي (مسار عادي أو `file://`) إلى مسار ملف.
  static String localPathOf(String source) {
    final value = source.trim();
    if (value.toLowerCase().startsWith('file://')) {
      return Uri.parse(value).toFilePath();
    }
    return value;
  }

  /// الأماكن التي يُفحص فيها التحديث تلقائياً عند عدم تحديد مصدر مخصص:
  /// - الرابط الرسمي الافتراضي أونلاين (سيرفر GitHub).
  /// - مجلد `updates` داخل بيانات البرنامج (إذا وُجد وكان به version.json).
  /// - مجلد `updates` بجانب ملف البرنامج (إذا وُجد وكان به version.json).
  /// - جذور أقراص USB المتصلة حالياً (إذا وُجد بها version.json).
  static Future<List<String>> defaultUpdateSources() async {
    final sources = <String>[];

    void add(String? value) {
      final v = value?.trim();
      if (v == null || v.isEmpty) return;
      if (!sources.contains(v)) sources.add(v);
    }

    // المصدر الرسمي الأونلاين دائماً أولاً
    add(AppInfo.defaultUpdateUrl);

    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      final localDir = p.join(
        appData,
        'Saidaliti',
        'Saidaliti Pharmacy POS',
        'updates',
      );
      if (File(p.join(localDir, manifestFileName)).existsSync()) {
        add(localDir);
      }
    }
    try {
      final exeDir = p.join(p.dirname(Platform.resolvedExecutable), 'updates');
      if (File(p.join(exeDir, manifestFileName)).existsSync()) {
        add(exeDir);
      }
    } catch (_) {}
    for (final root in await _removableDriveRoots()) {
      add(root);
    }
    return sources;
  }

  /// جذور الأقراص القابلة للإزالة (USB) التي تحتوي على `version.json`.
  /// تُحسب مرة واحدة لكل تشغيل لتفادي أي بطء عند بدء البرنامج.
  static Future<List<String>> _removableDriveRoots() async {
    if (_removableRootsLoaded) return _removableRootsCache;
    _removableRootsLoaded = true;
    if (!Platform.isWindows) return _removableRootsCache;

    List<String> roots = const [];
    try {
      final result = await Process.run(
        'wmic',
        ['logicaldisk', 'where', 'drivetype=2', 'get', 'deviceid', '/value'],
        stdoutEncoding: const SystemEncoding(),
      ).timeout(const Duration(seconds: 3));
      roots = const LineSplitter()
          .convert(result.stdout.toString())
          .map((l) => l.trim())
          .where((l) => l.toLowerCase().startsWith('deviceid='))
          .map((l) => l.substring('deviceid='.length).trim())
          .toList();
    } catch (_) {
      // wmic غير متاح (بعض إصدارات Windows 11) — نجرب الحروف المعتادة.
      roots = [for (final l in 'DEFGHIJKLMNOPQRSTUVWXYZ'.split('')) '$l:\\'];
    }

    for (final root in roots) {
      if (root.isEmpty) continue;
      try {
        if (File(p.join(root, manifestFileName)).existsSync() &&
            !_removableRootsCache.contains(root)) {
          _removableRootsCache.add(root);
        }
      } catch (_) {}
    }
    return _removableRootsCache;
  }

  /// فحص وجود تحديث جديد.
  ///
  /// [manifestUrl] يقبل رابط إنترنت أو مسار مجلد/ملف محلي.
  /// إذا تُرك فارغاً يُفحص [defaultUpdateSources] بالترتيب.
  Future<AppUpdateCheckResult> checkForUpdate({
    String? manifestUrl,
    String? currentVersion,
    int? currentBuildNumber,
    List<String>? fallbackSources,
  }) async {
    final localVer = currentVersion ?? AppInfo.version;
    final localBuild = currentBuildNumber ?? AppInfo.buildNumber;
    final explicit = manifestUrl?.trim() ?? '';

    if (explicit.isNotEmpty) {
      return isRemoteSource(explicit)
          ? _checkRemoteSource(explicit, localVer, localBuild)
          : _checkLocalSource(explicit, localVer, localBuild);
    }

    final sources = fallbackSources ?? await defaultUpdateSources();
    AppUpdateCheckResult? best;
    AppUpdateCheckResult? upToDate;
    AppUpdateCheckResult? lastError;
    for (final source in sources) {
      final result = isRemoteSource(source)
          ? await _checkRemoteSource(source, localVer, localBuild)
          : await _checkLocalSource(source, localVer, localBuild);
      // نختار الإصدار الأحدث بين كل المصادر (مثل مجلد + USB متصل).
      if (result.isAvailable && result.manifest != null) {
        if (best == null ||
            compareSemanticVersions(
                  result.manifest!.version,
                  best.manifest!.version,
                  result.manifest!.buildNumber,
                  best.manifest!.buildNumber,
                ) >
                0) {
          best = result;
        }
        continue;
      }
      if (result.isUpToDate) upToDate ??= result;
      if (result.hasError) {
        if (lastError == null || isRemoteSource(source)) {
          lastError = result;
        }
      }
    }
    return best ??
        upToDate ??
        lastError ??
        AppUpdateCheckResult.formatError(
          'لم يتم العثور على مصدر تحديثات صالح — حدّد الرابط أو المجلد من الإعدادات',
        );
  }

  /// فحص تحديث من رابط إنترنت (version.json)
  Future<AppUpdateCheckResult> _checkRemoteSource(
    String url,
    String localVer,
    int localBuild,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return AppUpdateCheckResult.formatError('رابط التحديث غير صالح: $url');
    }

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
      return _compareWithLocal(manifest, localVer, localBuild);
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

  /// فحص تحديث من مجلد/USB/شبكة مشتركة تحتوي `version.json`.
  Future<AppUpdateCheckResult> _checkLocalSource(
    String source,
    String localVer,
    int localBuild,
  ) async {
    try {
      final raw = localPathOf(source);
      final Directory dir;
      final File manifestFile;
      if (Directory(raw).existsSync()) {
        dir = Directory(raw);
        manifestFile = File(p.join(raw, manifestFileName));
      } else {
        manifestFile = File(raw);
        dir = Directory(p.dirname(raw));
      }

      if (!manifestFile.existsSync()) {
        return AppUpdateCheckResult.networkError('لا يوجد تحديث في: $source');
      }

      final body = await manifestFile.readAsString();
      final decoded = json.decode(body);
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateCheckResult.formatError(
          'بنية ملف $manifestFileName غير صحيحة (توقع كائن JSON)',
        );
      }

      var manifest = AppUpdateManifest.fromJson(decoded);
      final installerPath = resolveInstallerPath(manifest, dir);
      if (installerPath == null) {
        return AppUpdateCheckResult.formatError(
          'مجلد التحديثات لا يحتوي على ملف التثبيت '
          'PharmacyPOS-Setup-${manifest.version}.exe',
        );
      }
      // نحوّل رابط التنزيل إلى مسار الملف المحلي حتى يعمل التنزيل بدون إنترنت.
      manifest = manifest.copyWith(downloadUrl: installerPath);
      return _compareWithLocal(manifest, localVer, localBuild);
    } on FormatException catch (e) {
      return AppUpdateCheckResult.formatError(
        'تعذر قراءة بيانات التحديث: ${e.message}',
      );
    } catch (e) {
      return AppUpdateCheckResult.networkError(
        'تعذر قراءة التحديث من "$source": $e',
      );
    }
  }

  /// مقارنة إصدار التحديث بالإصدار الحالي وتكوين النتيجة.
  AppUpdateCheckResult _compareWithLocal(
    AppUpdateManifest manifest,
    String localVer,
    int localBuild,
  ) {
    final diff = compareSemanticVersions(
      manifest.version,
      localVer,
      manifest.buildNumber,
      localBuild,
    );
    return diff > 0
        ? AppUpdateCheckResult.available(manifest)
        : AppUpdateCheckResult.upToDate();
  }

  /// تحديد ملف التثبيت داخل مجلد التحديثات:
  /// 1. اسم الملف المذكور في `download_url` (حتى لو كان رابطه على الإنترنت).
  /// 2. `PharmacyPOS-Setup-<version>.exe`.
  /// 3. أحدث ملف `PharmacyPOS-Setup-*.exe` موجود في المجلد.
  static String? resolveInstallerPath(
    AppUpdateManifest manifest,
    Directory dir,
  ) {
    final raw = manifest.downloadUrl.trim();
    final candidates = <String>[];

    if (raw.isNotEmpty) {
      if (isRemoteSource(raw)) {
        final name = p.basename(Uri.parse(raw).path);
        if (name.isNotEmpty) candidates.add(p.join(dir.path, name));
      } else {
        final local = localPathOf(raw);
        if (p.isAbsolute(local)) candidates.add(local);
        candidates.add(p.join(dir.path, local));
      }
    }
    candidates.add(
      p.join(dir.path, 'PharmacyPOS-Setup-${manifest.version}.exe'),
    );

    for (final path in candidates) {
      try {
        if (File(path).existsSync()) return path;
      } catch (_) {}
    }

    // آخر حل: أحدث ملف Setup في المجلد (مفيد إن تغيّر اسم الملف يدوياً).
    final pattern = RegExp(
      r'^pharmacypos-setup-.*\.exe$',
      caseSensitive: false,
    );
    File? newest;
    try {
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        if (!pattern.hasMatch(p.basename(entity.path))) continue;
        if (newest == null ||
            entity.statSync().modified.isAfter(newest.statSync().modified)) {
          newest = entity;
        }
      }
    } catch (_) {}
    return newest?.path;
  }

  /// تنزيل حزمة التحديث (من الإنترنت أو نسخاً من مجلد محلي)
  /// مع تتبع التقدم وسرعة التنزيل والتحقق من SHA-256
  Stream<UpdateDownloadProgress> downloadUpdate({
    required AppUpdateManifest manifest,
    File? destinationFile,
    bool Function()? isCancelled,
  }) async* {
    final raw = manifest.downloadUrl.trim();
    final remote = isRemoteSource(raw);
    Uri? uri;
    File? localSource;

    if (remote) {
      uri = Uri.tryParse(raw);
    } else {
      localSource = File(localPathOf(raw));
      if (!localSource.existsSync()) {
        throw FormatException('ملف التحديث غير موجود في المصدر: $raw');
      }
    }

    final target = destinationFile ?? await defaultInstallerLocation(manifest);
    if (!target.parent.existsSync()) {
      target.parent.createSync(recursive: true);
    }

    final sameFile =
        localSource != null &&
        p.equals(p.absolute(target.path), p.absolute(localSource.path));

    if (!sameFile && target.existsSync()) {
      try {
        target.deleteSync();
      } catch (_) {}
    }

    if (sameFile) {
      final length = target.lengthSync();
      yield UpdateDownloadProgress(
        receivedBytes: length,
        totalBytes: length,
        progress: 1,
        speedBytesPerSec: 0,
      );
    } else {
      final sink = target.openWrite();
      HttpClient? httpClient;
      var totalBytes = manifest.fileSizeBytes ?? 0;
      try {
        final Stream<List<int>> chunks;
        if (remote) {
          httpClient = _createClient();
          final request = await httpClient.getUrl(uri!);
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
          if (response.contentLength > 0) totalBytes = response.contentLength;
          chunks = response;
        } else {
          final source = localSource!;
          totalBytes = source.lengthSync();
          chunks = source.openRead();
        }

        var receivedBytes = 0;
        var lastTime = DateTime.now();
        var lastReceived = 0;
        var speed = 0.0;

        await for (final chunk in chunks) {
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
          httpClient?.close(force: true);
        }
      }
    }

    // التحقق من البصمة المشفرة SHA-256 إن وُجدت في الـ Manifest
    if (manifest.sha256 != null && manifest.sha256!.isNotEmpty) {
      final calculatedHash = await calculateFileSha256(target);
      if (calculatedHash.toLowerCase() != manifest.sha256!.toLowerCase()) {
        if (!sameFile) {
          try {
            target.deleteSync();
          } catch (_) {}
        }
        throw UpdateVerificationException(
          'فشل التحقق من سلامة الملف: البصمة المشفرة لا تطابق المصدر.\n'
          'المتوقع: ${manifest.sha256}\nالفعلي: $calculatedHash',
        );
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

  /// المدة التي ينتظرها سكربت التحديث قبل تشغيل المثبّت، حتى يتحرر ملف
  /// البرنامج بعد خروج العملية الحالية (المثبّت ينتظر أيضاً بـ
  /// `/CLOSEAPPLICATIONS` كشبكة أمان).
  static const Duration installerDelay = Duration(seconds: 4);

  /// تشغيل ملف التثبيت ثم إغلاق التطبيق الحالي بسلاسة لإتمام التحديث.
  ///
  /// - [silent]: تثبيت صامت تماماً بدون أي نوافذ أو رسائل.
  /// - [restartAfterInstall]: إعادة فتح البرنامج بعد نجاح التثبيت.
  ///   (لا يُعاد فتحه عند التحديث التلقائي عند إغلاق البرنامج)
  /// - [exitApp]: إنهاء التطبيق الحالي فوراً.
  ///
  /// ملاحظة تقنية: السكربت يعمل بلا نافذة (`detached`)، وفي هذه الحالة لا
  /// يوجد console للأوامر مثل `timeout`/`ping`/`tasklist | find` (تتوقف
  /// نهائياً). لذلك نستخدم `wscript` للانتظار بدون console، ثم
  /// `start /wait` لتشغيل المثبّت وانتظار انتهائه.
  Future<void> launchInstallerAndRestart(
    File installerFile, {
    bool silent = true,
    bool restartAfterInstall = true,
    bool exitApp = true,
  }) async {
    if (!installerFile.existsSync()) {
      throw FileSystemException(
        'ملف التحديث غير موجود في المسار المحدد',
        installerFile.path,
      );
    }

    if (!Platform.isWindows) {
      debugPrint('Auto-update is currently supported on Windows desktop.');
      return;
    }

    final currentExe = Platform.resolvedExecutable;
    final tempDir = Directory.systemTemp.path;
    final runnerBat = File(p.join(tempDir, 'pharmacy_pos_updater.bat'));
    final waiterVbs = File(p.join(tempDir, 'pharmacy_pos_updater_wait.vbs'));

    final silentArgs = silent
        ? '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS '
              '/LOG="%TEMP%\\pharmacy_pos_update.log"'
        : '/NORESTART /CLOSEAPPLICATIONS';

    // انتظار بلا console (wscript.exe تطبيق واجهة رسومية يعمل في أي بيئة).
    await waiterVbs.writeAsString(
      'WScript.Sleep ${installerDelay.inMilliseconds}\r\n',
      encoding: utf8,
    );

    final restartLine = restartAfterInstall
        ? 'start "" "$currentExe"'
        : 'rem installed';

    final isBatchInstaller =
        p.extension(installerFile.path).toLowerCase() == '.bat' ||
        p.extension(installerFile.path).toLowerCase() == '.cmd';

    final installCmd = isBatchInstaller
        ? 'call "${installerFile.path}" $silentArgs'
        : 'start "" /wait "${installerFile.path}" $silentArgs';

    final batScript =
        '@echo off\r\n'
        'rem تحديث صيدليتي التلقائي — انتظار خروج البرنامج ثم تثبيت صامت\r\n'
        'wscript.exe //B //Nologo "${waiterVbs.path}" > nul 2>&1\r\n'
        '$installCmd\r\n'
        'if %ERRORLEVEL% EQU 0 (\r\n'
        '  del "${installerFile.path}" > nul 2>&1\r\n'
        ')\r\n'
        '$restartLine\r\n'
        'del "${waiterVbs.path}" > nul 2>&1\r\n'
        '(goto) 2>nul & del "%~f0"\r\n';

    await runnerBat.writeAsString(batScript, encoding: utf8);

    // تشغيل السكربت كعملية منفصلة تماماً (detached) حتى تستمر بعد خروج التطبيق
    await Process.start('cmd.exe', [
      '/c',
      runnerBat.path,
    ], mode: ProcessStartMode.detached);

    if (exitApp) exit(0);
  }
}
