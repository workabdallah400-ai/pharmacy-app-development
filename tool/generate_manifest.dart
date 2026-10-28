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

  final manifest = {
    'version': AppInfo.version,
    'build_number': AppInfo.buildNumber,
    'release_date': dateStr,
    'title': 'تحديث نظام صيدليتي ${AppInfo.version}',
    'release_notes':
        '• ميزة التحديث الأونلاين التلقائي دون الحاجة لتثبيت يدوي\n'
        '• استقرار وسرعة استجابة النظام وحماية كاملة للبيانات',
    'download_url':
        'https://raw.githubusercontent.com/saidaliti/pharmacy_pos/main/releases/PharmacyPOS-Setup-${AppInfo.version}.exe',
    'file_size_bytes': size,
    'sha256': hash,
    'mandatory': false,
  };

  final outputFile = File(p.join(root, 'installer', 'output', 'version.json'));
  final jsonString = const JsonEncoder.withIndent('  ').convert(manifest);
  await outputFile.writeAsString(jsonString, encoding: utf8);

  print('✅ تم إنشاء ملف التحديث الأونلاين بنجاح:');
  print('   المسار:   ${outputFile.path}');
  print('   الإصدار:  ${AppInfo.version} (بناء ${AppInfo.buildNumber})');
  print(
    '   الحجم:    $size بايت (${(size / (1024 * 1024)).toStringAsFixed(2)} م.ب)',
  );
  print('   SHA-256:  $hash');
}
