import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../features/inventory/presentation/widgets/form_fields.dart'
    show confirmAction;
import '../features/pos/application/cart_notifier.dart';

import '../core/app_info.dart';
import '../core/providers/core_providers.dart';
import '../core/theme/app_colors.dart';
import '../core/updater/app_update_manifest.dart';
import '../core/updater/update_dialog.dart';
import '../core/updater/updater_providers.dart';
import '../core/utils/app_logger.dart';
import '../core/utils/formatters.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/inventory/application/inventory_providers.dart';
import '../features/inventory/domain/startup_alerts.dart';
import '../features/inventory/presentation/inventory_screen.dart';
import '../features/inventory/presentation/widgets/startup_alerts_dialog.dart';
import '../features/customers/presentation/customers_screen.dart';
import '../features/pos/presentation/pos_screen.dart';
import '../features/sales/presentation/sales_screen.dart';
import '../features/reports/presentation/reports_screen.dart';
import '../features/settings/application/settings_actions.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/shifts/application/shift_providers.dart';
import '../features/shifts/presentation/widgets/current_shift_view.dart';
import '../features/license/presentation/license_gate.dart';
import '../core/security/license_service.dart';
import '../core/security/hardware_id.dart';
import '../core/providers/license_provider.dart';
import '../core/utils/url_launcher_utils.dart';
import '../features/users/application/users_providers.dart';
import '../features/users/domain/user_models.dart';
import '../features/users/presentation/login_gate.dart';
import '../shared/widgets/marquee_ticker.dart';
import 'navigation.dart';

/// الهيكل الرئيسي: قائمة جانبية (على اليمين بسبب RTL) + شريط علوي + المحتوى
///
/// مسؤوليات التكامل:
/// - عزل التركيز بين الأقسام (IndexedStack يُبقي الشاشات المخفية مركّبة)
/// - نسخة احتياطية تلقائية عند تغيّر اليوم (البرنامج يعمل طوال الليل)
/// - حماية الإغلاق: تأكيد إن كانت السلة غير فارغة + إغلاق القاعدة بأمان (دمج WAL)
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WindowListener {
  final FocusNode _shellFocus = FocusNode(debugLabel: 'app-shell');
  bool _closing = false;
  bool _alertsChecked = false;
  bool _isRevokedDialogShowing = false;
  bool _isUpdateDialogShowing = false;
  Timer? _updateTimer;
  Timer? _revocationTimer;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    // إعادة فحص التحديثات دورياً كل دقيقتين أثناء بقاء البرنامج مفتوحاً
    // ليظهر التحديث فور نزوله أونلاين دون الحاجة لإغلاق البرنامج وإعادة فتحه
    _updateTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => _checkAutoUpdates(),
    );
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) _checkAutoUpdates();
    });

    // فحص دوري لإلغاء التراخيص كل دقيقة وفي بداية التشغيل
    _revocationTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _checkOnlineRevocation(),
    );
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) _checkOnlineRevocation();
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _revocationTimer?.cancel();
    windowManager.removeListener(this);
    _shellFocus.dispose();
    super.dispose();
  }

  /// يعرض تنبيهات المخزون مرة واحدة بعد جاهزية القاعدة والدخول.
  Future<void> _showStartupAlerts() async {
    if (!mounted) return;
    try {
      final db = ref.read(databaseHelperProvider);
      final settings = await db.getSettings();
      if (settings['startup_alerts'] != '1') return;
      final nearDays = int.tryParse(settings['near_expiry_days'] ?? '') ?? 90;
      final raw = await db.getStartupAlerts(nearExpiryDays: nearDays);
      final alerts = StartupAlerts.fromMap(raw);
      if (alerts.isEmpty || !mounted) return;

      final canInventory = AppSection.inventory.visibleFor(
        ref.read(authProvider).user,
      );
      final filter = await showStartupAlertsDialog(
        context,
        alerts: alerts,
        nearExpiryDays: nearDays,
        canOpenInventory: canInventory,
      );
      if (filter == null || !mounted) return;
      ref.read(inventoryQueryProvider.notifier).setFilter(filter);
      ref.read(navigationProvider.notifier).go(AppSection.inventory);
    } catch (e) {
      // التنبيهات مساعدة — لا تمنع فتح البرنامج عند أي خطأ
      debugPrint('⚠️ تعذّر عرض تنبيهات بدء التشغيل: $e');
    }
  }

  /// فحص التحديثات تلقائياً عند فتح البرنامج وفي الخلفية.
  ///
  /// عند وجود تحديث جديد: تُعرض نافذة التحديث مباشرة للعميل، ليضغط «تحديث»
  /// فيتم التنزيل وإغلاق البرنامج وإعادة فتحه تلقائياً بالإصدار الجديد.
  Future<void> _checkAutoUpdates() async {
    if (!mounted) return;
    try {
      final auth = ref.read(authProvider);
      if (!auth.signedIn) return;

      final db = ref.read(databaseHelperProvider);
      final settings = await db.getSettings();
      if (settings['auto_check_updates'] == '0') return;

      final notifier = ref.read(updaterProvider.notifier);

      // استعادة أي تحديث نُزّل سابقاً ولم يُثبَّت بعد
      final pendingManifest = await notifier.restorePendingUpdate();

      // فحص التحديثات (بدون تنزيل صامت في الخلفية)
      final result = await notifier.checkForUpdates(
        userInitiated: false,
        autoDownload: false,
      );

      if (!mounted || _isUpdateDialogShowing) return;

      if (result.isAvailable &&
          result.manifest != null &&
          !_isUpdateDialogShowing) {
        _isUpdateDialogShowing = true;
        try {
          await showUpdateDialog(context, manifest: result.manifest);
        } finally {
          _isUpdateDialogShowing = false;
        }
      } else if (ref.read(updaterProvider).isReadyToInstall &&
          pendingManifest != null &&
          !_isUpdateDialogShowing) {
        _isUpdateDialogShowing = true;
        try {
          await showUpdateDialog(context, manifest: pendingManifest);
        } finally {
          _isUpdateDialogShowing = false;
        }
      }
    } catch (e) {
      debugPrint('⚠️ فحص التحديثات التلقائي: $e');
    }
  }

  /// فحص سحابي دوري للتحقق مما إذا كان هذا الجهاز تم إدراجه في قائمة الإلغاء أونلاين.
  /// إذا أُلغي الترخيص: يتم مسحه فوراً وقفل البرنامج وإغلاقه مع إتاحة زر واتساب للتواصل.
  Future<void> _checkOnlineRevocation() async {
    if (!mounted || _isRevokedDialogShowing) return;
    try {
      final db = await ref.read(databaseHelperProvider).database;
      final isRevoked = await LicenseService.instance.checkRemoteRevocation(
        db: db,
      );
      if (isRevoked && mounted && !_isRevokedDialogShowing) {
        _isRevokedDialogShowing = true;
        ref.read(licenseProvider.notifier).refresh();
        _showRevocationAndExitDialog();
      }
    } catch (e) {
      debugPrint('⚠️ فحص الإلغاء الأونلاين: $e');
    }
  }

  void _showRevocationAndExitDialog() {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.block_rounded,
                    color: AppColors.danger,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'تم إلغاء ترخيص هذا الجهاز!',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تم إيقاف وإلغاء ترخيص البرنامج لهذا الجهاز من قبل إدارة النظام (م/ عبد الله جميل).\n\n'
                  'لحماية البيانات ومنع الاستخدام، سيتم إغلاق البرنامج الآن. يرجى التواصل مع المطور لإعادة التفعيل.',
                  style: TextStyle(fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.phone_android_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'م/ عبد الله جميل:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SelectableText(
                        '01201395243',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final primaryId = await HardwareId.getPrimaryId();
                  final msg = UrlLauncherUtils.buildActivationRequestMessage(
                    machineId: primaryId,
                  );
                  await UrlLauncherUtils.openWhatsApp(
                    phone: UrlLauncherUtils.defaultDeveloperPhone,
                    message: msg,
                  );
                },
                icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                label: const Text('تواصل عبر واتساب'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  exit(0);
                },
                icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                label: const Text('إغلاق البرنامج الآن'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// إشعار غير معطِّل: «تم تنزيل التحديث — سيُثبَّت عند الإغلاق».
  void _showUpdateReadySnack(AppUpdateManifest manifest) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          width: 680,
          duration: const Duration(seconds: 15),
          backgroundColor: AppColors.surfaceAlt,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppColors.success.withValues(alpha: 0.5)),
          ),
          content: Row(
            children: [
              Icon(Icons.download_done_rounded, color: AppColors.success),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'تم تنزيل تحديث ${AppInfo.name} '
                  'v${Fmt.digits(manifest.version)} بنجاح — '
                  'سيُثبَّت تلقائياً عند إغلاق البرنامج.',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'تثبيت الآن',
            textColor: AppColors.success,
            onPressed: () => ref
                .read(updaterProvider.notifier)
                .installAndRestart(silent: true),
          ),
        ),
      );
  }

  /// زر الإغلاق (X) — مفعّل بـ setPreventClose(true) في main.dart
  @override
  Future<void> onWindowClose() async {
    if (_closing) return;
    AppLogger.info('بدء إغلاق البرنامج');
    final cart = ref.read(cartProvider);
    if (!cart.isEmpty && mounted) {
      final ok = await confirmAction(
        context,
        title: 'إغلاق البرنامج',
        message:
            'توجد فاتورة مفتوحة في الكاشير بها ${cart.linesCount} صنف لم يتم حفظها.\n'
            'هل تريد الإغلاق وفقدان هذه الفاتورة؟',
        confirmLabel: 'إغلاق على أي حال',
        danger: true,
      );
      if (!ok) return;
    }
    _closing = true;

    // تجهيز الإغلاق (تثبيت تحديث جاهز + إغلاق آمن للقاعدة) بمهلة قصوى،
    // حتى لا يعلق البرنامج مفتوحاً أبداً ويمنع تحديث ملفاته.
    try {
      await _prepareForExit().timeout(const Duration(seconds: 10));
    } catch (e, st) {
      debugPrint('EXIT-TIMEOUT $e');
      AppLogger.error('تعذر تجهيز الإغلاق الآمن', e, st);
    }

    debugPrint('EXIT-5 destroying window ${DateTime.now().toIso8601String()}');
    try {
      await windowManager.destroy();
    } catch (e, st) {
      debugPrint('EXIT-ERR-WIN $e');
      AppLogger.error('تعذر إغلاق النافذة', e, st);
    }

    // النافذة أُغلقت وقاعدة البيانات أُغلقت بالفعل؛ إنهاء فوري حتى لا تبقى
    // العملية معلّقة وتمنع المثبّت من استبدال الملفات.
    debugPrint('EXIT-6 hard exit ${DateTime.now().toIso8601String()}');
    exit(0);
  }

  Future<void> _prepareForExit() async {
    // تثبيت أي تحديث جاهز بعد خروج البرنامج (بدون إعادة فتحه الآن).
    try {
      debugPrint('EXIT-1 installer check');
      final scheduled = await ref
          .read(updaterProvider.notifier)
          .installPendingOnExit();
      debugPrint('EXIT-2 scheduled=$scheduled');
      if (scheduled) AppLogger.info('تم جدولة تثبيت التحديث بعد الإغلاق');
    } catch (e, st) {
      debugPrint('EXIT-ERR $e');
      AppLogger.error('تعذر جدولة تثبيت التحديث عند الإغلاق', e, st);
    }

    try {
      debugPrint('EXIT-3 closing db');
      AppLogger.info('إغلاق قاعدة البيانات');
      await ref.read(databaseHelperProvider).close();
      debugPrint('EXIT-4 db closed');
      AppLogger.info('تم إغلاق قاعدة البيانات');
    } catch (e, st) {
      debugPrint('EXIT-ERR-DB $e');
      AppLogger.error('تعذر إغلاق قاعدة البيانات', e, st);
    }
  }

  /// بعد التنقل: إن لم يستلم أي حقل في الشاشة الجديدة التركيز،
  /// نعيده لجذر التطبيق حتى تعمل اختصارات F1–F5 دائماً.
  void _restoreFocusIfLost() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focused = FocusManager.instance.primaryFocus;
      if (focused == null || focused is FocusScopeNode) {
        _shellFocus.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final requested = ref.watch(navigationProvider);
    final auth = ref.watch(authProvider);
    final dbState = ref.watch(databaseProvider);

    // الأقسام المسموحة حسب دور المستخدم الحالي (الوضع المفتوح = الكل)
    final visibleSections = [
      for (final s in AppSection.values)
        if (s.visibleFor(auth.user)) s,
    ];
    final section = requested.visibleFor(auth.user)
        ? requested
        : (visibleSections.isEmpty ? AppSection.pos : visibleSections.first);

    ref.listen<AppSection>(navigationProvider, (_, _) => _restoreFocusIfLost());

    // عند تغيّر المستخدم: المدير يبدأ من لوحة المدير، والموظف من نقطة البيع.
    ref.listen<AuthState>(authProvider, (prev, next) {
      final current = ref.read(navigationProvider);
      final nextId = next.user?.id;
      final justSignedIn = nextId != null && prev?.user?.id != nextId;
      if (justSignedIn) {
        final landing = next.can(AppPermission.dashboard)
            ? AppSection.dashboard
            : AppSection.pos;
        if (landing.visibleFor(next.user)) {
          ref.read(navigationProvider.notifier).go(landing);
          return;
        }
      }
      if (!current.visibleFor(next.user)) {
        final fallback = AppSection.values.firstWhere(
          (s) => s.visibleFor(next.user),
          orElse: () => AppSection.pos,
        );
        ref.read(navigationProvider.notifier).go(fallback);
      }
    });

    // منتصف الليل أثناء التشغيل ← النسخة الاحتياطية اليومية
    ref.listen<String>(currentDayProvider, (prev, next) {
      if (prev != null && prev != next) {
        ref.read(databaseHelperProvider).autoBackupIfDue();
      }
    });

    // إشعار هادئ عند اكتمال تنزيل تحديث في الخلفية.
    ref.listen<UpdaterState>(updaterProvider, (prev, next) {
      final justReady =
          next.step == UpdateStep.readyToInstall &&
          prev?.step != UpdateStep.readyToInstall;
      if (!justReady || !next.automatic) return;
      final manifest = next.manifest;
      if (manifest == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showUpdateReadySnack(manifest);
      });
    });

    // تنبيهات المخزون: مرة واحدة بعد جاهزية القاعدة وتجاوز بوابة الدخول
    final readyForAlerts =
        !auth.loading &&
        auth.error == null &&
        dbState.hasValue &&
        auth.signedIn;
    if (readyForAlerts && !_alertsChecked) {
      _alertsChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showStartupAlerts();
        _checkAutoUpdates();
      });
    }

    return LicenseGate(
      child: LoginGate(
        child: CallbackShortcuts(
          // اختصارات لوحة المفاتيح F1..F6 للتنقل السريع (المسموح فقط)
          bindings: <ShortcutActivator, VoidCallback>{
            for (final s in visibleSections)
              SingleActivator(s.shortcut): () =>
                  ref.read(navigationProvider.notifier).go(s),
          },
          child: Focus(
            focusNode: _shellFocus,
            autofocus: true,
            child: Scaffold(
              body: Column(
                children: [
                  const ContactMarqueeBar(),
                  Expanded(
                    child: Row(
                      children: [
                        _SideNavigation(
                          sections: visibleSections,
                          selected: section,
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: Column(
                            children: [
                              _TopBar(section: section),
                              const Divider(height: 1),
                              Expanded(
                                child: dbState.when(
                                  loading: () => const Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircularProgressIndicator(),
                                        SizedBox(height: 16),
                                        Text('جارِ تهيئة قاعدة البيانات...'),
                                      ],
                                    ),
                                  ),
                                  error: (e, _) => Center(
                                    child: Text(
                                      'تعذر فتح قاعدة البيانات:\n$e',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: AppColors.danger),
                                    ),
                                  ),
                                  // IndexedStack يحافظ على حالة كل شاشة (مثل سلة الكاشير)
                                  // + _SectionHost يعزل التركيز ويوقف المؤقتات للشاشات المخفية
                                  data: (_) => IndexedStack(
                                    index: section.index,
                                    children: [
                                      for (final (s, screen) in const [
                                        (
                                          AppSection.dashboard,
                                          DashboardScreen(),
                                        ),
                                        (AppSection.pos, PosScreen()),
                                        (
                                          AppSection.inventory,
                                          InventoryScreen(),
                                        ),
                                        (AppSection.sales, SalesScreen()),
                                        (AppSection.reports, ReportsScreen()),
                                        (
                                          AppSection.customers,
                                          CustomersScreen(),
                                        ),
                                        (AppSection.settings, SettingsScreen()),
                                      ])
                                        _SectionHost(
                                          active: section == s,
                                          child: screen,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// غلاف شاشة داخل IndexedStack:
/// - ExcludeFocus: الشاشة المخفية لا تحتفظ بالتركيز ← الكتابة واختصارات Esc/F12
///   لا تذهب لحقل غير مرئي في قسم آخر
/// - TickerMode: إيقاف الرسوم المتحركة للمخفي (وفي Riverpod 3 يتوقف تحديث
///   المستمعين في الشاشات المخفية ثم يُستأنف عند الظهور)
class _SectionHost extends StatelessWidget {
  const _SectionHost({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeFocus(
      excluding: !active,
      child: TickerMode(enabled: active, child: child),
    );
  }
}

class _SideNavigation extends ConsumerWidget {
  const _SideNavigation({required this.sections, required this.selected});
  final List<AppSection> sections;
  final AppSection selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: 232,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showTrailing = constraints.maxHeight > 540;
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: NavigationRail(
                  extended: true,
                  minExtendedWidth: 232,
                  selectedIndex: sections.contains(selected)
                      ? sections.indexOf(selected)
                      : 0,
                  onDestinationSelected: (i) =>
                      ref.read(navigationProvider.notifier).go(sections[i]),
                  leading: const Padding(
                    padding: EdgeInsets.fromLTRB(16, 20, 16, 24),
                    child: _Brand(),
                  ),
                  trailing: showTrailing
                      ? Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Text(
                                'يعمل دون إنترنت • SQLite',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        )
                      : null,
                  destinations: [
                    for (final s in sections)
                      NavigationRailDestination(
                        icon: Icon(s.icon),
                        selectedIcon: Icon(s.selectedIcon),
                        label: Text(s.label),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary, AppColors.secondary],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.local_pharmacy, color: AppColors.onPrimary),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'صيدليتي',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              'إدارة ونقاط بيع',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      ],
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.section});
  final AppSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final summary = ref.watch(todaySummaryProvider).value;

    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      color: AppColors.background,
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.label,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                section.subtitle,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (summary != null) ...[
                      _Pill(
                        icon: Icons.payments_outlined,
                        color: AppColors.secondary,
                        text:
                            'مبيعات اليوم: ${Fmt.egp(summary.totalPiasters)}'
                            ' • ${Fmt.number(summary.invoices)} فاتورة',
                      ),
                      const SizedBox(width: 10),
                    ],
                    const _UpdatePill(),
                    const SizedBox(width: 10),
                    const _ShiftPill(),
                    const SizedBox(width: 10),
                    const _UserPill(),
                    const SizedBox(width: 10),
                    _Pill(
                      icon: Icons.schedule,
                      color: AppColors.primary,
                      text: '${Fmt.dayName(now)} — ${Fmt.time(now)}',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// شارة توفر تحديث جديد في الشريط العلوي — النقر يفتح تفاصيل التحديث والتثبيت
class _UpdatePill extends ConsumerWidget {
  const _UpdatePill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updater = ref.watch(updaterProvider);
    final manifest = updater.manifest;
    if (manifest == null || !updater.isAvailable) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: Tooltip(
        message: 'يتوفر تحديث جديد للنظام — انقر للتثبيت',
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => showUpdateDialog(context, manifest: manifest),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.system_update_alt_rounded,
                  size: 18,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 8),
                Text(
                  'تحديث متوفر: v${Fmt.digits(manifest.version)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.warning,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// حالة الوردية في الشريط العلوي — النقر يفتح شاشة الوردية الحالية
class _ShiftPill extends ConsumerWidget {
  const _ShiftPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shift = ref.watch(currentShiftProvider).value;
    return Tooltip(
      message: 'إدارة الوردية',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          if (ref.read(authProvider).can(AppPermission.settings)) {
            ref
                .read(settingsSectionProvider.notifier)
                .select(SettingsSection.shift);
            ref.read(navigationProvider.notifier).go(AppSection.settings);
          } else {
            // الموظف لا يرى شاشة الإعدادات — تُعرض الوردية في حوار مستقل.
            showDialog<void>(
              context: context,
              builder: (_) => const AlertDialog(
                title: Text('الوردية الحالية'),
                content: SizedBox(
                  width: 640,
                  height: 540,
                  child: CurrentShiftView(),
                ),
              ),
            );
          }
        },
        child: shift != null
            ? _Pill(
                icon: Icons.lock_open,
                color: AppColors.success,
                text: 'وردية ${shift.number} • ${shift.cashierName}',
              )
            : _Pill(
                icon: Icons.lock_outline,
                color: AppColors.warning,
                text: 'لا توجد وردية مفتوحة',
              ),
      ),
    );
  }
}

/// المستخدم الحالي + زر قفل الشاشة / الخروج.
class _UserPill extends ConsumerWidget {
  const _UserPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    if (user == null) {
      return _Pill(
        icon: Icons.shield_outlined,
        color: AppColors.textMuted,
        text: 'وضع مفتوح',
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Pill(
          icon: Icons.person_outline,
          color: AppColors.primary,
          text: '${user.name} • ${user.role.label}',
        ),
        IconButton(
          tooltip: 'تسجيل الخروج',
          onPressed: () => ref.read(authProvider.notifier).signOut(),
          icon: const Icon(Icons.logout, size: 20),
        ),
      ],
    );
  }
}
