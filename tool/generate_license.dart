import 'dart:io';
import 'package:pharmacy_pos/core/security/license_codec.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stdout.writeln('======================================================');
    stdout.writeln('  مولد تراخيص نظام صيدليتي (سطر الأوامر)');
    stdout.writeln('======================================================');
    stdout.writeln('الاستخدام:');
    stdout.writeln(
      '  dart run tool/generate_license.dart <كود_الجهاز> [نوع_الترخيص]',
    );
    stdout.writeln('');
    stdout.writeln('أمثلة:');
    stdout.writeln('  dart run tool/generate_license.dart PH-F496-344D-5FA3');
    stdout.writeln('  dart run tool/generate_license.dart F4-96-34-4D-5F-A3');
    stdout.writeln('======================================================');
    exit(1);
  }

  final rawCode = args[0];
  final type = args.length > 1 ? args[1].toUpperCase() : 'LIFETIME';

  final clean = LicenseCodec.cleanMachineId(rawCode);
  final key = LicenseCodec.generateKey(clean, licenseType: type);

  stdout.writeln('');
  stdout.writeln('------------------------------------------------------');
  stdout.writeln('  كود الجهاز المدخل : $rawCode');
  stdout.writeln('  الكود بعد التنظيف : $clean');
  stdout.writeln('  نوع الترخيص       : $type');
  stdout.writeln('  مفتاح التفعيل     : $key');
  stdout.writeln('------------------------------------------------------');
  stdout.writeln('');
  stdout.writeln('💬 رسالة واتساب جاهزة للعميل:');
  stdout.writeln('------------------------------------------------------');
  stdout.writeln('مرحباً بك! 👋');
  stdout.writeln('تم تفعيل ترخيص برنامج «صيدليتي» لجهازكم:');
  stdout.writeln('🔑 كود الجهاز: $rawCode');
  stdout.writeln('⚡ مفتاح التفعيل: $key');
  stdout.writeln('🛡️ نوع الترخيص: مدى الحياة (Lifetime)');
  stdout.writeln('------------------------------------------------------');
}
