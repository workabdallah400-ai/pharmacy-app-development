import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/export/xlsx_export.dart';
import '../../../../shared/import/xlsx_reader.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';
import '../../application/inventory_providers.dart';
import '../../domain/excel_import.dart';
import '../../domain/inventory_models.dart';

/// نتيجة استيراد Excel (الأصناف المضافة والمتخطاة والأخطاء).
class ExcelImportOutcome {
  const ExcelImportOutcome({
    required this.added,
    required this.skipped,
    required this.errors,
  });

  final int added;
  final int skipped;
  final int errors;
}

/// حوار استيراد أصناف من ملف Excel (.xlsx).
Future<ExcelImportOutcome?> showExcelImportDialog(BuildContext context) {
  return showDialog<ExcelImportOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ExcelImportDialog(),
  );
}

class _ExcelImportDialog extends ConsumerStatefulWidget {
  const _ExcelImportDialog();

  @override
  ConsumerState<_ExcelImportDialog> createState() => _ExcelImportDialogState();
}

class _ExcelImportDialogState extends ConsumerState<_ExcelImportDialog> {
  String? _fileName;
  List<List<String?>>? _rows;
  ExcelImportPlan? _plan;
  bool _busy = false;
  String? _error;

  Future<void> _pickFile() async {
    setState(() {
      _busy = true;
      _error = null;
      _plan = null;
      _rows = null;
      _fileName = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'ملف Excel',
            extensions: ['xlsx'],
            uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet'],
          ),
        ],
        confirmButtonText: 'فتح',
      );
      if (file == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final sheet = XlsxReader.readFirst(await file.readAsBytes());
      final plan = await ref
          .read(inventoryActionsProvider)
          .previewExcelImport(sheet.rows);
      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _rows = sheet.rows;
        _plan = plan;
        _busy = false;
        _error = plan.fileError;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّر قراءة الملف: $e';
      });
    }
  }

  Future<void> _import() async {
    final plan = _plan;
    if (plan == null || plan.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(inventoryActionsProvider)
          .importExcelRows(plan);
      if (!mounted) return;
      Navigator.of(context).pop(
        ExcelImportOutcome(
          added: result.added,
          skipped: result.skipped,
          errors: plan.errorCount,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذّرت الإضافة: $e';
      });
    }
  }

  Future<void> _downloadTemplate() async {
    try {
      final location = await getSaveLocation(
        suggestedName: 'قالب_استيراد_الأصناف.xlsx',
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'ملف Excel',
            extensions: ['xlsx'],
            uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet'],
          ),
        ],
        confirmButtonText: 'حفظ',
      );
      if (location == null) return;
      var path = location.path;
      if (!path.toLowerCase().endsWith('.xlsx')) path = '$path.xlsx';
      await File(path).writeAsBytes(
        XlsxExport.build(excelImportHeaders, const [], sheetName: 'الأصناف'),
        flush: true,
      );
      if (!mounted) return;
      showAppSnack(context, 'تم حفظ القالب: $path', kind: SnackKind.success);
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, 'تعذّر حفظ القالب: $e', kind: SnackKind.error);
    }
  }

  void _reset() {
    setState(() {
      _fileName = null;
      _rows = null;
      _plan = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final lookups = ref.watch(inventoryLookupsProvider).value;
    final categoryNames = {
      for (final c in lookups?.categories ?? const <CategoryInfo>[])
        c.id: c.name,
    };
    final unitNames = {
      for (final u in lookups?.units ?? const <LookupItem>[]) u.id: u.name,
    };

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      title: Row(
        children: [
          const Icon(Icons.grid_on_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          const Text('استيراد أصناف من Excel'),
          const Spacer(),
          if (_fileName != null)
            Flexible(
              child: Text(
                _fileName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 900,
        height: 590,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _IntroCard(
              hasFile: plan != null,
              onPick: _busy ? null : _pickFile,
              onTemplate: _busy ? null : _downloadTemplate,
              fileName: _fileName,
            ),
            if (_busy && plan == null) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (plan != null) ...[
              const SizedBox(height: 12),
              _Summary(plan: plan),
              const SizedBox(height: 8),
              Expanded(
                child: _Preview(
                  plan: plan,
                  categoryNames: categoryNames,
                  unitNames: unitNames,
                ),
              ),
            ] else if (!_busy) ...[
              const Spacer(),
              const Text(
                'اختر ملف Excel لإظهار معاينة قبل الإضافة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
              const Spacer(),
            ],
          ],
        ),
      ),
      actions: [
        if (plan != null)
          TextButton.icon(
            onPressed: _busy ? null : _reset,
            icon: const Icon(Icons.close, size: 18),
            label: const Text('ملف آخر'),
          ),
        if (_rows != null && plan != null && !plan.isEmpty)
          TextButton.icon(
            onPressed: _busy ? null : _downloadTemplate,
            icon: const Icon(Icons.description_outlined, size: 18),
            label: const Text('القالب'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _busy || plan == null || plan.isEmpty ? null : _import,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : const Icon(Icons.playlist_add_check),
          label: Text(
            _busy
                ? 'جارِ الاستيراد...'
                : plan == null
                ? 'إضافة الأصناف'
                : 'إضافة ${Fmt.number(plan.validCount)} صنفًا (رصيد صفر)',
          ),
        ),
      ],
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({
    required this.hasFile,
    required this.onPick,
    required this.onTemplate,
    required this.fileName,
  });

  final bool hasFile;
  final VoidCallback? onPick;
  final VoidCallback? onTemplate;
  final String? fileName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'الأعمدة المتوقعة في أول صف: الاسم (إلزامي)، الباركود، المادة '
                  'الفعالة، الشركة، التصنيف، الوحدة، الوحدات الصغرى، سعر البيع، '
                  'حد التنبيه، يتطلب روشتة. يمكنك تنزيل قالب جاهز أو استيراد '
                  'ملف من إعدادك — الترتيب غير مهم طالما أسماء الأعمدة واضحة.\n'
                  'تُضاف الأصناف برصيد صفر، والأصناف الموجودة مسبقًا تُتخطى '
                  'تلقائيًا.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.6,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.file_open_outlined, size: 18),
                label: Text(hasFile ? 'اختيار ملف آخر' : 'اختيار ملف Excel'),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: onTemplate,
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('تنزيل القالب'),
              ),
              if (fileName != null) ...[
                const SizedBox(width: 12),
                const Icon(
                  Icons.check_circle_outline,
                  size: 18,
                  color: AppColors.success,
                ),
                const SizedBox(width: 4),
                const Flexible(
                  child: Text(
                    'تم تحميل الملف',
                    style: TextStyle(fontSize: 12, color: AppColors.success),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.plan});
  final ExcelImportPlan plan;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        _Chip(
          color: AppColors.success,
          icon: Icons.check_circle_outline,
          text: 'جاهز للإضافة: ${Fmt.number(plan.validCount)}',
        ),
        _Chip(
          color: plan.skippedExisting > 0
              ? AppColors.warning
              : AppColors.textMuted,
          icon: Icons.skip_next_outlined,
          text: 'موجود مسبقًا: ${Fmt.number(plan.skippedExisting)}',
        ),
        _Chip(
          color: plan.errorCount > 0 ? AppColors.danger : AppColors.textMuted,
          icon: Icons.error_outline,
          text: 'صفوف بها أخطاء: ${Fmt.number(plan.errorCount)}',
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.color, required this.icon, required this.text});
  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.plan,
    required this.categoryNames,
    required this.unitNames,
  });

  final ExcelImportPlan plan;
  final Map<int, String> categoryNames;
  final Map<int, String> unitNames;

  @override
  Widget build(BuildContext context) {
    if (plan.rows.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد صفوف بيانات في الملف',
          style: TextStyle(color: AppColors.textMuted),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const _HeaderRow(),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: Scrollbar(
              child: ListView.builder(
                itemCount: plan.rows.length,
                itemBuilder: (context, i) {
                  final r = plan.rows[i];
                  return _PreviewRow(
                    row: r,
                    categoryName: r.categoryId == null
                        ? '—'
                        : categoryNames[r.categoryId] ?? '—',
                    unitName: unitNames[r.unitId] ?? '—',
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          SizedBox(width: 46, child: Text('الصف', style: _headerCellStyle)),
          Expanded(flex: 3, child: Text('الاسم', style: _headerCellStyle)),
          Expanded(flex: 2, child: Text('الباركود', style: _headerCellStyle)),
          Expanded(flex: 2, child: Text('التصنيف', style: _headerCellStyle)),
          SizedBox(width: 80, child: Text('الوحدة', style: _headerCellStyle)),
          SizedBox(
            width: 62,
            child: Text('صغرى/كبرى', style: _headerCellStyle),
          ),
          SizedBox(width: 84, child: Text('السعر', style: _headerCellStyle)),
          SizedBox(width: 66, child: Text('التنبيه', style: _headerCellStyle)),
          SizedBox(width: 150, child: Text('الحالة', style: _headerCellStyle)),
        ],
      ),
    );
  }
}

const _headerCellStyle = TextStyle(
  fontSize: 11.5,
  fontWeight: FontWeight.w700,
  color: AppColors.textMuted,
);

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.row,
    required this.categoryName,
    required this.unitName,
  });

  final ExcelImportRow row;
  final String categoryName;
  final String unitName;

  @override
  Widget build(BuildContext context) {
    final ok = row.isValid;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSoft)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(
              '${row.sourceRow}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              row.name.isEmpty ? '—' : row.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              row.barcode.isEmpty ? '—' : row.barcode,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              categoryName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              unitName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 62,
            child: Text(
              '${row.perUnit}',
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 84,
            child: Text(
              row.sellPricePiasters == 0 ? '—' : Fmt.egp(row.sellPricePiasters),
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 66,
            child: Text(
              row.reorderLevel == 0 ? '—' : '${row.reorderLevel}',
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 150,
            child: Row(
              children: [
                Icon(
                  ok ? Icons.check_circle : Icons.error,
                  size: 15,
                  color: ok ? AppColors.success : AppColors.danger,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    ok ? 'جاهز' : row.error!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: ok ? AppColors.success : AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
