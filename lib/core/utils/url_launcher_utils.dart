import 'dart:io';

/// مساعد فتح الروابط الخارجية ومحادثات الواتساب عبر النظام
abstract final class UrlLauncherUtils {
  /// رقم هاتف / واتساب المطور الافتراضي
  static const String defaultDeveloperPhone = '01201395243';

  /// اسم المطور الافتراضي
  static const String defaultDeveloperName = 'م/ عبد الله جميل';

  /// فتح أي رابط في المتصفح الافتراضي أو التطبيق المخصص له على نظام التشغيل
  static Future<bool> openUrl(String url) async {
    try {
      if (Platform.isWindows) {
        // تشغيل الرابط عبر cmd start في ويندوز
        await Process.run('cmd', ['/c', 'start', '', url]);
        return true;
      } else if (Platform.isMacOS) {
        await Process.run('open', [url]);
        return true;
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [url]);
        return true;
      }
    } catch (_) {
      // تجاهل الأخطاء في البيئات التي لا تدعم تشغيل العمليات
    }
    return false;
  }

  /// تحويل رقم الهاتف إلى صيغة دولية ملائمة لرابط الواتساب (wa.me)
  /// مثال: 01201395243 -> 201201395243
  static String formatWhatsAppNumber(String phone) {
    var clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('00')) {
      clean = clean.substring(2);
    } else if (clean.startsWith('01') && clean.length == 11) {
      // أرقام مصر تبدأ بـ 01 ومكونة من 11 رقماً
      clean = '20${clean.substring(1)}';
    }
    return clean;
  }

  /// فتح محادثة واتساب مباشرة مع رقم ورسالة اختيارية
  static Future<bool> openWhatsApp({
    required String phone,
    String? message,
  }) async {
    final cleanPhone = formatWhatsAppNumber(phone);
    final query = (message != null && message.trim().isNotEmpty)
        ? '?text=${Uri.encodeComponent(message.trim())}'
        : '';
    final url = 'https://wa.me/$cleanPhone$query';
    return openUrl(url);
  }

  /// إنشاء نص رسالة طلب تفعيل جاهزة للإرسال للمطور عبر واتساب
  static String buildActivationRequestMessage({
    required String machineId,
    String? pharmacyName,
  }) {
    final namePart = pharmacyName != null && pharmacyName.trim().isNotEmpty
        ? ' لصيدلية ($pharmacyName)'
        : '';
    return 'السلام عليكم $defaultDeveloperName،\n'
        'أرغب في تفعيل برنامج صيدليتي$namePart على هذا الجهاز.\n'
        'كود الجهاز الخاص بي هو:\n$machineId';
  }
}
