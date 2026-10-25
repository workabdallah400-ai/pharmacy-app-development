/// هوية المستخدم الحالي — يقرأها سجل التدقيق عند كتابة أي حركة.
///
/// تُضبط عند تسجيل الدخول وتُفرَّغ عند الخروج. في وضع «بلا مستخدمين»
/// تبقى فارغة وتُسجَّل الحركات باسم «النظام».
abstract final class AuditSession {
  static int? userId;
  static String? userName;

  static bool get isSignedIn => userId != null;

  static void signIn({required int id, required String name}) {
    userId = id;
    userName = name;
  }

  static void signOut() {
    userId = null;
    userName = null;
  }
}
