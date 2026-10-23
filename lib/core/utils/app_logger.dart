// =============================================================================
//  سجل الأخطاء على القرص — AppLogger
//  يكتب السجلات بجوار بيانات التطبيق في مجلد `logs/` (ملف لكل يوم)
//  ويحتفظ بآخر [keepDays] يومًا فقط. كل شيء محلي — لا يخرج من الجهاز.
// =============================================================================

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum LogLevel { debug, info, warn, error }

abstract final class AppLogger {
  /// عدد الأيام المحفوظة من السجلات اليومية.
  static const int keepDays = 14;

  static Directory? _dir;
  static bool _ready = false;

  /// مسار مجلد السجلات (بعد التهيئة).
  static String? get directory => _dir?.path;

  /// تهيئة المجلد وتنظيف الملفات القديمة. آمنة للاستدعاء أكثر من مرة.
  static Future<void> init() async {
    if (_ready) return;
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory(p.join(support.path, 'logs'));
      if (!await dir.exists()) await dir.create(recursive: true);
      _dir = dir;
      _ready = true;
      await _purgeOld();
      await _write(
        LogLevel.info,
        'بدء التشغيل — الإصدار ${const String.fromEnvironment('FLUTTER_VERSION', defaultValue: '1.0.0')}',
      );
    } catch (e) {
      // فشل فتح المجلد لا يجب أن يمنع تشغيل البرنامج
      debugPrint('تعذر تهيئة سجل الأخطاء: $e');
    }
  }

  static Future<void> _purgeOld() async {
    final dir = _dir;
    if (dir == null) return;
    final cutoff = DateTime.now().subtract(const Duration(days: keepDays));
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      try {
        if ((await entity.stat()).modified.isBefore(cutoff)) {
          await entity.delete();
        }
      } catch (_) {
        // تجاهل — قد يكون الملف مفتوحًا أو محذوفًا
      }
    }
  }

  static String _fileName(DateTime now) =>
      'app-${now.year}-${_two(now.month)}-${_two(now.day)}.log';

  static String _two(int v) => v.toString().padLeft(2, '0');

  static Future<void> _write(
    LogLevel level,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) async {
    if (!_ready) return;
    final now = DateTime.now();
    final stamp =
        '${now.year}-${_two(now.month)}-${_two(now.day)} '
        '${_two(now.hour)}:${_two(now.minute)}:${_two(now.second)}.'
        '${now.millisecond.toString().padLeft(3, '0')}';
    final buffer = StringBuffer()
      ..write('$stamp [${level.name.toUpperCase().padRight(5)}] $message');
    if (error != null) buffer.write('\n  ▸ $error');
    if (stack != null) {
      final lines = stack.toString().trim().split('\n').take(12).join('\n  ');
      buffer.write('\n  $lines');
    }
    try {
      final file = File(p.join(_dir!.path, _fileName(now)));
      await file.writeAsString(
        '${buffer.toString()}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // لا نرمي من داخل السجل نفسه
    }
  }

  static void log(
    LogLevel level,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) {
    // الكتابة غير متزامنة عن قصد — لا نُبطئ الواجهة
    _write(level, message, error, stack);
  }

  static void info(String message) => log(LogLevel.info, message);
  static void warn(String message, [Object? error, StackTrace? stack]) =>
      log(LogLevel.warn, message, error, stack);
  static void error(String message, [Object? error, StackTrace? stack]) =>
      log(LogLevel.error, message, error, stack);

  /// يقرأ آخر [lines] سطرًا من سجل اليوم (لعرضها للمستخدم أو إرفاقها بتقرير).
  static Future<String> tail({int lines = 200}) async {
    final dir = _dir;
    if (dir == null) return 'لم يتم تهيئة السجل.';
    final file = File(p.join(dir.path, _fileName(DateTime.now())));
    if (!await file.exists()) return 'لا يوجد سجل لليوم.';
    final all = await file.readAsLines();
    if (all.length <= lines) return all.join('\n');
    return all.sublist(all.length - lines).join('\n');
  }
}
