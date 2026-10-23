import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../widgets/app_snackbar.dart';

/// تصدير الجداول إلى CSV متوافق مع Excel العربي
/// (UTF-8 مع BOM حتى تظهر الحروف العربية صحيحة عند الفتح المباشر)
abstract final class CsvExport {
  static String build(List<String> headers, Iterable<List<Object?>> rows) {
    final b = StringBuffer('\uFEFF');
    void line(Iterable<Object?> cells) {
      b
        ..write(cells.map(_cell).join(','))
        ..write('\r\n');
    }

    line(headers);
    for (final r in rows) {
      line(r);
    }
    return b.toString();
  }

  static String _cell(Object? v) {
    final s = v?.toString() ?? '';
    if (s.contains(RegExp(r'[",\r\n]'))) return '"${s.replaceAll('"', '""')}"';
    return s;
  }

  /// المبالغ كأرقام عادية (بدون رمز العملة) ليتمكن Excel من جمعها
  static String money(int piasters) => (piasters / 100).toStringAsFixed(2);
}

/// اختيار مكان الحفظ ثم كتابة الملف وعرض النتيجة
Future<void> exportCsv(
  BuildContext context, {
  required String fileName,
  required List<String> headers,
  required Iterable<List<Object?>> rows,
}) async {
  try {
    final location = await getSaveLocation(
      suggestedName: '$fileName.csv',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'ملف CSV', extensions: ['csv']),
      ],
      confirmButtonText: 'حفظ',
    );
    if (location == null) return;
    var path = location.path;
    if (!path.toLowerCase().endsWith('.csv')) path = '$path.csv';
    await File(
      path,
    ).writeAsString(CsvExport.build(headers, rows), encoding: utf8);
    if (context.mounted) {
      showAppSnack(context, 'تم التصدير إلى: $path', kind: SnackKind.success);
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'تعذر التصدير: $e', kind: SnackKind.error);
    }
  }
}

class ExportCsvButton extends StatelessWidget {
  const ExportCsvButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.file_download_outlined, size: 18),
      label: const Text('تصدير CSV'),
    );
  }
}
