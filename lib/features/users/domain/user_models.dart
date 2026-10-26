/// المستخدمون وصلاحياتهم — عند وجود مستخدم نشط واحد على الأقل تصبح شاشة
/// تسجيل الدخول إلزامية. بلا مستخدمين يُطلب إنشاء حساب المدير أول مرة.
library;

/// صلاحية منفصلة يمكن منحها لدور.
enum AppPermission {
  dashboard('لوحة المدير'),
  pos('نقطة البيع'),
  inventory('المخزون'),
  sales('الفواتير'),
  reports('التقارير'),
  customers('العملاء'),
  settings('الإعدادات'),
  discount('الخصومات'),
  returns('المرتجعات'),
  credit('البيع الآجل'),
  purchasing('المشتريات والموردون'),
  pricing('التسعير والباركود'),
  stocktake('الجرد'),
  backup('النسخ الاحتياطي والاستعادة'),
  auditLog('سجل التدقيق'),
  manageUsers('إدارة المستخدمين');

  const AppPermission(this.label);
  final String label;
}

/// أدوار جاهزة تغطي الاستخدام اليومي في الصيدلية.
enum UserRole {
  admin('مدير النظام', 'كل الصلاحيات بما فيها إدارة المستخدمين'),
  manager('مدير الصيدلية', 'كل الصلاحيات: الأسعار والجرد والمشتريات والموظفون'),
  cashier(
    'موظف',
    'البيع واستلام البضاعة وإضافة الأصناف — دون تغيير الأسعار أو الجرد',
  );

  const UserRole(this.label, this.description);
  final String label;
  final String description;

  static UserRole fromCode(String? code) =>
      values.firstWhere((r) => r.name == code, orElse: () => cashier);

  Set<AppPermission> get permissions => switch (this) {
    admin => AppPermission.values.toSet(),
    manager => AppPermission.values.toSet(),
    cashier => {
      AppPermission.pos,
      AppPermission.inventory,
      AppPermission.discount,
    },
  };

  bool can(AppPermission p) => permissions.contains(p);
}

class User {
  const User({
    required this.id,
    required this.name,
    required this.role,
    this.isActive = true,
    this.lastLoginAt,
    this.createdAt,
  });

  factory User.fromRow(Map<String, Object?> r) {
    String? clean(String k) {
      final v = (r[k] as String?)?.trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return User(
      id: (r['id'] as num?)?.toInt() ?? 0,
      name: (r['name'] as String?) ?? '',
      role: UserRole.fromCode(r['role'] as String?),
      isActive: (r['is_active'] as num?)?.toInt() == 1,
      lastLoginAt: clean('last_login_at'),
      createdAt: clean('created_at'),
    );
  }

  final int id;
  final String name;
  final UserRole role;
  final bool isActive;
  final String? lastLoginAt;
  final String? createdAt;

  bool can(AppPermission p) => role.can(p);
}

/// أعلى طول لرقم الدخول وأقله (أرقام فقط).
const int minPinLength = 4;
const int maxPinLength = 8;

/// سطر في سجل التدقيق.
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.userName,
    this.entity,
    this.entityId,
    this.details,
  });

  factory AuditEntry.fromRow(Map<String, Object?> r) {
    String? clean(String k) {
      final v = (r[k] as String?)?.trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return AuditEntry(
      id: (r['id'] as num?)?.toInt() ?? 0,
      userName: clean('user_name'),
      action: (r['action'] as String?) ?? '',
      entity: clean('entity'),
      entityId: (r['entity_id'] as num?)?.toInt(),
      details: clean('details'),
      createdAt: (r['created_at'] as String?) ?? '',
    );
  }

  final int id;
  final String? userName;
  final String action;
  final String? entity;
  final int? entityId;
  final String? details;
  final String createdAt;

  String get actorLabel => userName ?? 'النظام';
}
