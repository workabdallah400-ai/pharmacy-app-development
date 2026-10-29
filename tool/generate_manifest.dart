// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pharmacy_pos/core/app_info.dart';

void main() async {
  final root = Directory.current.path;
  final setupExe = File(
    p.join(
      root,
      'installer',
      'output',
      'PharmacyPOS-Setup-${AppInfo.version}.exe',
    ),
  );

  if (!setupExe.existsSync()) {
    print('⚠️ لم يتم العثور على ملف التثبيت: ${setupExe.path}');
    print('يرجى بناء ملف المثبت أولاً عبر Inno Setup (ISCC.exe).');
    return;
  }

  print('📦 جاري حساب البصمة المشفرة وحجم ملف التثبيت...');
  final bytes = await setupExe.readAsBytes();
  final hash = sha256.convert(bytes).toString().toLowerCase();
  final size = bytes.length;
  final now = DateTime.now();
  final dateStr =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  final revocationsFile = File(
    p.join(root, 'developer_tools', 'revocations.json'),
  );
  List<String> revokedList = const [];
  if (revocationsFile.existsSync()) {
    try {
      final decoded = json.decode(revocationsFile.readAsStringSync());
      if (decoded is List) {
        revokedList = decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}
  }

  final manifest = {
    'version': AppInfo.version,
    'build_number': AppInfo.buildNumber,
    'release_date': dateStr,
    'title': 'تحديث نظام صيدليتي ${AppInfo.version}',
    'release_notes': _releaseNotes(root),
    'download_url':
        'https://github.com/workabdallah400-ai/pharmacy-pos-updates/releases/download/v${AppInfo.version}/PharmacyPOS-Setup-${AppInfo.version}.exe',
    'file_size_bytes': size,
    'sha256': hash,
    'mandatory': false,
    if (revokedList.isNotEmpty) ...{
      'revoked_machines': revokedList,
      'revoked_machine_ids': revokedList,
    },
  };

  final outputFile = File(p.join(root, 'installer', 'output', 'version.json'));
  final jsonString = const JsonEncoder.withIndent('  ').convert(manifest);
  await outputFile.writeAsString(jsonString, encoding: utf8);

  final eDir = Directory(r'E:\Application');
  if (eDir.existsSync()) {
    try {
      final eFile = File(p.join(eDir.path, 'version.json'));
      await eFile.writeAsString(jsonString, encoding: utf8);
      print('   تم النسخ إلى: ${eFile.path}');
    } catch (_) {}
  }

  print('✅ تم إنشاء ملف التحديث الأونلاين بنجاح:');
  print('   المسار:   ${outputFile.path}');
  print('   الإصدار:  ${AppInfo.version} (بناء ${AppInfo.buildNumber})');
  print(
    '   الحجم:    $size بايت (${(size / (1024 * 1024)).toStringAsFixed(2)} م.ب)',
  );
  print('   SHA-256:  $hash');
}

/// يستخرج ملاحظات الإصدار من أول قسم في CHANGELOG.md،
/// ويرجع نصًا عامًا إذا تعذّر القراءة.
String _releaseNotes(String root) {
  const fallback =
      '• تحديثات وتحسينات في الأداء والاستقرار\n'
      '• إصلاحات وحماية كاملة للبيانات';
  try {
    final file = File(p.join(root, 'CHANGELOG.md'));
    if (!file.existsSync()) return fallback;

    final lines = file.readAsLinesSync();
    final start = lines.indexWhere((l) => l.startsWith('## ['));
    if (start < 0) return fallback;

    final bullets = <String>[];
    for (var i = start + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.startsWith('## [')) break;
      final trimmed = line.trim();
      if (!trimmed.startsWith('- ')) continue;
      var text = trimmed.substring(2).trim();
      text = text.replaceAll('**', '');
      if (text.isEmpty) continue;
      // بنود المطوّرين (أسماء ملفات/سكربتات) لا تظهر في نافذة التحديث.
      if (text.contains('`') ||
          text.contains('installer/') ||
          text.contains('.ps1') ||
          text.contains('tool/')) {
        continue;
      }
      // بعض البنود متعددة الأسطر؛ نأخذ أول سطر فقط للاختصار.
      if (text.length > 120) text = '${text.substring(0, 117)}...';
      bullets.add('• $text');
      if (bullets.length >= 4) break;
    }
    return bullets.isEmpty ? fallback : bullets.join('\n');
  } catch (_) {
    return fallback;
  }
}
