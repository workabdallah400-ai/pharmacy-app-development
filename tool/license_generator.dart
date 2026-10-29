import 'dart:io';

import 'package:pharmacy_pos/core/security/license_codec.dart';
import 'package:pharmacy_pos/core/security/master_key_service.dart';

void main(List<String> args) {
  stdout.writeln('========================================================');
  stdout.writeln('    صيدليتي — أداة المطور المستقلة لتوليد التراخيص     ');
  stdout.writeln('              م/ عبد الله جميل — 01201395243            ');
  stdout.writeln('========================================================\n');

  if (args.isEmpty) {
    _runInteractive();
  } else {
    _runWithArgs(args);
  }
}

void _runInteractive() {
  stdout.write('أدخل كود الجهاز (مثال: PH-F496-344D-5FA3): ');
  final machineId = stdin.readLineSync()?.trim() ?? '';
  if (machineId.isEmpty) {
    stderr.writeln('❌ خطأ: كود الجهاز مطلوب.');
    return;
  }

  stdout.writeln('\nاختر نوع الترخيص:');
  stdout.writeln('1. مدى الحياة (LIFETIME)');
  stdout.writeln('2. 30 يوماً (شهر)');
  stdout.writeln('3. 90 يوماً (3 أشهر)');
  stdout.writeln('4. 180 يوماً (6 أشهر)');
  stdout.writeln('5. 365 يوماً (سنة)');
  stdout.writeln('6. عدد أيام مخصص');
  stdout.writeln('7. تاريخ انتهاء مخصص (YYYY-MM-DD)');
  stdout.writeln('8. كود استعادة حساب المدير فقط (RST)');
  stdout.writeln('9. كود إيقاف / إلغاء ترخيص الجهاز فوراً (REV)');
  stdout.write('اختيارك (1-9): ');

  final choice = stdin.readLineSync()?.trim() ?? '1';
  _processChoice(machineId, choice);
}

void _runWithArgs(List<String> args) {
  final machineId = args[0];
  final mode = args.length > 1 ? args[1].toUpperCase() : 'LIFETIME';

  if (mode == 'LIFETIME' || mode == '1') {
    _outputLifetime(machineId);
  } else if (mode == 'RESET' || mode == 'RST' || mode == '8') {
    _outputReset(machineId);
  } else if (mode == 'REV' ||
      mode == 'REVOKE' ||
      mode == 'KILL' ||
      mode == '9') {
    _outputRevocation(machineId);
  } else if (int.tryParse(mode) != null) {
    _outputDays(machineId, int.parse(mode));
  } else {
    final parsedDate = DateTime.tryParse(mode);
    if (parsedDate != null) {
      _outputExpiring(machineId, parsedDate);
    } else {
      _outputLifetime(machineId);
    }
  }
}

void _processChoice(String machineId, String choice) {
  switch (choice) {
    case '1':
      _outputLifetime(machineId);
      break;
    case '2':
      _outputDays(machineId, 30);
      break;
    case '3':
      _outputDays(machineId, 90);
      break;
    case '4':
      _outputDays(machineId, 180);
      break;
    case '5':
      _outputDays(machineId, 365);
      break;
    case '6':
      stdout.write('أدخل عدد الأيام: ');
      final days = int.tryParse(stdin.readLineSync()?.trim() ?? '') ?? 30;
      _outputDays(machineId, days);
      break;
    case '7':
      stdout.write('أدخل تاريخ الانتهاء (YYYY-MM-DD): ');
      final dateStr = stdin.readLineSync()?.trim() ?? '';
      final date = DateTime.tryParse(dateStr);
      if (date == null) {
        stderr.writeln('❌ صيغة التاريخ غير صالحة.');
        return;
      }
      _outputExpiring(machineId, date);
      break;
    case '8':
      _outputReset(machineId);
      break;
    case '9':
      _outputRevocation(machineId);
      break;
    default:
      _outputLifetime(machineId);
  }
}

void _outputRevocation(String machineId) {
  final revKey = LicenseCodec.generateRevocationKey(machineId);
  stdout.writeln(
    '\n------------------ كود إلغاء / إيقاف الترخيص ------------------',
  );
  stdout.writeln('كود الجهاز:    ${LicenseCodec.formatDisplay(machineId)}');
  stdout.writeln('كود الإلغاء:   $revKey');
  stdout.writeln(
    'ملاحظة: بمجرد إدخال هذا الكود في البرنامج، يتم تصفير الترخيص وإيقافه فوراً.',
  );
  stdout.writeln(
    '----------------------------------------------------------------',
  );
}

void _outputLifetime(String machineId) {
  final key = LicenseCodec.generateLifetimeKey(machineId);
  final resetCode = MasterKeyService.generateRecoveryCode(machineId);

  stdout.writeln('\n------------------ نتيجة التوليد ------------------');
  stdout.writeln('كود الجهاز:    ${LicenseCodec.formatDisplay(machineId)}');
  stdout.writeln('نوع الترخيص:   مدى الحياة (LIFETIME)');
  stdout.writeln('مفتاح التفعيل: $key');
  stdout.writeln('كود الاستعادة: $resetCode');
  stdout.writeln('----------------------------------------------------');
  stdout.writeln('\nرسالة جاهزة للواتساب:\n');
  stdout.writeln(
    _buildWhatsAppMessage(
      machineId: LicenseCodec.formatDisplay(machineId),
      key: key,
      durationText: 'ترخيص دائم مدى الحياة',
    ),
  );
}

void _outputDays(String machineId, int days) {
  final targetDate = DateTime.now().add(Duration(days: days));
  _outputExpiring(machineId, targetDate, days: days);
}

void _outputExpiring(String machineId, DateTime expiresAt, {int? days}) {
  final key = LicenseCodec.generateExpiringKey(machineId, expiresAt);
  final resetCode = MasterKeyService.generateRecoveryCode(machineId);
  final dateStr =
      '${expiresAt.year}/${expiresAt.month.toString().padLeft(2, '0')}/${expiresAt.day.toString().padLeft(2, '0')}';
  final durText = days != null ? '$days يوماً (حتى $dateStr)' : 'حتى $dateStr';

  stdout.writeln('\n------------------ نتيجة التوليد ------------------');
  stdout.writeln('كود الجهاز:    ${LicenseCodec.formatDisplay(machineId)}');
  stdout.writeln('نوع الترخيص:   محدد بمدة');
  stdout.writeln('الصلاحية:      $durText');
  stdout.writeln('مفتاح التفعيل: $key');
  stdout.writeln('كود الاستعادة: $resetCode');
  stdout.writeln('----------------------------------------------------');
  stdout.writeln('\nرسالة جاهزة للواتساب:\n');
  stdout.writeln(
    _buildWhatsAppMessage(
      machineId: LicenseCodec.formatDisplay(machineId),
      key: key,
      durationText: durText,
    ),
  );
}

void _outputReset(String machineId) {
  final resetCode = MasterKeyService.generateRecoveryCode(machineId);
  stdout.writeln('\n------------------ كود استعادة المدير ------------------');
  stdout.writeln('كود الجهاز:    ${LicenseCodec.formatDisplay(machineId)}');
  stdout.writeln('كود الاستعادة: $resetCode');
  stdout.writeln('---------------------------------------------------------');
}

String _buildWhatsAppMessage({
  required String machineId,
  required String key,
  required String durationText,
}) {
  return 'السلام عليكم ورحمة الله،\n'
      'تم بنجاح تفعيل ترخيص برنامج صيدليتي لجهازكم:\n\n'
      '🔹 كود الجهاز: $machineId\n'
      '🔹 مفتاح التفعيل: $key\n'
      '🔹 مدة الترخيص: $durationText\n\n'
      'طريقة التفعيل: انسخ المفتاح والصقه داخل شاشة التفعيل بالبرنامج واضغط "تفعيل".\n'
      'مع تحيات م/ عبد الله جميل — 01201395243';
}
