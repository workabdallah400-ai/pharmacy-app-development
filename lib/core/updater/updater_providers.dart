import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_info.dart';
import '../providers/core_providers.dart';
import '../providers/license_provider.dart';
import '../security/hardware_id.dart';
import '../security/license_codec.dart';
import '../security/license_service.dart';
import 'app_update_manifest.dart';
import 'app_updater.dart';

enum UpdateStep {
  idle,
  checking,
  available,
  upToDate,
  downloading,
  readyToInstall,
  error,
}

class UpdaterState {
  const UpdaterState({
    this.step = UpdateStep.idle,
    this.manifest,
    this.downloadProgress,
    this.installerFile,
    this.errorMessage,
    this.lastChecked,
    this.userInitiated = false,
    this.automatic = false,
  });

  final UpdateStep step;
  final AppUpdateManifest? manifest;
  final UpdateDownloadProgress? downloadProgress;
  final File? installerFile;
  final String? errorMessage;
  final DateTime? lastChecked;

  /// هل بدأ الفحص من المستخدم (زر «فحص الآن») — لعرض الأخطاء بوضوح.
  final bool userInitiated;

  /// هل جرى الفحص/التنزيل تلقائياً في الخلفية دون تدخل المستخدم.
  final bool automatic;

  bool get isChecking => step == UpdateStep.checking;
  bool get isAvailable => step == UpdateStep.available && manifest != null;
  bool get isUpToDate => step == UpdateStep.upToDate;
  bool get isDownloading => step == UpdateStep.downloading;
  bool get isReadyToInstall =>
      step == UpdateStep.readyToInstall && installerFile != null;
  bool get hasError => step == UpdateStep.error;

  UpdaterState copyWith({
    UpdateStep? step,
    AppUpdateManifest? Function()? manifest,
    UpdateDownloadProgress? Function()? downloadProgress,
    File? Function()? installerFile,
    String? Function()? errorMessage,
    DateTime? Function()? lastChecked,
    bool? userInitiated,
    bool? automatic,
  }) {
    return UpdaterState(
      step: step ?? this.step,
      manifest: manifest != null ? manifest() : this.manifest,
      downloadProgress: downloadProgress != null
          ? downloadProgress()
          : this.downloadProgress,
      installerFile: installerFile != null
          ? installerFile()
          : this.installerFile,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      lastChecked: lastChecked != null ? lastChecked() : this.lastChecked,
      userInitiated: userInitiated ?? this.userInitiated,
      automatic: automatic ?? this.automatic,
    );
  }
}

class UpdaterNotifier extends Notifier<UpdaterState> {
  /// إعدادات تُحفظ في قاعدة البيانات لاستكمال التحديث بعد إعادة فتح البرنامج.
  static const String pendingManifestKey = 'pending_update_manifest';
  static const String pendingPathKey = 'pending_update_path';

  StreamSubscription<UpdateDownloadProgress>? _downloadSub;
  bool _cancelled = false;

  @override
  UpdaterState build() {
    ref.onDispose(() {
      _downloadSub?.cancel();
    });
    return const UpdaterState();
  }

  AppUpdater get _updater => const AppUpdater();

  /// فحص وجود تحديثات.
  ///
  /// [autoDownload] ينزّل التحديث تلقائياً بمجرد اكتشافه (بدون أي نافذة).
  Future<AppUpdateCheckResult> checkForUpdates({
    bool userInitiated = false,
    bool autoDownload = false,
  }) async {
    state = state.copyWith(
      step: UpdateStep.checking,
      errorMessage: () => null,
      userInitiated: userInitiated,
      automatic: !userInitiated,
    );

    try {
      final db = ref.read(databaseHelperProvider);
      final settings = await db.getSettings();
      final customUrl = settings['update_manifest_url']?.trim();

      final result = await _updater.checkForUpdate(
        manifestUrl: customUrl?.isNotEmpty == true ? customUrl : null,
      );

      // فحص هل تم إدراج هذا الجهاز في قائمة التراخيص الملغاة سحابياً
      if (result.manifest != null &&
          result.manifest!.revokedMachineIds.isNotEmpty) {
        final allIds = await HardwareId.getAllHardwareIds();
        final cleanAll = allIds.map(LicenseCodec.cleanMachineId).toSet();
        final isRevoked = result.manifest!.revokedMachineIds.any((r) {
          final cleanR = LicenseCodec.cleanMachineId(r);
          return cleanAll.contains(cleanR);
        });
        if (isRevoked) {
          final db = await ref.read(databaseHelperProvider).database;
          await LicenseService.instance.deactivate(
            db,
            reason: 'REMOTE_REVOKED_MANIFEST',
          );
          ref.read(licenseProvider.notifier).refresh();
        }
      }

      final now = DateTime.now();

      if (result.isAvailable && result.manifest != null) {
        state = state.copyWith(
          step: UpdateStep.available,
          manifest: () => result.manifest,
          lastChecked: () => now,
        );
        if (autoDownload) {
          await startDownload(automatic: true);
        }
      } else if (result.isUpToDate) {
        state = state.copyWith(
          step: UpdateStep.upToDate,
          manifest: () => null,
          lastChecked: () => now,
        );
      } else {
        // خطأ شبكة أو خادم — لا نزعج المستخدم في الفحص التلقائي
        state = state.copyWith(
          step: userInitiated ? UpdateStep.error : UpdateStep.idle,
          errorMessage: () => result.errorMessage ?? 'تعذر فحص التحديثات',
          lastChecked: () => now,
        );
      }
      return result;
    } catch (e) {
      final now = DateTime.now();
      state = state.copyWith(
        step: userInitiated ? UpdateStep.error : UpdateStep.idle,
        errorMessage: () => '$e',
        lastChecked: () => now,
      );
      return AppUpdateCheckResult.networkError('$e', checkedAt: now);
    }
  }

  /// بدء تنزيل التحديث [automatic] = تنزيل صامت في الخلفية.
  Future<void> startDownload({bool automatic = false}) async {
    final manifest = state.manifest;
    if (manifest == null) return;

    _cancelled = false;
    state = state.copyWith(
      step: UpdateStep.downloading,
      errorMessage: () => null,
      downloadProgress: () => null,
      automatic: automatic,
    );

    try {
      final stream = _updater.downloadUpdate(
        manifest: manifest,
        isCancelled: () => _cancelled,
      );

      await for (final progress in stream) {
        if (_cancelled) break;
        state = state.copyWith(downloadProgress: () => progress);
      }

      if (_cancelled) {
        state = state.copyWith(
          step: UpdateStep.available,
          downloadProgress: () => null,
        );
        return;
      }

      final file = await AppUpdater.defaultInstallerLocation(manifest);
      await _savePending(manifest, file);
      state = state.copyWith(
        step: UpdateStep.readyToInstall,
        installerFile: () => file,
        downloadProgress: () => null,
        errorMessage: () => null,
      );
    } on UpdateCancelledException {
      state = state.copyWith(
        step: UpdateStep.available,
        downloadProgress: () => null,
      );
    } catch (e) {
      state = state.copyWith(
        step: UpdateStep.error,
        errorMessage: () => 'فشل التنزيل: $e',
        downloadProgress: () => null,
      );
    }
  }

  /// إلغاء التنزيل الجاري
  void cancelDownload() {
    _cancelled = true;
    _downloadSub?.cancel();
    _downloadSub = null;
    state = state.copyWith(
      step: UpdateStep.available,
      downloadProgress: () => null,
    );
  }

  /// استعادة تحديث نُزّل في جلسة سابقة ولم يُثبَّت بعد
  /// (يُثبَّت تلقائياً عند إغلاق البرنامج).
  Future<AppUpdateManifest?> restorePendingUpdate() async {
    if (state.step == UpdateStep.readyToInstall) return state.manifest;
    try {
      final db = ref.read(databaseHelperProvider);
      final settings = await db.getSettings();
      final rawJson = settings[pendingManifestKey];
      final path = settings[pendingPathKey];
      if (rawJson == null || rawJson.isEmpty || path == null || path.isEmpty) {
        return null;
      }

      final decoded = json.decode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final manifest = AppUpdateManifest.fromJson(decoded);
      final file = File(path);

      final cmp = compareSemanticVersions(
        manifest.version,
        AppInfo.version,
        manifest.buildNumber,
        AppInfo.buildNumber,
      );

      if (cmp <= 0) {
        // التحديث مُثبَّت بالفعل — تنظيف الملف المؤقت والإعدادات.
        await _clearPending(deleteFile: true);
        return null;
      }
      if (!file.existsSync()) {
        await _clearPending();
        return null;
      }

      state = state.copyWith(
        step: UpdateStep.readyToInstall,
        manifest: () => manifest,
        installerFile: () => file,
        errorMessage: () => null,
        automatic: true,
      );
      return manifest;
    } catch (_) {
      return null;
    }
  }

  /// تثبيت التحديث المكتمل وإعادة تشغيل البرنامج
  Future<void> installAndRestart({bool silent = true}) async {
    final file = state.installerFile;
    if (file == null || !file.existsSync()) {
      state = state.copyWith(
        step: UpdateStep.error,
        errorMessage: () => 'ملف التحديث غير موجود، يرجى إعادة التنزيل',
      );
      return;
    }

    await _updater.launchInstallerAndRestart(file, silent: silent);
  }

  /// تثبيت التحديث الجاهز عند إغلاق البرنامج (بدون إعادة فتحه).
  ///
  /// يعيد `true` إذا جرى جدولة تثبيت فعلي.
  Future<bool> installPendingOnExit() async {
    if (state.step != UpdateStep.readyToInstall) return false;
    final file = state.installerFile;
    if (file == null || !file.existsSync()) return false;

    await _updater.launchInstallerAndRestart(
      file,
      silent: true,
      restartAfterInstall: false,
      exitApp: false,
    );
    return true;
  }

  /// إعادة تعيين الحالة إلى وضع البداية
  void dismiss() {
    state = state.copyWith(step: UpdateStep.idle, errorMessage: () => null);
  }

  Future<void> _savePending(AppUpdateManifest manifest, File file) async {
    try {
      final db = ref.read(databaseHelperProvider);
      await db.setSetting(pendingManifestKey, json.encode(manifest.toJson()));
      await db.setSetting(pendingPathKey, file.path);
    } catch (_) {
      // عدم حفظ الحالة لا يمنع التثبيت اليدوي الآن.
    }
  }

  Future<void> _clearPending({bool deleteFile = false}) async {
    try {
      final db = ref.read(databaseHelperProvider);
      await db.setSetting(pendingManifestKey, '');
      await db.setSetting(pendingPathKey, '');
      if (deleteFile) {
        final file = state.installerFile;
        if (file != null && file.existsSync()) file.deleteSync();
      }
    } catch (_) {}
  }
}

final updaterProvider = NotifierProvider<UpdaterNotifier, UpdaterState>(
  UpdaterNotifier.new,
);
