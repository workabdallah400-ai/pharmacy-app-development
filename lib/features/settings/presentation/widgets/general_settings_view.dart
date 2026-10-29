import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_mode.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_snackbar.dart';
import '../../../../shared/widgets/dashboard_cards.dart';
import '../../application/settings_actions.dart';

// =============================================================================
//  بيانات الصيدلية
// =============================================================================

class PharmacySettingsView extends ConsumerWidget {
  const PharmacySettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(settingsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('خطأ: $e')),
          data: (s) => _PharmacyForm(initial: s),
        );
  }
}

class _PharmacyForm extends ConsumerStatefulWidget {
  const _PharmacyForm({required this.initial});
  final Map<String, String> initial;

  @override
  ConsumerState<_PharmacyForm> createState() => _PharmacyFormState();
}

class _PharmacyFormState extends ConsumerState<_PharmacyForm> {
  static const _keys = [
    'pharmacy_name',
    'pharmacy_address',
    'pharmacy_phone',
    'tax_number',
    'commercial_register',
    'invoice_footer',
  ];

  late final Map<String, TextEditingController> _c = {
    for (final k in _keys)
      k: TextEditingController(text: widget.initial[k] ?? ''),
  };
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final c in _c.values) {
      c.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_c['pharmacy_name']!.text.trim().isEmpty) {
      showAppSnack(context, 'اسم الصيدلية مطلوب', kind: SnackKind.warning);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(settingsActionsProvider).save({
        for (final k in _keys) k: _c[k]!.text,
      });
      if (mounted) {
        showAppSnack(
          context,
          'تم حفظ بيانات الصيدلية',
          kind: SnackKind.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر الحفظ: $e', kind: SnackKind.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    String key,
    String label, {
    bool ltr = false,
    int maxLines = 1,
    String? hint,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _c[key],
        maxLines: maxLines,
        textDirection: ltr ? TextDirection.ltr : null,
        inputFormatters: ltr
            ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9\-+ /]'))]
            : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String v(String k) => _c[k]!.text.trim();

    return ListView(
      children: [
        SectionCard(
          title: 'بيانات الصيدلية',
          icon: Icons.storefront_outlined,
          subtitle: 'تظهر في رأس الإيصالات والتقارير المطبوعة',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _field(
                      'pharmacy_name',
                      'اسم الصيدلية *',
                      icon: Icons.local_pharmacy_outlined,
                    ),
                    _field(
                      'pharmacy_address',
                      'العنوان',
                      icon: Icons.place_outlined,
                      hint: 'مثال: 15 شارع التحرير — الدقي — الجيزة',
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            'pharmacy_phone',
                            'رقم الهاتف',
                            ltr: true,
                            icon: Icons.phone_outlined,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field(
                            'tax_number',
                            'رقم التسجيل الضريبي',
                            ltr: true,
                            icon: Icons.badge_outlined,
                          ),
                        ),
                      ],
                    ),
                    _field(
                      'commercial_register',
                      'رقم السجل التجاري',
                      ltr: true,
                      icon: Icons.business_outlined,
                    ),
                    _field(
                      'invoice_footer',
                      'رسالة أسفل الإيصال',
                      maxLines: 2,
                      icon: Icons.short_text,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(
                width: 290,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'معاينة رأس الإيصال',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const [
                          BoxShadow(color: Colors.black54, blurRadius: 10),
                        ],
                      ),
                      child: DefaultTextStyle(
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          color: Colors.black,
                          fontSize: 11,
                        ),
                        textAlign: TextAlign.center,
                        child: Column(
                          children: [
                            Text(
                              v('pharmacy_name').isEmpty
                                  ? 'اسم الصيدلية'
                                  : v('pharmacy_name'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (v('pharmacy_address').isNotEmpty)
                              Text(v('pharmacy_address')),
                            if (v('pharmacy_phone').isNotEmpty)
                              Text('هاتف: ${v('pharmacy_phone')}'),
                            if (v('tax_number').isNotEmpty)
                              Text('رقم التسجيل الضريبي: ${v('tax_number')}'),
                            if (v('commercial_register').isNotEmpty)
                              Text('سجل تجاري: ${v('commercial_register')}'),
                            Container(
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              width: double.infinity,
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.black),
                              ),
                              child: const Text(
                                'فاتورة مبيعات',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Text(
                              '............................................',
                              style: TextStyle(color: Colors.black38),
                            ),
                            const SizedBox(height: 6),
                            if (v('invoice_footer').isNotEmpty)
                              Text(
                                v('invoice_footer'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ البيانات'),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
//  البيع والطباعة والمخزون
// =============================================================================

class PreferencesSettingsView extends ConsumerWidget {
  const PreferencesSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(settingsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('خطأ: $e')),
          data: (s) => _PreferencesForm(initial: s),
        );
  }
}

class _PreferencesForm extends ConsumerStatefulWidget {
  const _PreferencesForm({required this.initial});
  final Map<String, String> initial;

  @override
  ConsumerState<_PreferencesForm> createState() => _PreferencesFormState();
}

class _PreferencesFormState extends ConsumerState<_PreferencesForm> {
  late int _nearExpiry =
      int.tryParse(widget.initial['near_expiry_days'] ?? '') ?? 90;
  late int _returnWindow =
      int.tryParse(widget.initial['return_window_days'] ?? '') ?? 14;
  late bool _requireShift =
      (widget.initial['require_open_shift'] ?? '1') == '1';
  late bool _autoPrint = widget.initial['auto_print_after_sale'] == '1';
  late String _format = widget.initial['receipt_format'] ?? 'roll80';
  late bool _arabicDigits = widget.initial['use_arabic_digits'] == '1';
  late bool _autoBackup = (widget.initial['auto_backup'] ?? '1') == '1';
  late bool _opBackup =
      (widget.initial['backup_after_each_operation'] ?? '0') == '1';
  late String _themeMode = (widget.initial['theme_mode'] ?? 'dark') == 'light'
      ? 'light'
      : 'dark';
  late String _uiFontScale = widget.initial['ui_font_scale'] ?? 'auto';
  late bool _marqueeEnabled =
      (widget.initial['contact_marquee_enabled'] ?? '1') == '1';
  late final TextEditingController _marqueeText = TextEditingController(
    text: (widget.initial['contact_marquee_text']?.trim().isNotEmpty ?? false)
        ? widget.initial['contact_marquee_text']!
        : 'للدعم الفني وتطوير وتراخيص النظام | م/ عبد الله جميل — هاتف / واتساب: 01201395243',
  );
  late final TextEditingController _marqueePhone = TextEditingController(
    text: (widget.initial['contact_marquee_phone']?.trim().isNotEmpty ?? false)
        ? widget.initial['contact_marquee_phone']!
        : '01201395243',
  );
  late bool _taxInclusive = (widget.initial['tax_inclusive'] ?? '1') == '1';
  late bool _startupAlerts = (widget.initial['startup_alerts'] ?? '1') == '1';
  late bool _autoCheckUpdates =
      (widget.initial['auto_check_updates'] ?? '1') == '1';
  late bool _autoInstallUpdates =
      (widget.initial['auto_install_updates'] ?? '1') == '1';
  late final TextEditingController _updateUrl = TextEditingController(
    text: widget.initial['update_manifest_url'] ?? '',
  );
  late final TextEditingController _taxRate = TextEditingController(
    text: (((int.tryParse(widget.initial['tax_rate_bp'] ?? '') ?? 1400)) / 100)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.00$'), ''),
  );
  bool _saving = false;

  static const _expiryOptions = [30, 60, 90, 120, 180];
  static const _windowOptions = [3, 7, 14, 30, 60];

  @override
  void dispose() {
    _marqueePhone.dispose();
    _marqueeText.dispose();
    _taxRate.dispose();
    _updateUrl.dispose();
    super.dispose();
  }

  /// تبديل وضع الألوان فوراً (بدون انتظار زر الحفظ) مع حفظ الاختيار.
  Future<void> _applyTheme(String mode) async {
    if (mode == _themeMode) return;
    setState(() => _themeMode = mode);
    ref
        .read(themeModeProvider.notifier)
        .set(mode == 'light' ? ThemeMode.light : ThemeMode.dark);
    try {
      await ref.read(settingsActionsProvider).save({'theme_mode': mode});
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          'تعذر حفظ وضع الألوان: $e',
          kind: SnackKind.error,
        );
      }
    }
  }

  /// تغيير مقياس الخط فوراً وتطبيقه على كل الواجهات مع حفظ الاختيار.
  Future<void> _applyFontScale(String scale) async {
    if (scale == _uiFontScale) return;
    setState(() => _uiFontScale = scale);
    ref.read(uiFontScaleProvider.notifier).set(scale);
    try {
      await ref.read(settingsActionsProvider).save({'ui_font_scale': scale});
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر حفظ مقياس الخط: $e', kind: SnackKind.error);
      }
    }
  }

  Future<void> _pickUpdateFolder() async {
    try {
      final dir = await getDirectoryPath(
        confirmButtonText: 'اختيار مجلد التحديثات',
      );
      if (dir == null || dir.isEmpty) return;
      _updateUrl.text = dir;
      setState(() {});
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          'تعذر فتح نافذة اختيار المجلد: $e',
          kind: SnackKind.error,
        );
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final percent =
          double.tryParse(_taxRate.text.trim().replaceAll(',', '.')) ?? 14;
      final rateBp = (percent * 100).round().clamp(0, 10000);
      await ref.read(settingsActionsProvider).save({
        'near_expiry_days': '$_nearExpiry',
        'return_window_days': '$_returnWindow',
        'require_open_shift': _requireShift ? '1' : '0',
        'auto_print_after_sale': _autoPrint ? '1' : '0',
        'receipt_format': _format,
        'use_arabic_digits': _arabicDigits ? '1' : '0',
        'auto_backup': _autoBackup ? '1' : '0',
        'backup_after_each_operation': _opBackup ? '1' : '0',
        'theme_mode': _themeMode,
        'ui_font_scale': _uiFontScale,
        'contact_marquee_enabled': _marqueeEnabled ? '1' : '0',
        'contact_marquee_text': _marqueeText.text.trim(),
        'contact_marquee_phone': _marqueePhone.text.trim(),
        'tax_rate_bp': '$rateBp',
        'tax_inclusive': _taxInclusive ? '1' : '0',
        'startup_alerts': _startupAlerts ? '1' : '0',
        'auto_check_updates': _autoCheckUpdates ? '1' : '0',
        'auto_install_updates': _autoInstallUpdates ? '1' : '0',
        'update_manifest_url': _updateUrl.text.trim(),
      });
      if (mounted) {
        showAppSnack(
          context,
          'تم حفظ الإعدادات — بعض النصوص الثابتة تتحدث بعد إعادة فتح البرنامج',
          kind: SnackKind.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر الحفظ: $e', kind: SnackKind.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<DropdownMenuItem<int>> _dayItems(List<int> options, int current) {
    final values = {...options, current}.toList()..sort();
    return [
      for (final d in values)
        DropdownMenuItem(value: d, child: Text('${Fmt.number(d)} يوم')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        SectionCard(
          title: 'الكاشير والورديات',
          icon: Icons.point_of_sale_outlined,
          child: Column(
            children: [
              SwitchListTile(
                value: _requireShift,
                onChanged: (v) => setState(() => _requireShift = v),
                title: const Text('البيع يتطلب وردية مفتوحة'),
                subtitle: const Text(
                  'يُطلب من الكاشير فتح وردية قبل إتمام أول فاتورة — موصى به لضبط الدرج',
                ),
              ),
              SwitchListTile(
                value: _autoPrint,
                onChanged: (v) => setState(() => _autoPrint = v),
                title: const Text('فتح طباعة الإيصال تلقائياً بعد كل بيع'),
                subtitle: const Text(
                  'تظهر معاينة الطباعة مباشرة — اضغط Enter للطباعة',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'الطباعة',
          icon: Icons.print_outlined,
          subtitle:
              'المقاس الافتراضي للإيصالات والتقارير (يمكن تغييره من نافذة المعاينة)',
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 'roll80',
                  icon: Icon(Icons.receipt_long_outlined),
                  label: Text('حراري 80 مم'),
                ),
                ButtonSegment(
                  value: 'roll57',
                  icon: Icon(Icons.receipt_outlined),
                  label: Text('حراري 57 مم'),
                ),
                ButtonSegment(
                  value: 'a5',
                  icon: Icon(Icons.description_outlined),
                  label: Text('A5'),
                ),
                ButtonSegment(
                  value: 'a4',
                  icon: Icon(Icons.article_outlined),
                  label: Text('A4'),
                ),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'المخزون والمرتجعات',
          icon: Icons.inventory_2_outlined,
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _nearExpiry,
                  decoration: const InputDecoration(
                    labelText: 'التنبيه بقرب انتهاء الصلاحية قبل',
                    helperText: 'يظهر في المخزون والكاشير وحوار الاستلام',
                  ),
                  items: _dayItems(_expiryOptions, _nearExpiry),
                  onChanged: (v) =>
                      setState(() => _nearExpiry = v ?? _nearExpiry),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _returnWindow,
                  decoration: const InputDecoration(
                    labelText: 'مهلة الاسترجاع',
                    helperText: 'بعدها يحتاج المرتجع استثناءً صريحاً',
                  ),
                  items: _dayItems(_windowOptions, _returnWindow),
                  onChanged: (v) =>
                      setState(() => _returnWindow = v ?? _returnWindow),
                ),
              ),
            ],
          ),
        ),
        SwitchListTile(
          value: _startupAlerts,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => setState(() => _startupAlerts = v),
          title: const Text('عرض تنبيهات المخزون عند بدء التشغيل'),
          subtitle: const Text(
            'حوار يلخّص التشغيلات المنتهية والتي قاربت على الانتهاء '
            'والأصناف عند حد إعادة الطلب — مع انتقال مباشر للمخزون',
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'الضرائب',
          icon: Icons.account_balance_outlined,
          subtitle: 'تُستخدم في التقرير الضريبي (التقارير ← التقرير الضريبي)',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _taxRate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'نسبة ضريبة القيمة المضافة %',
                    helperText:
                        'مثال: 14 — اتركها 0 إن كانت الصيدلية غير مسجلة',
                    suffixText: '%',
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: SwitchListTile(
                  value: _taxInclusive,
                  onChanged: (v) => setState(() => _taxInclusive = v),
                  title: const Text('أسعار البيع تشمل الضريبة'),
                  subtitle: const Text(
                    'الشائع في التجزئة — إن أغلقتها تُضاف الضريبة على الأسعار',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'العرض والنظام',
          icon: Icons.display_settings_outlined,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('وضع الألوان'),
                          const SizedBox(height: 2),
                          Text(
                            'الداكن مريح للعين ليلاً والفاتح أوضح في الإضاءة القوية',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: 'dark',
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('داكن'),
                        ),
                        ButtonSegment(
                          value: 'light',
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('فاتح'),
                        ),
                      ],
                      selected: {_themeMode},
                      onSelectionChanged: (s) => _applyTheme(s.first),
                    ),
                  ],
                ),
              ),
              const Divider(height: 24),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('حجم الخط وتكبير الواجهة'),
                          const SizedBox(height: 2),
                          Text(
                            'يتكيف تلقائياً مع تكبير شاشة الويندوز مع حماية الواجهات من التداخل، أو اختر مقياساً ثابتاً يناسب شاشتك',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: 'auto',
                          icon: Icon(Icons.desktop_windows_outlined),
                          label: Text('تلقائي'),
                        ),
                        ButtonSegment(value: '0.90', label: Text('90%')),
                        ButtonSegment(value: '1.00', label: Text('100%')),
                        ButtonSegment(value: '1.10', label: Text('110%')),
                        ButtonSegment(value: '1.20', label: Text('120%')),
                      ],
                      selected: {_uiFontScale},
                      onSelectionChanged: (s) => _applyFontScale(s.first),
                    ),
                  ],
                ),
              ),
              const Divider(height: 24),
              SwitchListTile(
                value: _arabicDigits,
                onChanged: (v) => setState(() => _arabicDigits = v),
                title: const Text('استخدام الأرقام الهندية (١٢٣)'),
                subtitle: Text(
                  _arabicDigits ? 'مثال: ١٬٢٥٠٫٥٠ ج.م' : 'مثال: 1,250.50 ج.م',
                ),
              ),
              SwitchListTile(
                value: _autoBackup,
                onChanged: (v) => setState(() => _autoBackup = v),
                title: const Text('نسخة احتياطية تلقائية يومية'),
                subtitle: const Text(
                  'تُحفظ عند أول تشغيل في اليوم مع الاحتفاظ بآخر 7 نسخ',
                ),
              ),
              SwitchListTile(
                value: _opBackup,
                onChanged: (v) => setState(() => _opBackup = v),
                title: const Text('نسخة احتياطية بعد كل عملية'),
                subtitle: const Text(
                  'تُنسخ قاعدة البيانات تلقائياً بعد كل بيع أو تعديل '
                  '(خلال ثوانٍ من آخر عملية) مع الاحتفاظ بآخر 30 نسخة',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'الشريط المتحرك للتواصل والدعم الفني',
          icon: Icons.campaign_outlined,
          subtitle:
              'شريط متحرك يظهر في أعلى شاشة البرنامج ببياناتك ورقم التواصل للتراخيص والدعم الفني',
          child: Column(
            children: [
              SwitchListTile(
                value: _marqueeEnabled,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => _marqueeEnabled = v),
                title: const Text('تفعيل الشريط المتحرك في أعلى الشاشة'),
                subtitle: const Text(
                  'يعرض اسمك ورقم التواصل أعلى البرنامج بشكل مستمر وأنيق',
                ),
              ),
              if (_marqueeEnabled) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _marqueeText,
                  decoration: const InputDecoration(
                    labelText: 'نص الشريط المتحرك *',
                    hintText:
                        'مثال: للدعم الفني وتراخيص النظام | م/ فلان — 010xxxxxxxx',
                    prefixIcon: Icon(Icons.title_rounded),
                    helperText:
                        'يمكنك كتابة اسمك، صفتك، ورسالة الترحيب أو الدعم الفني',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _marqueePhone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'رقم الهاتف / الواتساب للتواصل السريع',
                    hintText: '01000000000',
                    prefixIcon: Icon(Icons.phone_in_talk_outlined),
                    helperText:
                        'يظهر في زر النسخ السريع على جانب الشريط المتحرك',
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'التحديثات التلقائية',
          icon: Icons.system_update_alt_outlined,
          subtitle:
              'تنزيل وتثبيت تحديثات النظام تلقائياً من الإنترنت أو من مجلد '
              'مشترك/USB — دون أي تثبيت يدوي',
          child: Column(
            children: [
              SwitchListTile(
                value: _autoCheckUpdates,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => _autoCheckUpdates = v),
                title: const Text('التحقق التلقائي من التحديثات'),
                subtitle: const Text(
                  'فحص هادئ عند فتح البرنامج وكل 6 ساعات أثناء عمله',
                ),
              ),
              SwitchListTile(
                value: _autoInstallUpdates,
                contentPadding: EdgeInsets.zero,
                onChanged: _autoCheckUpdates
                    ? (v) => setState(() => _autoInstallUpdates = v)
                    : null,
                title: const Text('تنزيل التحديث تلقائياً وتثبيته عند الإغلاق'),
                subtitle: const Text(
                  'ينزل التحديث في الخلفية بمجرد صدوره، ثم يُثبَّت تلقائياً '
                  'عند إغلاق البرنامج — مع إمكانية التثبيت الفوري من الإشعار',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _updateUrl,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'مصدر التحديثات (رابط إنترنت أو مجلد) — اختياري',
                  hintText: r'\\SERVER\Updates  أو  E:\Application',
                  helperText:
                      'اتركه فارغاً للفحص التلقائي في مجلد "updates" داخل '
                      'بيانات البرنامج وفي أقراص USB المتصلة',
                  prefixIcon: const Icon(Icons.folder_shared_outlined),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.folder_open_outlined, size: 18),
                        tooltip: 'اختيار مجلد التحديثات',
                        onPressed: _pickUpdateFolder,
                      ),
                      if (_updateUrl.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _updateUrl.clear();
                            setState(() {});
                          },
                          tooltip: 'استعادة الافتراضي',
                        ),
                    ],
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ الإعدادات'),
          ),
        ),
      ],
    );
  }
}
