import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/providers/core_providers.dart';
import 'package:pharmacy_pos/shared/widgets/marquee_ticker.dart';

void main() {
  testWidgets('يعرض الشريط المتحرك عندما يكون مفعّلاً في الإعدادات', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            (ref) => Future.value({
              'contact_marquee_enabled': '1',
              'contact_marquee_text':
                  'للدعم الفني وتطوير وتراخيص النظام | م/ عبد الله جميل — هاتف / واتساب: 01201395243',
              'contact_marquee_phone': '01201395243',
            }),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: ContactMarqueeBar())),
      ),
    );

    // ننتظر تحميل الإعدادات من مزود FutureProvider
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('الدعم والتطوير'), findsOneWidget);
    expect(find.text('01201395243'), findsOneWidget);
    expect(find.byType(ContactMarqueeBar), findsOneWidget);
  });

  testWidgets('يختفي الشريط المتحرك تماماً عند تعطيله من الإعدادات', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            (ref) => Future.value({
              'contact_marquee_enabled': '0',
              'contact_marquee_text':
                  'للدعم الفني وتطوير وتراخيص النظام | م/ عبد الله جميل — هاتف / واتساب: 01201395243',
              'contact_marquee_phone': '01201395243',
            }),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: ContactMarqueeBar())),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('الدعم والتطوير'), findsNothing);
    expect(find.text('01201395243'), findsNothing);
  });
}
