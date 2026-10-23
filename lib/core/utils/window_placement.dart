// =============================================================================
//  حفظ واستعادة حجم وموضع النافذة بين التشغيلات
//  يُخزَّن في `<support>/window_placement.json` — لا يعتمد على أي حزمة إضافية.
// =============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

import 'app_logger.dart';

class WindowPlacement {
  const WindowPlacement({required this.bounds, this.maximized = false});

  final Rect bounds;
  final bool maximized;

  /// الحد الأدنى المقبول — يمنع استعادة نافذة أصغر من التخطيط الأدنى.
  static const Size minimumSize = Size(1180, 720);
  static const Size defaultSize = Size(1440, 900);

  Map<String, Object?> toJson() => {
    'x': bounds.left,
    'y': bounds.top,
    'width': bounds.width,
    'height': bounds.height,
    'maximized': maximized,
  };

  static Future<File?> _file() async {
    try {
      final support = await getApplicationSupportDirectory();
      return File(p.join(support.path, 'window_placement.json'));
    } catch (e) {
      AppLogger.warn('تعذر تحديد مجلد بيانات التطبيق لحفظ النافذة', e);
      return null;
    }
  }

  /// يقرأ آخر موضع محفوظ، ويتجاهل أي قيمة غير منطقية (شاشة أُزيلت، ملف تالف…).
  static Future<WindowPlacement?> load() async {
    try {
      final file = await _file();
      if (file == null || !await file.exists()) return null;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return null;
      final x = (raw['x'] as num?)?.toDouble();
      final y = (raw['y'] as num?)?.toDouble();
      final w = (raw['width'] as num?)?.toDouble();
      final h = (raw['height'] as num?)?.toDouble();
      if (x == null || y == null || w == null || h == null) return null;
      if (w < minimumSize.width || h < minimumSize.height) return null;
      // شاشات منطقية: نرفض الإحداثيات الشاردة (شاشة فُصلت مثلًا)
      if (x.abs() > 10000 || y.abs() > 10000 || w > 12000 || h > 12000) {
        return null;
      }
      return WindowPlacement(
        bounds: Rect.fromLTWH(x, y, w, h),
        maximized: raw['maximized'] == true,
      );
    } catch (e) {
      AppLogger.warn('تعذر قراءة موضع النافذة المحفوظ', e);
      return null;
    }
  }

  Future<void> save() async {
    final file = await _file();
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(toJson()), flush: true);
    } catch (e) {
      AppLogger.warn('تعذر حفظ موضع النافذة', e);
    }
  }

  /// يبدأ مراقبة النافذة وحفظ موضعها عند كل تغيير (بتأخير بسيط).
  static void attach() {
    windowManager.addListener(_PlacementWatcher());
  }
}

class _PlacementWatcher with WindowListener {
  Timer? _debounce;

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _persist);
  }

  Future<void> _persist() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (maximized) {
        // نحتفظ بالحجم العادي السابق حتى لا تُستعاد نافذة بحجم الشاشة كاملًا
        final existing = await WindowPlacement.load();
        if (existing != null) {
          await WindowPlacement(
            bounds: existing.bounds,
            maximized: true,
          ).save();
          return;
        }
      }
      final bounds = await windowManager.getBounds();
      await WindowPlacement(bounds: bounds, maximized: maximized).save();
    } catch (e) {
      AppLogger.warn('تعذر حفظ موضع النافذة', e);
    }
  }

  @override
  void onWindowResized() => _schedule();

  @override
  void onWindowMoved() => _schedule();

  @override
  void onWindowMaximize() => _schedule();

  @override
  void onWindowUnmaximize() => _schedule();

  @override
  void onWindowClose() {
    _debounce?.cancel();
    _persist();
  }
}
