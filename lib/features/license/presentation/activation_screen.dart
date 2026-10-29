import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/license_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/url_launcher_utils.dart';
import '../../../shared/widgets/app_snackbar.dart';

/// شاشة تفعيل ترخيص البرنامج على الجهاز (أول تشغيل أو بعد انتهاء المدة).
class ActivationScreen extends ConsumerStatefulWidget {
  const ActivationScreen({
    super.key,
    required this.machineId,
    this.isExpired = false,
    this.isClockManipulated = false,
    this.isRevoked = false,
    this.expiresAt,
  });

  final String machineId;
  final bool isExpired;
  final bool isClockManipulated;
  final bool isRevoked;
  final DateTime? expiresAt;

  @override
  ConsumerState<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends ConsumerState<ActivationScreen> {
  final _keyController = TextEditingController();
  bool _isActivating = false;
  String? _errorMessage;
  bool _copied = false;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  void _copyMachineId() {
    Clipboard.setData(ClipboardData(text: widget.machineId));
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('تم نسخ كود الجهاز إلى الحافظة بنجاح'),
        duration: const Duration(seconds: 2),
        backgroundColor: AppColors.primary,
      ),
    );
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _requestActivationViaWhatsApp() async {
    await Clipboard.setData(ClipboardData(text: widget.machineId));
    setState(() => _copied = true);

    final msg = UrlLauncherUtils.buildActivationRequestMessage(
      machineId: widget.machineId,
    );

    await UrlLauncherUtils.openWhatsApp(
      phone: UrlLauncherUtils.defaultDeveloperPhone,
      message: msg,
    );

    if (mounted) {
      showAppSnack(
        context,
        'تم نسخ كود الجهاز وفتح محادثة واتساب للتواصل مع م/ عبد الله جميل',
        kind: SnackKind.success,
      );
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null && mounted) {
      _keyController.text = data!.text!.trim();
      setState(() => _errorMessage = null);
    }
  }

  Future<void> _submitActivation() async {
    final rawKey = _keyController.text.trim();
    if (rawKey.isEmpty) {
      setState(() => _errorMessage = 'يرجى إدخال مفتاح التفعيل');
      return;
    }

    setState(() {
      _isActivating = true;
      _errorMessage = null;
    });

    final success = await ref.read(licenseProvider.notifier).activate(rawKey);

    if (!mounted) return;

    if (!success) {
      setState(() {
        _isActivating = false;
        _errorMessage =
            'كود التفعيل غير صالح لهذا الجهاز أو منتهي الصلاحية!\n'
            'تأكد من إدخال الكود بشكل دقيق، أو تواصل مع المطور لتجديد الترخيص.';
      });
    } else {
      setState(() => _isActivating = false);
    }
  }

  String _formatDate(DateTime d) {
    return '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // الشعار والاسم
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primary, AppColors.secondary],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    widget.isExpired || widget.isClockManipulated
                        ? Icons.timer_off_rounded
                        : Icons.verified_user_rounded,
                    size: 44,
                    color: AppColors.onPrimary,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'صيدليتي',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.isRevoked
                      ? 'تم إيقاف ترخيص البرنامج لهذا الجهاز'
                      : (widget.isExpired
                            ? 'انتهت فترة ترخيص البرنامج لهذا الجهاز'
                            : (widget.isClockManipulated
                                  ? 'تنبيه أمني في تاريخ ووقت النظام'
                                  : 'تفعيل ترخيص البرنامج لهذا الجهاز')),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color:
                        widget.isRevoked ||
                            widget.isExpired ||
                            widget.isClockManipulated
                        ? AppColors.danger
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),

                // بطاقة بيانات الجهاز والتفعيل
                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: AppColors.border),
                  ),
                  color: AppColors.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // تنبيه الحالة
                        if (widget.isRevoked) ...[
                          _buildAlertBanner(
                            icon: Icons.block_rounded,
                            color: AppColors.danger,
                            title:
                                'تم إيقاف أو إلغاء ترخيص هذا الجهاز من قبل المطور!',
                            message:
                                'قام المطور بإيقاف ترخيص هذا الجهاز. يرجى التواصل مع م/ عبد الله جميل (01201395243) لتسوية الحساب وإعادة تفعيل النظام.',
                          ),
                          const SizedBox(height: 20),
                        ] else if (widget.isClockManipulated) ...[
                          _buildAlertBanner(
                            icon: Icons.access_time_filled_rounded,
                            color: AppColors.danger,
                            title:
                                'تم اكتشاف تلاعب أو تقديم/تأخير في وقت الجهاز!',
                            message:
                                'يرجى ضبط الوقت والتاريخ الحاليين الصحيحين على هذا الجهاز، أو التواصل مع المطور.',
                          ),
                          const SizedBox(height: 20),
                        ] else if (widget.isExpired) ...[
                          _buildAlertBanner(
                            icon: Icons.event_busy_rounded,
                            color: AppColors.danger,
                            title: 'انتهت مدة اشتراك وترخيص هذا الجهاز!',
                            message: widget.expiresAt != null
                                ? 'انتهت صلاحية الاستخدام بتاريخ ${_formatDate(widget.expiresAt!)}. لتجديد الاشتراك، أرسل كود الجهاز للمطور للحصول على كود التجديد.'
                                : 'يرجى تجديد الترخيص مع المطور للمتابعة.',
                          ),
                          const SizedBox(height: 20),
                        ] else ...[
                          _buildAlertBanner(
                            icon: Icons.lock_outline_rounded,
                            color: AppColors.warning,
                            title:
                                'البرنامج يحتاج إلى تفعيل ليعمل على هذا الجهاز.',
                            message:
                                'أرسل كود الجهاز للمطور ليتم تفعيله بالمدة المتفق عليها.',
                          ),
                          const SizedBox(height: 20),
                        ],

                        // كود الجهاز (Machine ID)
                        Text(
                          'كود هذا الجهاز (Machine Code):',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  widget.machineId,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5,
                                    fontFamily: 'monospace',
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _copyMachineId,
                                icon: Icon(
                                  _copied ? Icons.check : Icons.copy_rounded,
                                  size: 16,
                                  color: _copied ? AppColors.success : null,
                                ),
                                label: Text(
                                  _copied ? 'تم النسخ' : 'نسخ الكود',
                                  style: TextStyle(
                                    color: _copied ? AppColors.success : null,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // زر طلب التفعيل عبر واتساب
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _requestActivationViaWhatsApp,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 2,
                            ),
                            icon: const Icon(
                              Icons.chat_bubble_rounded,
                              size: 20,
                            ),
                            label: const Text(
                              'طلب كود التفعيل عبر واتساب (م/ عبد الله جميل)',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '💡 سيتم نسخ كود الجهاز تلقائياً وفتح محادثة واتساب مع المطور لتفعيل النظام فوراً.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // حقل إدخال مفتاح التفعيل
                        const Text(
                          'مفتاح التفعيل (Activation Key):',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _keyController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.2,
                            fontFamily: 'monospace',
                          ),
                          decoration: InputDecoration(
                            hintText: 'XXXX-XXXX-XXXX-XXXX أو EXP-YYYYMMDD-...',
                            prefixIcon: const Icon(Icons.vpn_key_rounded),
                            suffixIcon: IconButton(
                              tooltip: 'لصق من الحافظة',
                              icon: const Icon(Icons.paste_rounded),
                              onPressed: _pasteFromClipboard,
                            ),
                          ),
                          onSubmitted: (_) => _submitActivation(),
                        ),

                        if (_errorMessage != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppColors.danger.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.danger,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: TextStyle(
                                      color: AppColors.danger,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 24),

                        // زر التفعيل
                        SizedBox(
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _isActivating ? null : _submitActivation,
                            icon: _isActivating
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.onPrimary,
                                    ),
                                  )
                                : const Icon(
                                    Icons.check_circle_outline_rounded,
                                  ),
                            label: Text(
                              _isActivating
                                  ? 'جارِ التفعيل...'
                                  : 'تفعيل البرنامج الآن',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // بطاقة الدعم الفني وتواصل المطور
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF25D366,
                          ).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.support_agent_rounded,
                          color: Color(0xFF25D366),
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'الدعم الفني وتراخيص النظام: ${UrlLauncherUtils.defaultDeveloperName}',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'هاتف / واتساب: ${UrlLauncherUtils.defaultDeveloperPhone} — تفعيل فوري ومتابعة مستمرة.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _requestActivationViaWhatsApp,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF25D366),
                          side: const BorderSide(color: Color(0xFF25D366)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const Text('مراسلة'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAlertBanner({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: TextStyle(fontSize: 12, color: color, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
