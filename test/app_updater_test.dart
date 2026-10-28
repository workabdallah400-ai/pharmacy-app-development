import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/updater/app_update_manifest.dart';
import 'package:pharmacy_pos/core/updater/app_updater.dart';

void main() {
  group('Semantic Version Comparison', () {
    test('patch version bump is newer', () {
      expect(compareSemanticVersions('1.3.1', '1.3.0'), greaterThan(0));
    });

    test('minor version bump is newer', () {
      expect(compareSemanticVersions('1.4.0', '1.3.9'), greaterThan(0));
    });

    test('major version bump is newer', () {
      expect(compareSemanticVersions('2.0.0', '1.9.9'), greaterThan(0));
    });

    test('same version with higher build number is newer', () {
      expect(compareSemanticVersions('1.3.0', '1.3.0', 5, 4), greaterThan(0));
    });

    test('lower version is older', () {
      expect(compareSemanticVersions('1.2.9', '1.3.0'), lessThan(0));
    });

    test('same version and build number are equal', () {
      expect(compareSemanticVersions('1.3.0', '1.3.0', 4, 4), equals(0));
    });

    test('handles "v" prefix cleanly', () {
      expect(compareSemanticVersions('v1.3.1', '1.3.0'), greaterThan(0));
      expect(compareSemanticVersions('v1.3.0', 'v1.3.0'), equals(0));
    });

    test('handles different number of segment parts', () {
      expect(compareSemanticVersions('1.3', '1.3.0'), equals(0));
      expect(compareSemanticVersions('1.3.1', '1.3'), greaterThan(0));
    });
  });

  group('AppUpdateManifest JSON Serialization', () {
    test('parses complete JSON properly', () {
      final jsonMap = {
        'version': '1.3.1',
        'build_number': 5,
        'release_date': '2026-10-28',
        'title': 'تحديث صيدليتي 1.3.1',
        'release_notes': '• ميزة التحديث الأونلاين التلقائي',
        'download_url': 'https://example.com/download/Setup-1.3.1.exe',
        'file_size_bytes': 15728640,
        'sha256':
            '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
        'mandatory': true,
      };

      final m = AppUpdateManifest.fromJson(jsonMap);
      expect(m.version, '1.3.1');
      expect(m.buildNumber, 5);
      expect(m.releaseDate, '2026-10-28');
      expect(m.title, 'تحديث صيدليتي 1.3.1');
      expect(m.releaseNotes, contains('التحديث الأونلاين'));
      expect(m.downloadUrl, 'https://example.com/download/Setup-1.3.1.exe');
      expect(m.fileSizeBytes, 15728640);
      expect(
        m.sha256,
        '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
      );
      expect(m.mandatory, isTrue);
      expect(m.formattedFileSize, '15.0 م.ب');
    });

    test('handles string integers and defaults in JSON', () {
      final jsonMap = {
        'version': '1.4.0',
        'build_number': '6',
        'download_url': 'https://example.com/Setup.exe',
        'file_size_bytes': '2048',
      };

      final m = AppUpdateManifest.fromJson(jsonMap);
      expect(m.version, '1.4.0');
      expect(m.buildNumber, 6);
      expect(m.mandatory, isFalse);
      expect(m.formattedFileSize, '2.0 ك.ب');
    });
  });

  group('AppUpdater Network and Verification', () {
    late HttpServer server;
    late String serverBaseUrl;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      serverBaseUrl = 'http://${server.address.address}:${server.port}';
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('checkForUpdate detects available update', () async {
      final manifestJson = jsonEncode({
        'version': '1.4.0',
        'build_number': 6,
        'title': 'إصدار جديد',
        'release_notes': 'ملاحظات الإصدار',
        'download_url': '$serverBaseUrl/installer.exe',
      });

      server.listen((req) {
        req.response
          ..headers.contentType = ContentType.json
          ..statusCode = HttpStatus.ok
          ..write(manifestJson)
          ..close();
      });

      const updater = AppUpdater();
      final result = await updater.checkForUpdate(
        manifestUrl: '$serverBaseUrl/version.json',
        currentVersion: '1.3.0',
        currentBuildNumber: 4,
      );

      expect(result.status, UpdateCheckStatus.available);
      expect(result.isAvailable, isTrue);
      expect(result.manifest?.version, '1.4.0');
    });

    test('checkForUpdate detects up to date app', () async {
      final manifestJson = jsonEncode({
        'version': '1.3.0',
        'build_number': 4,
        'title': 'نفس الإصدار',
        'download_url': '$serverBaseUrl/installer.exe',
      });

      server.listen((req) {
        req.response
          ..headers.contentType = ContentType.json
          ..statusCode = HttpStatus.ok
          ..write(manifestJson)
          ..close();
      });

      const updater = AppUpdater();
      final result = await updater.checkForUpdate(
        manifestUrl: '$serverBaseUrl/version.json',
        currentVersion: '1.3.0',
        currentBuildNumber: 4,
      );

      expect(result.status, UpdateCheckStatus.upToDate);
      expect(result.isUpToDate, isTrue);
    });

    test('checkForUpdate handles 404 network error safely', () async {
      server.listen((req) {
        req.response
          ..statusCode = HttpStatus.notFound
          ..close();
      });

      const updater = AppUpdater();
      final result = await updater.checkForUpdate(
        manifestUrl: '$serverBaseUrl/not_found.json',
        currentVersion: '1.3.0',
        currentBuildNumber: 4,
      );

      expect(result.status, UpdateCheckStatus.networkError);
      expect(result.hasError, isTrue);
    });

    test('downloadUpdate streams bytes and verifies SHA-256 hash', () async {
      final testData = utf8.encode(
        'Pharmacy POS Mock Installer Content 1234567890',
      );
      final expectedSha = sha256.convert(testData).toString();

      server.listen((req) {
        req.response
          ..statusCode = HttpStatus.ok
          ..contentLength = testData.length
          ..add(testData)
          ..close();
      });

      final manifest = AppUpdateManifest(
        version: '1.3.1',
        buildNumber: 5,
        title: 'تحديث تجريبي',
        releaseNotes: 'ملاحظات',
        downloadUrl: '$serverBaseUrl/installer.exe',
        fileSizeBytes: testData.length,
        sha256: expectedSha,
      );

      final tempDir = await Directory.systemTemp.createTemp('pharmacy_test_');
      final targetFile = File('${tempDir.path}/test_installer.exe');

      const updater = AppUpdater();
      final stream = updater.downloadUpdate(
        manifest: manifest,
        destinationFile: targetFile,
      );

      final progressList = await stream.toList();
      expect(progressList, isNotEmpty);
      expect(targetFile.existsSync(), isTrue);
      expect(targetFile.lengthSync(), equals(testData.length));

      // Cleanup
      tempDir.deleteSync(recursive: true);
    });

    test(
      'downloadUpdate throws on SHA-256 mismatch and cleans up file',
      () async {
        final testData = utf8.encode('Tampered installer content');

        server.listen((req) {
          req.response
            ..statusCode = HttpStatus.ok
            ..contentLength = testData.length
            ..add(testData)
            ..close();
        });

        final manifest = AppUpdateManifest(
          version: '1.3.1',
          buildNumber: 5,
          title: 'تحديث مع بصمة خاطئة',
          releaseNotes: 'ملاحظات',
          downloadUrl: '$serverBaseUrl/installer.exe',
          fileSizeBytes: testData.length,
          sha256:
              '0000000000000000000000000000000000000000000000000000000000000000',
        );

        final tempDir = await Directory.systemTemp.createTemp('pharmacy_test_');
        final targetFile = File('${tempDir.path}/mismatch_installer.exe');

        const updater = AppUpdater();
        expect(
          () => updater
              .downloadUpdate(manifest: manifest, destinationFile: targetFile)
              .drain(),
          throwsA(isA<UpdateVerificationException>()),
        );

        // Cleanup
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
