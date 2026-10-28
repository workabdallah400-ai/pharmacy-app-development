// ignore_for_file: avoid_print

import 'package:pharmacy_pos/core/security/master_key_service.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    print('=============================================================');
    print('   مولد كود استعادة وإعادة تعيين حساب المدير (خاص بالمطور)');
    print('=============================================================');
    print('الاستخدام:');
    print('  dart run tool/generate_recovery_code.dart <كود_الجهاز>');
    print('');
    print('مثال:');
    print('  dart run tool/generate_recovery_code.dart PH-F496-344D-5FA3');
    print('');
    print('ملاحظة: يمكنك أيضاً استخدام كلمة السر الرئيسية الثابتة للمطور:');
    print('  ${MasterKeyService.developerMasterPass}');
    print('=============================================================');
    return;
  }

  final machineId = args.join(' ').trim();
  final recoveryCode = MasterKeyService.generateRecoveryCode(machineId);

  print('=============================================================');
  print('   تم توليد كود الاستعادة بنجاح:');
  print('=============================================================');
  print('كود الجهاز المدخل: $machineId');
  print('كود الاستعادة:     $recoveryCode');
  print('');
  print('أعطِ هذا الكود للعميل لكتابته في نافذة «استعادة وتغيير حساب المدير».');
  print('سيتم حذف حساب المدير فوراً وسيطلب البرنامج اسم ورقم المدير الجديد.');
  print('=============================================================');
}
