# سجل التغييرات — صيدليتي

يتبع هذا الملف صيغة [Keep a Changelog](https://keepachangelog.com/ar/1.1.0/)
والإصدارات تتبع [Semantic Versioning](https://semver.org/lang/ar/).

## [غير مُصدَر]

### أُضيف
- مجلدات منصات سطح المكتب الثلاثة (`windows/`, `linux/`, `macos/`) — المشروع
  أصبح قابلًا للبناء فعليًا.
- خطوط Cairo الثلاثة (400/600/700) داخل `assets/fonts/`.
- ترخيص ملكية خاصة (`LICENSE`) وسجل تغييرات (`CHANGELOG.md`).

### أُصلح
- تعارض `TextDirection` بين `package:intl` و`dart:ui` في 5 شاشات (كان يمنع
  الترجمة بالكامل).
- `@override` في `return_dialog.dart` كان محجوبًا بحقل باسم `override`.
- `use_build_context_synchronously` في جدول الفواتير (احتمال انهيار بعد `await`).
- `onReorder` المهجور في إدارة التصنيفات ← `onReorderItem` مع تصحيح حساب الفهرس.
- توثيق `README.md` كان يشير إلى ملف غير موجود.

### تغيّر
- `dart format` على المشروع كاملًا (85 ملفًا) و`dart fix --apply` (34 إصلاحًا).

---

## [1.0.0] — 2026-10-23

أول إصدار كامل: نقطة بيع، مخزون بـ FEFO، فواتير ومرتجعات، تقارير، ورديات
وإغلاق درج، إعدادات ونسخ احتياطي، طباعة حرارية PDF مع باركود Code-128.
