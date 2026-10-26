import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/users/application/users_providers.dart';
import 'package:pharmacy_pos/features/users/domain/user_models.dart';
import 'package:pharmacy_pos/features/users/presentation/login_gate.dart';

class _FakeAuth extends AuthNotifier {
  _FakeAuth(this.initial);
  final AuthState initial;

  @override
  AuthState build() => initial;

  @override
  Future<void> load() async {}
}

Widget _app(AuthState auth, {List<User> users = const []}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith(() => _FakeAuth(auth)),
      usersProvider.overrideWith((ref) async => users),
    ],
    child: const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: LoginGate(child: Text('APP_CONTENT')),
      ),
    ),
  );
}

void main() {
  testWidgets('أول تشغيل: شاشة إنشاء حساب المدير بدل التطبيق', (tester) async {
    await tester.pumpWidget(
      _app(const AuthState(loading: false, activeUsers: 0)),
    );
    await tester.pump();

    expect(find.text('أول تشغيل — أنشئ حساب المدير'), findsOneWidget);
    expect(find.text('تأكيد الرقم السري *'), findsOneWidget);
    expect(find.text('APP_CONTENT'), findsNothing);
  });

  testWidgets('وجود مستخدم: شاشة الدخول تعرض حسابات الموظفين', (tester) async {
    await tester.pumpWidget(
      _app(
        const AuthState(loading: false, activeUsers: 1, loginRequired: true),
        users: const [
          User(id: 1, name: 'منى', role: UserRole.cashier),
          User(id: 2, name: 'مدير', role: UserRole.manager),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('منى'), findsOneWidget);
    expect(find.text('موظف'), findsOneWidget);
    expect(find.text('APP_CONTENT'), findsNothing);
  });

  testWidgets('بعد نجاح الدخول يظهر التطبيق', (tester) async {
    await tester.pumpWidget(
      _app(
        const AuthState(
          loading: false,
          activeUsers: 1,
          loginRequired: true,
          user: User(id: 1, name: 'منى', role: UserRole.cashier),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('APP_CONTENT'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsNothing);
  });
}
