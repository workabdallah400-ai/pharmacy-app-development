import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../database/database_helper.dart';

/// مزود الوصول لـ DatabaseHelper (يمكن استبداله في الاختبارات عبر overrides)
final databaseHelperProvider = Provider<DatabaseHelper>(
  (ref) => DatabaseHelper.instance,
);

/// قاعدة البيانات المفتوحة — تستخدمها الشاشات لعرض حالة التحميل/الخطأ
final databaseProvider = FutureProvider<Database>(
  (ref) => ref.watch(databaseHelperProvider).database,
);

/// إعدادات الصيدلية المخزنة في جدول settings
final settingsProvider = FutureProvider<Map<String, String>>(
  (ref) => ref.watch(databaseHelperProvider).getSettings(),
);

/// ساعة حية تتحدث كل ثانية (الشريط العلوي / الفاتورة)
final clockProvider = StreamProvider<DateTime>(
  (ref) => Stream<DateTime>.periodic(
    const Duration(seconds: 1),
    (_) => DateTime.now(),
  ),
);

/// إشارة "تغيّر المخزون": أي شاشة تعرض أرصدة تراقب هذا المزود،
/// وعند إتمام بيع أو استلام بضاعة يتم استدعاء bump() فتُحدَّث كل الشاشات.
class StockRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final stockRevisionProvider = NotifierProvider<StockRevisionNotifier, int>(
  StockRevisionNotifier.new,
);

/// التاريخ الحالي (YYYY-MM-DD) — يُبلغ المستمعين **فقط** عند تغيّر اليوم (منتصف الليل)
/// وليس كل ثانية، بفضل select.
/// البرنامج يعمل غالباً طوال الليل في الصيدليات ← كل ما يعتمد على "اليوم" يراقب هذا المزود.
final currentDayProvider = Provider<String>((ref) {
  return ref.watch(
    clockProvider.select(
      (now) => DatabaseHelper.isoDate(now.value ?? DateTime.now()),
    ),
  );
});

/// ملخص مبيعات اليوم (يتحدث بعد كل بيع/مرتجع وعند منتصف الليل)
final todaySummaryProvider =
    FutureProvider<({int invoices, int totalPiasters})>((ref) {
      ref.watch(currentDayProvider);
      ref.watch(stockRevisionProvider);
      return ref.watch(databaseHelperProvider).todaySummary();
    });
