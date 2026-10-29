/// بيانات ملف التحديث الأونلاين (Manifest).
class AppUpdateManifest {
  const AppUpdateManifest({
    required this.version,
    required this.buildNumber,
    this.releaseDate,
    required this.title,
    required this.releaseNotes,
    required this.downloadUrl,
    this.fileSizeBytes,
    this.sha256,
    this.mandatory = false,
    this.minSupportedVersion,
    this.revokedMachineIds = const <String>[],
  });

  /// رقم الإصدار الدلالي المقروء (مثال: '1.3.1').
  final String version;

  /// رقم البناء المتصاعد (مثال: 5).
  final int buildNumber;

  /// تاريخ نشر التحديث (YYYY-MM-DD).
  final String? releaseDate;

  /// عنوان التحديث (مثال: 'تحديث صيدليتي 1.3.1').
  final String title;

  /// ملاحظات الإصدار وسجل التغييرات.
  final String releaseNotes;

  /// رابط تنزيل ملف التثبيت (.exe).
  final String downloadUrl;

  /// حجم الملف بالبايت (اختياري للتحقق وإظهار شريط التقدم).
  final int? fileSizeBytes;

  /// البصمة المشفرة SHA-256 للملف (اختياري للتحقق من سلامة الملف).
  final String? sha256;

  /// هل التحديث إلزامي (يمنع استخدام التطبيق دون ترقية).
  final bool mandatory;

  /// أقل إصدار مدعوم للترقية المباشرة (اختياري).
  final String? minSupportedVersion;

  /// قائمة أكواد الأجهزة الملغى ترخيصها بواسطة المطور (Blacklist)
  final List<String> revokedMachineIds;

  /// نسخة معدّلة من البيانات (تُستخدم لتحويل رابط التنزيل إلى مسار محلي
  /// عند قراءة التحديث من مجلد/USB بدلاً من الإنترنت).
  AppUpdateManifest copyWith({
    String? version,
    int? buildNumber,
    String? releaseDate,
    String? title,
    String? releaseNotes,
    String? downloadUrl,
    int? fileSizeBytes,
    String? sha256,
    bool? mandatory,
    String? minSupportedVersion,
    List<String>? revokedMachineIds,
  }) {
    return AppUpdateManifest(
      version: version ?? this.version,
      buildNumber: buildNumber ?? this.buildNumber,
      releaseDate: releaseDate ?? this.releaseDate,
      title: title ?? this.title,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      sha256: sha256 ?? this.sha256,
      mandatory: mandatory ?? this.mandatory,
      minSupportedVersion: minSupportedVersion ?? this.minSupportedVersion,
      revokedMachineIds: revokedMachineIds ?? this.revokedMachineIds,
    );
  }

  /// تحليل كائن التحديث من JSON
  factory AppUpdateManifest.fromJson(Map<String, dynamic> json) {
    final rawRevoked = json['revoked_machines'] ?? json['revoked_machine_ids'];
    final List<String> revokedList;
    if (rawRevoked is List) {
      revokedList = rawRevoked.map((e) => e.toString().trim()).toList();
    } else {
      revokedList = const <String>[];
    }

    return AppUpdateManifest(
      version: (json['version'] as String?)?.trim() ?? '0.0.0',
      buildNumber: _parseInt(json['build_number']) ?? 0,
      releaseDate: (json['release_date'] as String?)?.trim(),
      title: (json['title'] as String?)?.trim() ?? 'تحديث جديد',
      releaseNotes: (json['release_notes'] as String?)?.trim() ?? '',
      downloadUrl: (json['download_url'] as String?)?.trim() ?? '',
      fileSizeBytes: _parseInt(json['file_size_bytes']),
      sha256: (json['sha256'] as String?)?.trim().toLowerCase(),
      mandatory:
          json['mandatory'] == true ||
          json['mandatory'] == 1 ||
          json['mandatory'] == 'true',
      minSupportedVersion: (json['min_supported_version'] as String?)?.trim(),
      revokedMachineIds: revokedList,
    );
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString().trim());
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'build_number': buildNumber,
    if (releaseDate != null) 'release_date': releaseDate,
    'title': title,
    'release_notes': releaseNotes,
    'download_url': downloadUrl,
    if (fileSizeBytes != null) 'file_size_bytes': fileSizeBytes,
    if (sha256 != null) 'sha256': sha256,
    'mandatory': mandatory,
    if (minSupportedVersion != null)
      'min_supported_version': minSupportedVersion,
    if (revokedMachineIds.isNotEmpty) ...{
      'revoked_machines': revokedMachineIds,
      'revoked_machine_ids': revokedMachineIds,
    },
  };

  /// تنسيق حجم الملف بشكل مقروء (م.ب / ك.ب)
  String get formattedFileSize {
    final bytes = fileSizeBytes;
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes بايت';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} ك.ب';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} م.ب';
  }
}

/// مقارنة رقمي إصدار دلاليين (Semantic Versioning):
/// يُرجع:
///   قيمة موجبة (> 0) إذا كان [v1] أحدث من [v2]
///   قيمة سالبة (< 0) إذا كان [v1] أقدم من [v2]
///   صفر (= 0) إذا كانا متطابقين تماماً
int compareSemanticVersions(
  String v1,
  String v2, [
  int build1 = 0,
  int build2 = 0,
]) {
  List<int> parseParts(String v) {
    // إزالة أي زوائد مثل v أو +build
    final clean = v.trim().toLowerCase().replaceFirst(RegExp(r'^v'), '');
    final base = clean.split('+').first.split('-').first;
    return base
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }

  final parts1 = parseParts(v1);
  final parts2 = parseParts(v2);

  final maxLen = parts1.length > parts2.length ? parts1.length : parts2.length;
  for (var i = 0; i < maxLen; i++) {
    final p1 = i < parts1.length ? parts1[i] : 0;
    final p2 = i < parts2.length ? parts2[i] : 0;
    if (p1 > p2) return 1;
    if (p1 < p2) return -1;
  }

  // إذا كانت الأجزاء متطابقة تماماً، نُقارن رقم البناء إن وُجد
  if (build1 > build2) return 1;
  if (build1 < build2) return -1;

  return 0;
}
