import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';

typedef PdfBuilder = Future<Uint8List> Function(PdfPageFormat format);

/// حوار معاينة وطباعة بواجهة عربية بالكامل
/// (نخفي أزرار PdfPreview الافتراضية لأن تلميحاتها بالإنجليزية)
Future<void> showPrintPreviewDialog(
  BuildContext context, {
  required String title,
  required String fileName,
  required PdfBuilder build,
  String? initialFormat,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _PrintPreviewDialog(
      title: title,
      fileName: fileName,
      build: build,
      initialFormat: initialFormat,
    ),
  );
}

class _PrintPreviewDialog extends StatefulWidget {
  const _PrintPreviewDialog({
    required this.title,
    required this.fileName,
    required this.build,
    this.initialFormat,
  });

  final String title;
  final String fileName;
  final PdfBuilder build;

  /// المقاس الافتراضي من الإعدادات: roll80 | roll57 | a5 | a4
  final String? initialFormat;

  @override
  State<_PrintPreviewDialog> createState() => _PrintPreviewDialogState();
}

class _PrintPreviewDialogState extends State<_PrintPreviewDialog> {
  static const _formats = <(String, PdfPageFormat)>[
    ('حراري 80 مم', PdfPageFormat.roll80),
    ('حراري 57 مم', PdfPageFormat.roll57),
    ('A5', PdfPageFormat.a5),
    ('A4', PdfPageFormat.a4),
  ];
  static const _codes = ['roll80', 'roll57', 'a5', 'a4'];

  late int _formatIndex = _codes.contains(widget.initialFormat)
      ? _codes.indexOf(widget.initialFormat!)
      : 0;
  bool _busy = false;

  PdfPageFormat get _format => _formats[_formatIndex].$2;
  bool get _isRoll => _format.height == double.infinity;

  Future<void> _print() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // يفتح نافذة الطباعة الخاصة بنظام التشغيل (اختيار الطابعة والنسخ)
      await Printing.layoutPdf(
        onLayout: (f) => widget.build(_isRoll ? _format : f),
        name: widget.fileName,
        format: _format,
      );
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذرت الطباعة: $e', kind: SnackKind.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await widget.build(_format);
      await Printing.sharePdf(bytes: bytes, filename: '${widget.fileName}.pdf');
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر حفظ الملف: $e', kind: SnackKind.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): _print,
        const SingleActivator(LogicalKeyboardKey.enter): _print,
      },
      child: Focus(
        autofocus: true,
        child: AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.print_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.title, overflow: TextOverflow.ellipsis),
              ),
              SegmentedButton<int>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  for (var i = 0; i < _formats.length; i++)
                    ButtonSegment(value: i, label: Text(_formats[i].$1)),
                ],
                selected: {_formatIndex},
                onSelectionChanged: (s) =>
                    setState(() => _formatIndex = s.first),
              ),
            ],
          ),
          content: SizedBox(
            width: 620,
            height: 640,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: PdfPreview(
                key: ValueKey(_formatIndex),
                build: widget.build,
                initialPageFormat: _format,
                useActions: false,
                canChangePageFormat: false,
                canChangeOrientation: false,
                canDebug: false,
                maxPageWidth: _isRoll ? 340 : 540,
                pdfFileName: '${widget.fileName}.pdf',
                scrollViewDecoration: const BoxDecoration(
                  color: AppColors.background,
                ),
                pdfPreviewPageDecoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 12)],
                ),
                loadingWidget: const Center(child: CircularProgressIndicator()),
                onError: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'تعذر إنشاء الإيصال.\nتأكد من وجود ملفات خط Cairo داخل assets/fonts\n\n$error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.danger,
                        height: 1.6,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إغلاق'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _savePdf,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('حفظ PDF'),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : _print,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.onPrimary,
                      ),
                    )
                  : const Icon(Icons.print),
              label: const Text('طباعة (Ctrl+P)'),
            ),
          ],
        ),
      ),
    );
  }
}
