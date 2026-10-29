import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_pos/core/updater/app_updater.dart';

/// اختبار سكربت التثبيت الصامت الذي يعمل بعد إغلاق البرنامج.
void main() {
  test('سكربت التحديث ينتظر قليلاً ثم يثبّت صامتاً ويحذف الملف', () async {
    if (!Platform.isWindows) return;

    final dir = await Directory.systemTemp.createTemp('ppos_bat_test_');
    addTearDown(() {
      try {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      } catch (_) {}
    });

    final logFile = File(p.join(dir.path, 'args.log'));
    final dummyInstaller = File(p.join(dir.path, 'dummy_setup.bat'));
    await dummyInstaller.writeAsString(
      '@echo off\r\n'
      'echo %* > "${logFile.path}"\r\n'
      'exit /b 0\r\n',
    );

    final started = DateTime.now();
    await const AppUpdater().launchInstallerAndRestart(
      dummyInstaller,
      silent: true,
      restartAfterInstall: false,
      exitApp: false,
    );

    for (var i = 0; i < 80 && !logFile.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    expect(logFile.existsSync(), isTrue, reason: 'لم يُشغَّل المثبّت إطلاقاً');
    final elapsed = DateTime.now().difference(started);
    expect(
      elapsed,
      greaterThanOrEqualTo(const Duration(seconds: 3)),
      reason: 'يجب الانتظار حتى يتحرر ملف البرنامج قبل التثبيت',
    );

    final args = await logFile.readAsString();
    expect(args, contains('/VERYSILENT'));
    expect(args, contains('/SUPPRESSMSGBOXES'));
    expect(args, contains('/NORESTART'));
    expect(args, contains('/CLOSEAPPLICATIONS'));
    expect(args, contains('pharmacy_pos_update.log'));

    // بعد النجاح يُحذف ملف التثبيت المؤقت.
    for (var i = 0; i < 40 && dummyInstaller.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    expect(dummyInstaller.existsSync(), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
