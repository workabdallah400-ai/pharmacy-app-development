/// معلومات الإصدار — مصدر واحد للحقيقة.
///
/// عند إصدار نسخة جديدة: حدّث [appVersion] هنا وفي `pubspec.yaml`
/// (و`installer/pharmacy_pos.iss` و`CHANGELOG.md`).
abstract final class AppInfo {
  static const String name = 'صيدليتي';
  static const String nameEn = 'Saidaliti Pharmacy POS';
  static const String version = '1.2.0';
  static const int buildNumber = 3;

  static String get fullVersion => '$version+$buildNumber';
}
