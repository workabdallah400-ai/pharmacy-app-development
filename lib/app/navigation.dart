import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/users/domain/user_models.dart';

/// أقسام التطبيق الرئيسية (التوجيه الداخلي لسطح المكتب)
enum AppSection {
  dashboard(
    label: 'لوحة المدير',
    subtitle: 'نظرة سريعة وإجراءات الإدارة',
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard,
    shortcut: LogicalKeyboardKey.f1,
  ),
  pos(
    label: 'نقطة البيع',
    subtitle: 'الكاشير وإصدار الفواتير',
    icon: Icons.point_of_sale_outlined,
    selectedIcon: Icons.point_of_sale,
    shortcut: LogicalKeyboardKey.f2,
  ),
  inventory(
    label: 'المخزون',
    subtitle: 'الأصناف والتشغيلات وتواريخ الصلاحية',
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
    shortcut: LogicalKeyboardKey.f3,
  ),
  sales(
    label: 'الفواتير',
    subtitle: 'سجل المبيعات والمرتجعات',
    icon: Icons.receipt_long_outlined,
    selectedIcon: Icons.receipt_long,
    shortcut: LogicalKeyboardKey.f4,
  ),
  reports(
    label: 'التقارير',
    subtitle: 'الأرباح وحركة الأصناف وقرب الانتهاء',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights,
    shortcut: LogicalKeyboardKey.f5,
  ),
  customers(
    label: 'العملاء',
    subtitle: 'الحسابات الآجلة والسداد وكشوف الحساب',
    icon: Icons.people_alt_outlined,
    selectedIcon: Icons.people_alt,
    shortcut: LogicalKeyboardKey.f6,
  ),
  settings(
    label: 'الإعدادات',
    subtitle: 'بيانات الصيدلية والنسخ الاحتياطي',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    shortcut: LogicalKeyboardKey.f7,
  );

  const AppSection({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selectedIcon,
    required this.shortcut,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final IconData selectedIcon;
  final LogicalKeyboardKey shortcut;

  AppPermission get permission => switch (this) {
    AppSection.dashboard => AppPermission.dashboard,
    AppSection.pos => AppPermission.pos,
    AppSection.inventory => AppPermission.inventory,
    AppSection.sales => AppPermission.sales,
    AppSection.reports => AppPermission.reports,
    AppSection.customers => AppPermission.customers,
    AppSection.settings => AppPermission.settings,
  };

  /// الوضع المفتوح (بلا مستخدم) يرى كل الأقسام.
  bool visibleFor(User? user) => user == null || user.can(permission);
}

/// Riverpod 3 Notifier لإدارة القسم الحالي
class NavigationNotifier extends Notifier<AppSection> {
  @override
  AppSection build() => AppSection.pos; // الكاشير هو الشاشة الافتراضية

  void go(AppSection section) => state = section;
}

final navigationProvider = NotifierProvider<NavigationNotifier, AppSection>(
  NavigationNotifier.new,
);
