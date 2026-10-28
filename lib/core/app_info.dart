/// معلومات الإصدار — مصدر واحد للحقيقة.
///
/// عند إصدار نسخة جديدة: حدّث [appVersion] هنا وفي `pubspec.yaml`
/// (و`installer/pharmacy_pos.iss` و`CHANGELOG.md`).
abstract final class AppInfo {
  static const String name = 'صيدليتي';
  static const String nameEn = 'Saidaliti Pharmacy POS';
  static const String version = '1.4.1';
  static const int buildNumber = 6;

  static String get fullVersion => '$version+$buildNumber';

  /// رابط فحص التحديثات الافتراضي (يمكن تغييره من الإعدادات)
  static const String defaultUpdateUrl =
      'https://raw.githubusercontent.com/saidaliti/pharmacy_pos/main/releases/version.json';
}
