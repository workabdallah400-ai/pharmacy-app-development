import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/barcode_utils.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../application/inventory_actions.dart';

/// فتح حوار سريع لمسح أو كتابة باركود الصنف بجهاز الاسكانر.
/// يعيد كود الباركود الجديد أو null عند الإلغاء.
Future<String?> showQuickBarcodeDialog(
  BuildContext context, {
  required int productId,
  required String productName,
  String? currentBarcode,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _QuickBarcodeDialog(
      productId: productId,
      productName: productName,
      currentBarcode: currentBarcode,
    ),
  );
}

class _QuickBarcodeDialog extends ConsumerStatefulWidget {
  const _QuickBarcodeDialog({
    required this.productId,
    required this.productName,
    this.currentBarcode,
  });

  final int productId;
  final String productName;
  final String? currentBarcode;

  @override
  ConsumerState<_QuickBarcodeDialog> createState() =>
      _QuickBarcodeDialogState();
}

class _QuickBarcodeDialogState extends ConsumerState<_QuickBarcodeDialog> {
  late final TextEditingController _controller;
  final _focusNode = FocusNode();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentBarcode ?? '');
    // تحديد النص كاملاً لسهولة الاستبدال بالمسح المباشر
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _save([String? overrideCode]) async {
    final raw = (overrideCode ?? _controller.text).trim();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(inventoryActionsProvider)
          .setProductBarcode(widget.productId, raw.isEmpty ? null : raw);
      if (!mounted) return;
      showAppSnack(
        context,
        raw.isEmpty
            ? 'تم حذف باركود "${widget.productName}"'
            : 'تم تعيين الباركود بنجاح: $raw',
        kind: SnackKind.success,
      );
      Navigator.of(context).pop(raw.isEmpty ? '' : raw);
    } on InventoryValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
      _focusNode.requestFocus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر حفظ الباركود: $e';
      });
      _focusNode.requestFocus();
    }
  }

  void _generateInternal() {
    final code = internalBarcodeFor(widget.productId);
    if (code != null) {
      _controller.text = code;
      _save(code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.qr_code_scanner,
              color: AppColors.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'مسح / تعيين باركود',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  widget.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'وجّه قارئ الباركود (الاسكانر) نحو العلبة للحفظ الفوري، أو اكتب الكود واضغط Enter.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              focusNode: _focusNode,
              autofocus: true,
              enabled: !_busy,
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.text,
              style: const TextStyle(
                fontSize: 18,
                letterSpacing: 1.2,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: 'امسح الباركود هنا...',
                prefixIcon: const Icon(Icons.qr_code_2),
                suffixIcon: _controller.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _controller.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (code) => _save(code),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: AppColors.danger, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _busy ? null : _generateInternal,
                  icon: const Icon(Icons.auto_awesome, size: 15),
                  label: const Text(
                    'توليد كود داخلي (29...)',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
                if (widget.currentBarcode != null &&
                    widget.currentBarcode!.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _save(''),
                    icon: Icon(
                      Icons.delete_outline,
                      size: 15,
                      color: AppColors.danger,
                    ),
                    label: Text(
                      'تفريغ الباركود',
                      style: TextStyle(fontSize: 11.5, color: AppColors.danger),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : () => _save(),
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check, size: 18),
          label: const Text('حفظ الباركود (Enter)'),
        ),
      ],
    );
  }
}
