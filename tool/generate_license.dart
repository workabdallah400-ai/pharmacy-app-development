import 'dart:io';
import 'package:pharmacy_pos/core/security/license_codec.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stdout.writeln('======================================================');
    stdout.writeln(
      '  مولد تراخيص نظام صيدليتي المتقدم (مدة محددة أو مدى الحياة)',
    );
    stdout.writeln('======================================================');
    stdout.writeln('الاستخدام:');
    stdout.writeln(
      '  dart run tool/generate_license.dart <كود_الجهاز> [خيارات]',
    );
    stdout.writeln('');
    stdout.writeln('الخيارات:');
    stdout.writeln('  --lifetime          ترخيص دائم مدى الحياة (الافتراضي)');
    stdout.writeln(
      '  --days <N>          تفعيل لعدد N يوماً (مثال: --days 30)',
    );
    stdout.writeln(
      '  --months <N>        تفعيل لعدد N شهور (مثال: --months 6)',
    );
    stdout.writeln(
      '  --years <N>         تفعيل لعدد N سنوات (مثال: --years 1)',
    );
    stdout.writeln('  --date <YYYY-MM-DD> تفعيل حتى تاريخ محدد');
    stdout.writeln('');
    stdout.writeln('أمثلة:');
    stdout.writeln(
      '  dart run tool/generate_license.dart PH-F496-344D-5FA3 --lifetime',
    );
    stdout.writeln(
      '  dart run tool/generate_license.dart PH-F496-344D-5FA3 --days 30',
    );
    stdout.writeln(
      '  dart run tool/generate_license.dart PH-F496-344D-5FA3 --years 1',
    );
    stdout.writeln('======================================================');
    exit(1);
  }

  final rawCode = args[0];
  var licenseType = 'LIFETIME';
  DateTime? expiresAt;
  String durationDesc = 'مدى الحياة (Lifetime)';

  for (var i = 1; i < args.length; i++) {
    final arg = args[i].toLowerCase();
    if (arg == '--lifetime') {
      licenseType = 'LIFETIME';
      expiresAt = null;
      durationDesc = 'مدى الحياة (Lifetime)';
    } else if (arg == '--days' && i + 1 < args.length) {
      final days = int.parse(args[++i]);
      licenseType = 'EXPIRING';
      expiresAt = DateTime.now().add(Duration(days: days));
      durationDesc = '$days يوماً';
    } else if (arg == '--months' && i + 1 < args.length) {
      final months = int.parse(args[++i]);
      final now = DateTime.now();
      licenseType = 'EXPIRING';
      expiresAt = DateTime(now.year, now.month + months, now.day);
      durationDesc = '$months أشهر';
    } else if (arg == '--years' && i + 1 < args.length) {
      final years = int.parse(args[++i]);
      final now = DateTime.now();
      licenseType = 'EXPIRING';
      expiresAt = DateTime(now.year + years, now.month, now.day);
      durationDesc = '$years سنة';
    } else if (arg == '--date' && i + 1 < args.length) {
      final parts = args[++i].split('-');
      licenseType = 'EXPIRING';
      expiresAt = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      durationDesc = 'حتى تاريخ ${args[i]}';
    }
  }

  final clean = LicenseCodec.cleanMachineId(rawCode);
  final key = LicenseCodec.generateKey(
    clean,
    licenseType: licenseType,
    expiresAt: expiresAt,
  );

  stdout.writeln('');
  stdout.writeln('------------------------------------------------------');
  stdout.writeln('  كود الجهاز المدخل : $rawCode');
  stdout.writeln('  الكود بعد التنظيف : $clean');
  stdout.writeln('  نوع الترخيص       : $licenseType');
  stdout.writeln('  مدة الصلاحية      : $durationDesc');
  if (expiresAt != null) {
    stdout.writeln(
      '  تاريخ الانتهاء    : ${expiresAt.year}/${expiresAt.month.toString().padLeft(2, '0')}/${expiresAt.day.toString().padLeft(2, '0')}',
    );
  }
  stdout.writeln('  مفتاح التفعيل     : $key');
  stdout.writeln('------------------------------------------------------');
  stdout.writeln('');
  stdout.writeln('💬 رسالة واتساب جاهزة للعميل:');
  stdout.writeln('------------------------------------------------------');
  stdout.writeln('مرحباً بك! 👋');
  stdout.writeln('تم تفعيل ترخيص برنامج «صيدليتي» لجهازكم:');
  stdout.writeln('🔑 كود الجهاز: $rawCode');
  stdout.writeln('⚡ مفتاح التفعيل: $key');
  stdout.writeln('🛡️ نوع الترخيص: $durationDesc');
  stdout.writeln('------------------------------------------------------');
}
