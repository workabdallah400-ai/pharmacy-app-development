import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_pos/core/updater/app_update_manifest.dart';
import 'package:pharmacy_pos/core/updater/app_updater.dart';

/// اختبارات مصدر التحديث المحلي (مجلد مشترك / USB) — التحديث التلقائي بدون إنترنت.
void main() {
  late Directory root;
  const installerBytes = 'PharmacyPOS setup file content v1.4.4';

  Future<File> writeInstaller(Directory dir, String version) async {
    final file = File(p.join(dir.path, 'PharmacyPOS-Setup-$version.exe'));
    await file.writeAsString(installerBytes);
    return file;
  }

  Future<File> writeManifest(
    Directory dir, {
    required String version,
    int buildNumber = 9,
    String? downloadUrl,
    String? sha256,
    int? size,
    bool mandatory = false,
  }) async {
    final file = File(p.join(dir.path, AppUpdater.manifestFileName));
    await file.writeAsString(
      jsonEncode({
        'version': version,
        'build_number': buildNumber,
        'title': 'تحديث $version',
        'release_notes': '• تحديث تلقائي',
        'download_url':
            downloadUrl ??
            'https://raw.githubusercontent.com/saidaliti/pharmacy_pos/main/releases/PharmacyPOS-Setup-$version.exe',
        'file_size_bytes': size ?? installerBytes.length,
        'sha256': ?sha256,
        'mandatory': mandatory,
      }),
    );
    return file;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ppos_update_test_');
  });

  tearDown(() async {
    if (root.existsSync()) {
      try {
        root.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('يقرأ التحديث من مجلد ويحوّل رابط الإنترنت إلى ملف محلي', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    await writeInstaller(dir, '1.4.4');
    await writeManifest(dir, version: '1.4.4', buildNumber: 9);

    const updater = AppUpdater();
    final result = await updater.checkForUpdate(
      manifestUrl: dir.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    expect(result.status, UpdateCheckStatus.available);
    expect(result.manifest!.version, '1.4.4');
    expect(File(result.manifest!.downloadUrl).existsSync(), isTrue);
    expect(
      p.basename(result.manifest!.downloadUrl),
      'PharmacyPOS-Setup-1.4.4.exe',
    );
  });

  test('يعتبر الإصدار الحالي محدثاً عند تطابق المجلد', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    await writeInstaller(dir, '1.4.3');
    await writeManifest(dir, version: '1.4.3', buildNumber: 8);

    const updater = AppUpdater();
    final result = await updater.checkForUpdate(
      manifestUrl: dir.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    expect(result.status, UpdateCheckStatus.upToDate);
  });

  test('يخطئ بوضوح إذا لم يوجد ملف التثبيت بجانب version.json', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    await writeManifest(dir, version: '1.4.4');

    const updater = AppUpdater();
    final result = await updater.checkForUpdate(
      manifestUrl: dir.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    expect(result.hasError, isTrue);
  });

  test('يقبل مسار ملف version.json مباشرة', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    await writeInstaller(dir, '1.4.4');
    final manifest = await writeManifest(dir, version: '1.4.4');

    const updater = AppUpdater();
    final result = await updater.checkForUpdate(
      manifestUrl: manifest.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    expect(result.status, UpdateCheckStatus.available);
  });

  test('يختار أحدث إصدار بين عدة مصادر (updates + USB)', () async {
    final local = await Directory(p.join(root.path, 'updates')).create();
    await writeInstaller(local, '1.4.4');
    await writeManifest(local, version: '1.4.4', buildNumber: 9);

    final usb = await Directory(p.join(root.path, 'usb')).create();
    await writeInstaller(usb, '1.5.0');
    await writeManifest(usb, version: '1.5.0', buildNumber: 10);

    const updater = AppUpdater();
    final result = await updater.checkForUpdate(
      fallbackSources: [local.path, usb.path],
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    expect(result.manifest!.version, '1.5.0');
  });

  test('يتجاهل المجلدات غير الموجودة ويكتفي بالمصدر الصالح', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    await writeInstaller(dir, '1.4.4');
    await writeManifest(dir, version: '1.4.4');

    const updater = AppUpdater();
    final result = await updater.checkForUpdate(
      fallbackSources: [p.join(root.path, 'missing'), dir.path],
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    expect(result.status, UpdateCheckStatus.available);
  });

  test('ينسخ التحديث من المجلد ويتحقق من البصمة', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    final source = await writeInstaller(dir, '1.4.4');
    final hash = sha256.convert(await source.readAsBytes()).toString();
    await writeManifest(dir, version: '1.4.4', sha256: hash);

    const updater = AppUpdater();
    final check = await updater.checkForUpdate(
      manifestUrl: dir.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    final target = File(p.join(root.path, 'downloaded.exe'));
    final progress = await updater
        .downloadUpdate(manifest: check.manifest!, destinationFile: target)
        .toList();

    expect(progress, isNotEmpty);
    expect(target.existsSync(), isTrue);
    expect(await target.readAsString(), installerBytes);
  });

  test('يرفض ملفاً محلياً ببصمة خاطئة ويحذفه', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    await writeInstaller(dir, '1.4.4');
    await writeManifest(
      dir,
      version: '1.4.4',
      sha256:
          '0000000000000000000000000000000000000000000000000000000000000000',
    );

    const updater = AppUpdater();
    final check = await updater.checkForUpdate(
      manifestUrl: dir.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    final target = File(p.join(root.path, 'downloaded.exe'));
    await expectLater(
      updater
          .downloadUpdate(manifest: check.manifest!, destinationFile: target)
          .drain<void>(),
      throwsA(isA<UpdateVerificationException>()),
    );
    expect(target.existsSync(), isFalse);
  });

  test('لا يحذف ملف المصدر إن كان هو ملف التنزيل نفسه', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    final source = await writeInstaller(dir, '1.4.4');
    final hash = sha256.convert(await source.readAsBytes()).toString();
    await writeManifest(dir, version: '1.4.4', sha256: hash);

    const updater = AppUpdater();
    final check = await updater.checkForUpdate(
      manifestUrl: dir.path,
      currentVersion: '1.4.3',
      currentBuildNumber: 8,
    );

    final progress = await updater
        .downloadUpdate(manifest: check.manifest!, destinationFile: source)
        .toList();

    expect(progress.single.progress, 1);
    expect(source.existsSync(), isTrue);
  });

  test('resolveInstallerPath يجد الملف بأسماء مختلفة داخل المجلد', () async {
    final dir = await Directory(p.join(root.path, 'dist')).create();
    final file = File(p.join(dir.path, 'PharmacyPOS-Setup-custom.exe'));
    await file.writeAsString('x');

    final path = AppUpdater.resolveInstallerPath(
      const AppUpdateManifest(
        version: '1.4.4',
        buildNumber: 9,
        title: 't',
        releaseNotes: 'n',
        downloadUrl: 'https://example.com/PharmacyPOS-Setup-1.4.4.exe',
      ),
      dir,
    );

    expect(path, file.path);
  });
}
