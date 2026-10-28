import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audit/audit_session.dart';
import '../../../core/database/users_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/user_models.dart';

/// إشارة تغيّر المستخدمين — تُطلق بعد أي إضافة/تعديل/حذف.
class UsersRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final usersRevisionProvider = NotifierProvider<UsersRevisionNotifier, int>(
  UsersRevisionNotifier.new,
);

/// حالة الدخول الحالية.
class AuthState {
  const AuthState({
    this.user,
    this.loading = true,
    this.loginRequired = false,
    this.activeUsers = 0,
    this.error,
  });

  /// المستخدم المسجّل دخوله (null في الوضع المفتوح).
  final User? user;
  final bool loading;

  /// هل يجب عرض شاشة الدخول؟ (يوجد مستخدم نشط واحد على الأقل)
  final bool loginRequired;
  final int activeUsers;
  final String? error;

  bool get signedIn => user != null;

  /// بلا أي مستخدم نشط ← الوضع المفتوح (شاشة إنشاء حساب المدير أول مرة).
  bool get openMode => !loginRequired;

  /// هل نحن في أول تشغيل ونحتاج إنشاء حساب المدير؟
  bool get needsSetup => !loading && error == null && activeUsers == 0;

  bool can(AppPermission p) => user == null || user!.can(p);

  AuthState copyWith({
    User? user,
    bool clearUser = false,
    bool? loading,
    bool? loginRequired,
    int? activeUsers,
    String? error,
    bool clearError = false,
  }) => AuthState(
    user: clearUser ? null : (user ?? this.user),
    loading: loading ?? this.loading,
    loginRequired: loginRequired ?? this.loginRequired,
    activeUsers: activeUsers ?? this.activeUsers,
    error: clearError ? null : (error ?? this.error),
  );
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(load);
    return const AuthState();
  }

  /// يعيد قراءة الوضع من قاعدة البيانات (عند بدء التشغيل أو بعد تغيير الإعدادات).
  Future<void> load() async {
    try {
      final db = ref.read(databaseHelperProvider);
      final active = await db.countUsers(activeOnly: true);
      final user = state.user;

      // المستخدم الحالي قد يكون أُوقف أو حُذف من شاشة المستخدمين
      User? current = user;
      if (current != null) {
        final rows = await db.getUsers();
        final match = rows
            .where((r) => (r['id'] as num?)?.toInt() == current!.id)
            .toList();
        if (match.isEmpty || (match.first['is_active'] as num?)?.toInt() != 1) {
          current = null;
        } else {
          current = User.fromRow(match.first);
        }
      }

      // تسجيل الدخول إلزامي بمجرد وجود مستخدم نشط — لا يوجد مفتاح تعطيل.
      final gate = active > 0;
      if (!gate && current == null) {
        AuditSession.signOut();
      } else if (current != null) {
        AuditSession.signIn(id: current.id, name: current.name);
      }

      state = AuthState(
        user: current,
        loading: false,
        loginRequired: gate,
        activeUsers: active,
      );
    } catch (e) {
      state = AuthState(loading: false, error: '$e');
    }
  }

  /// محاولة دخول برقم سري. تُرجع null عند النجاح أو رسالة خطأ.
  Future<String?> signIn({required int userId, required String pin}) async {
    try {
      final db = ref.read(databaseHelperProvider);
      final row = await db.verifyUserPin(userId: userId, pin: pin.trim());
      if (row == null) return 'الرقم السري غير صحيح';
      final user = User.fromRow(row);
      AuditSession.signIn(id: user.id, name: user.name);
      await db.recordAudit(
        action: 'login',
        entity: 'user',
        entityId: user.id,
        details: user.name,
      );
      state = state.copyWith(user: user, loginRequired: true, loading: false);
      return null;
    } catch (e) {
      return 'تعذّر تسجيل الدخول: $e';
    }
  }

  /// دخول فوري كأي مستخدم بتصريح المطور (دون الحاجة لكلمة سر المستخدم)
  Future<void> developerSignInAs(User user) async {
    AuditSession.signIn(id: user.id, name: user.name);
    try {
      final db = ref.read(databaseHelperProvider);
      await db.recordAudit(
        action: 'developer_impersonate',
        entity: 'user',
        entityId: user.id,
        details: 'دخول المطور بحساب ${user.name}',
      );
    } catch (_) {}
    state = state.copyWith(user: user, loginRequired: true, loading: false);
  }

  /// دخول فوري للمطور كـ Super Admin بكافة الصلاحيات
  Future<void> developerSignInAsSuperAdmin() async {
    const superAdmin = User(
      id: 0,
      name: 'المطور (Super Admin)',
      role: UserRole.admin,
      isActive: true,
    );
    AuditSession.signIn(id: 0, name: superAdmin.name);
    state = state.copyWith(
      user: superAdmin,
      loginRequired: true,
      loading: false,
    );
  }

  /// خروج / قفل الشاشة (يبقى المستخدم مطالبًا بالرقم السري).
  Future<void> signOut() async {
    final user = state.user;
    if (user != null) {
      try {
        await ref
            .read(databaseHelperProvider)
            .recordAudit(
              action: 'logout',
              entity: 'user',
              entityId: user.id,
              details: user.name,
            );
      } catch (_) {
        // الخروج يجب ألا يفشل بسبب السجل
      }
    }
    AuditSession.signOut();
    state = state.copyWith(clearUser: true, loading: false);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// المستخدم الحالي (null = وضع مفتوح).
final currentUserProvider = Provider<User?>(
  (ref) => ref.watch(authProvider).user,
);

/// مستخدمو النظام (الأحدث تعديلًا حسب الدور والاسم).
final usersProvider = FutureProvider<List<User>>((ref) async {
  ref.watch(usersRevisionProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .getUsers(includeInactive: true);
  return rows.map(User.fromRow).toList(growable: false);
});

/// نص البحث في سجل التدقيق.
class AuditQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final auditQueryProvider = NotifierProvider<AuditQueryNotifier, String>(
  AuditQueryNotifier.new,
);

/// سجل التدقيق الأحدث أولًا (مع بحث اختياري).
final auditLogProvider = FutureProvider<List<AuditEntry>>((ref) async {
  ref.watch(usersRevisionProvider);
  final query = ref.watch(auditQueryProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .getAuditLog(search: query);
  return rows.map(AuditEntry.fromRow).toList(growable: false);
});
