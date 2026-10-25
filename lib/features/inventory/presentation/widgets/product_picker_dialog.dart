import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/inventory_models.dart';

/// حوار بحث واختيار صنف من المخزون (بالاسم/المادة الفعالة/الباركود).
Future<InventoryItem?> showProductPickerDialog(
  BuildContext context, {
  String title = 'اختيار صنف',
}) {
  return showDialog<InventoryItem>(
    context: context,
    builder: (_) => _ProductPickerDialog(title: title),
  );
}

class _ProductPickerDialog extends ConsumerStatefulWidget {
  const _ProductPickerDialog({required this.title});
  final String title;

  @override
  ConsumerState<_ProductPickerDialog> createState() =>
      _ProductPickerDialogState();
}

class _ProductPickerDialogState extends ConsumerState<_ProductPickerDialog> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<InventoryItem> _rows = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await ref
          .read(databaseHelperProvider)
          .getInventory(search: _search.text);
      if (!mounted) return;
      setState(() {
        _rows = rows.map(InventoryItem.fromRow).toList(growable: false);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الأصناف: $e';
      });
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: Row(
        children: [
          const Icon(Icons.inventory_2_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Text(widget.title),
        ],
      ),
      content: SizedBox(
        width: 620,
        height: 460,
        child: Column(
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو المادة الفعالة أو امسح الباركود',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _load();
                        },
                      ),
              ),
              onChanged: (v) {
                setState(() {});
                _onSearch(v);
              },
              onSubmitted: (_) {
                if (_rows.isNotEmpty) {
                  Navigator.of(context).pop(_rows.first);
                }
              },
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    )
                  : _rows.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد أصناف مطابقة',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _rows.length,
                      itemBuilder: (context, i) {
                        final p = _rows[i];
                        return ListTile(
                          dense: true,
                          onTap: () => Navigator.of(context).pop(p),
                          leading: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: p.categoryColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          title: Text(p.name),
                          subtitle: Text(
                            [
                              if (p.genericName != null) p.genericName!,
                              if (p.barcode != null) p.barcode!,
                              if (p.categoryName != null) p.categoryName!,
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(
                            p.formatQuantity(p.sellableQuantity),
                            style: TextStyle(
                              fontSize: 12,
                              color: p.stockLevel.color,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء (Esc)'),
        ),
      ],
    );
  }
}
