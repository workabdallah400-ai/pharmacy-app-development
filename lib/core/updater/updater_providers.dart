import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_info.dart';
import '../providers/core_providers.dart';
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
  });

  final UpdateStep step;
  final AppUpdateManifest? manifest;
  final UpdateDownloadProgress? downloadProgress;
  final File? installerFile;
  final String? errorMessage;
  final DateTime? lastChecked;
  final bool userInitiated;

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
    );
  }
}

class UpdaterNotifier extends Notifier<UpdaterState> {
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

  /// فحص وجود تحديثات
  Future<AppUpdateCheckResult> checkForUpdates({
    bool userInitiated = false,
  }) async {
    state = state.copyWith(
      step: UpdateStep.checking,
      errorMessage: () => null,
      userInitiated: userInitiated,
    );

    try {
      final db = ref.read(databaseHelperProvider);
      final settings = await db.getSettings();
      final customUrl = settings['update_manifest_url'];

      final result = await _updater.checkForUpdate(
        manifestUrl: customUrl?.isNotEmpty == true
            ? customUrl
            : AppInfo.defaultUpdateUrl,
      );

      final now = DateTime.now();

      if (result.isAvailable && result.manifest != null) {
        state = state.copyWith(
          step: UpdateStep.available,
          manifest: () => result.manifest,
          lastChecked: () => now,
        );
      } else if (result.isUpToDate) {
        state = state.copyWith(
          step: UpdateStep.upToDate,
          manifest: () => null,
          lastChecked: () => now,
        );
      } else {
        // خطأ شبكة أو خادم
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

  /// بدء تنزيل التحديث
  Future<void> startDownload() async {
    final manifest = state.manifest;
    if (manifest == null) return;

    _cancelled = false;
    state = state.copyWith(
      step: UpdateStep.downloading,
      errorMessage: () => null,
      downloadProgress: () => null,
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
      state = state.copyWith(
        step: UpdateStep.readyToInstall,
        installerFile: () => file,
        downloadProgress: () => null,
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

  /// إعادة تعيين الحالة إلى وضع البداية
  void dismiss() {
    state = state.copyWith(step: UpdateStep.idle, errorMessage: () => null);
  }
}

final updaterProvider = NotifierProvider<UpdaterNotifier, UpdaterState>(
  UpdaterNotifier.new,
);
