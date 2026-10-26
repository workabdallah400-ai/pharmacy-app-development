import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/app/navigation.dart';
import 'package:pharmacy_pos/core/security/pin_hash.dart';
import 'package:pharmacy_pos/features/users/domain/user_models.dart';

void main() {
  group('تشفير رقم الدخول', () {
    test('الصيغة: من ٤ إلى ٨ أرقام فقط', () {
      expect(isValidPinFormat('1234'), isTrue);
      expect(isValidPinFormat('12345678'), isTrue);
      expect(isValidPinFormat('123'), isFalse);
      expect(isValidPinFormat('123456789'), isFalse);
      expect(isValidPinFormat('12a4'), isFalse);
      expect(isValidPinFormat(''), isFalse);
      expect(isValidPinFormat(' 1234'), isFalse);
    });

    test('الملح عشوائي بطول ٣٢ حرفًا hex', () {
      final a = generatePinSalt();
      final b = generatePinSalt();
      expect(a, hasLength(32));
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(a, isNot(b));
    });

    test('البصمة ثابتة لنفس الملح والرقم ومختلفة بغيرهما', () {
      const salt = 'aabbccddeeff00112233445566778899';
      final h1 = hashPin('1234', salt);
      final h2 = hashPin('1234', salt);
      expect(h1, h2);
      expect(h1, hasLength(64));
      expect(h1, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(hashPin('1234', 'ffffffffffffffffffffffffffffffff'), isNot(h1));
      expect(hashPin('4321', salt), isNot(h1));
      expect(h1, isNot(contains('1234')));
    });

    test('المقارنة تقبل الصحيح وترفض الخطأ والطول المختلف', () {
      const salt = 'aabbccddeeff00112233445566778899';
      final hash = hashPin('5555', salt);
      expect(pinMatches(pin: '5555', salt: salt, expectedHash: hash), isTrue);
      expect(pinMatches(pin: '5556', salt: salt, expectedHash: hash), isFalse);
      expect(
        pinMatches(pin: '5555', salt: salt, expectedHash: 'short'),
        isFalse,
      );
    });
  });

  group('الأدوار والصلاحيات', () {
    test('مدير النظام يملك كل الصلاحيات', () {
      for (final p in AppPermission.values) {
        expect(UserRole.admin.can(p), isTrue, reason: p.name);
      }
    });

    test('مدير الصيدلية يملك كل الصلاحيات بما فيها إدارة المستخدمين', () {
      for (final p in AppPermission.values) {
        expect(UserRole.manager.can(p), isTrue, reason: p.name);
      }
    });

    test('الموظف: بيع ومخزون فقط — دون أسعار أو جرد أو مشتريات', () {
      expect(UserRole.cashier.can(AppPermission.pos), isTrue);
      expect(UserRole.cashier.can(AppPermission.inventory), isTrue);
      expect(UserRole.cashier.can(AppPermission.discount), isTrue);

      expect(UserRole.cashier.can(AppPermission.pricing), isFalse);
      expect(UserRole.cashier.can(AppPermission.stocktake), isFalse);
      expect(UserRole.cashier.can(AppPermission.purchasing), isFalse);
      expect(UserRole.cashier.can(AppPermission.dashboard), isFalse);
      expect(UserRole.cashier.can(AppPermission.sales), isFalse);
      expect(UserRole.cashier.can(AppPermission.customers), isFalse);
      expect(UserRole.cashier.can(AppPermission.credit), isFalse);
      expect(UserRole.cashier.can(AppPermission.reports), isFalse);
      expect(UserRole.cashier.can(AppPermission.settings), isFalse);
      expect(UserRole.cashier.can(AppPermission.backup), isFalse);
      expect(UserRole.cashier.can(AppPermission.manageUsers), isFalse);
    });

    test('دور غير معروف يُقرأ كاشير', () {
      expect(UserRole.fromCode('owner'), UserRole.cashier);
      expect(UserRole.fromCode(null), UserRole.cashier);
      expect(UserRole.fromCode('admin'), UserRole.admin);
    });
  });

  group('أقسام التطبيق حسب الدور', () {
    test('المدير يرى لوحة المدير والموظف لا يراها', () {
      const manager = User(id: 1, name: 'مدير', role: UserRole.manager);
      const employee = User(id: 2, name: 'موظف', role: UserRole.cashier);

      expect(AppSection.dashboard.visibleFor(manager), isTrue);
      expect(AppSection.dashboard.visibleFor(employee), isFalse);
      expect(AppSection.pos.visibleFor(employee), isTrue);
      expect(AppSection.inventory.visibleFor(employee), isTrue);
      for (final s in [
        AppSection.sales,
        AppSection.reports,
        AppSection.customers,
        AppSection.settings,
      ]) {
        expect(s.visibleFor(employee), isFalse, reason: s.name);
      }
    });
  });

  group('نماذج المستخدم وسجل التدقيق', () {
    test('User.fromRow يقرأ الحقول ويحدد النشاط', () {
      final u = User.fromRow({
        'id': 3,
        'name': 'منى',
        'role': 'manager',
        'is_active': 0,
        'last_login_at': '2026-01-01 10:00:00',
        'created_at': '  ',
      });
      expect(u.id, 3);
      expect(u.name, 'منى');
      expect(u.role, UserRole.manager);
      expect(u.isActive, isFalse);
      expect(u.lastLoginAt, '2026-01-01 10:00:00');
      expect(u.createdAt, isNull);
      expect(u.can(AppPermission.manageUsers), isTrue);
    });

    test('AuditEntry.fromRow ونص الفاعل', () {
      final e = AuditEntry.fromRow({
        'id': 9,
        'user_name': ' ',
        'action': 'sale',
        'entity': 'sale',
        'entity_id': 12,
        'details': 'INV-1',
        'created_at': '2026-05-01 09:30:00',
      });
      expect(e.id, 9);
      expect(e.userName, isNull);
      expect(e.actorLabel, 'النظام');
      expect(e.entityId, 12);
      expect(e.details, 'INV-1');

      final named = AuditEntry.fromRow({
        'id': 10,
        'user_name': 'أحمد',
        'action': 'login',
        'created_at': '2026-05-01 09:31:00',
      });
      expect(named.actorLabel, 'أحمد');
    });
  });
}
