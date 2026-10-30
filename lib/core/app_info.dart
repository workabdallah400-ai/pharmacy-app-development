/// معلومات الإصدار — مصدر واحد للحقيقة.
///
/// عند إصدار نسخة جديدة: حدّث [appVersion] هنا وفي `pubspec.yaml`
/// (و`installer/pharmacy_pos.iss` و`CHANGELOG.md`).
abstract final class AppInfo {
  static const String name = 'صيدليتي';
  static const String nameEn = 'Saidaliti Pharmacy POS';
  static const String version = '1.4.10';
  static const int buildNumber = 15;

  static String get fullVersion => '$version+$buildNumber';

  /// رابط فحص التحديثات الافتراضي (سيرفر التحديثات الأونلاين للمطور م/ عبد الله جميل)
  static const String defaultUpdateUrl =
      'https://raw.githubusercontent.com/workabdallah400-ai/pharmacy-pos-updates/main/version.json';
}
