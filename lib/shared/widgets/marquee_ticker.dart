import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/url_launcher_utils.dart';
import 'app_snackbar.dart';

/// شريط متحرك (Marquee Ticker) في أعلى البرنامج يعرض اسم المطور ورقم التواصل للدعم الفني.
/// - حركة تمرير ناعمة ومستمرة
/// - يتوقف تلقائياً عند تمرير مؤشر الماوس فوقه لقراءة الرقم بسهولة
/// - نسخ سريع لرقم الهاتف بضغطة زر واحدة
/// - يمكن تفعيله/تعطيله وتعديل نصه من شاشة الإعدادات
class ContactMarqueeBar extends ConsumerWidget {
  const ContactMarqueeBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.value ?? const <String, String>{};

    final enabled = (settings['contact_marquee_enabled'] ?? '1') == '1';
    final text = (settings['contact_marquee_text']?.trim().isNotEmpty ?? false)
        ? settings['contact_marquee_text']!
        : 'للدعم الفني وتطوير وتراخيص النظام | م/ عبد الله جميل — هاتف / واتساب: 01201395243';
    final phone =
        (settings['contact_marquee_phone']?.trim().isNotEmpty ?? false)
        ? settings['contact_marquee_phone']!
        : '01201395243';

    if (!enabled || text.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final isLight = AppColors.isLight;
    final bgColor = isLight
        ? const Color(0xFFF0FDF4)
        : const Color(0xFF064E3B).withValues(alpha: 0.35);
    final borderColor = isLight
        ? const Color(0xFFBBF7D0)
        : const Color(0xFF047857).withValues(alpha: 0.50);

    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(bottom: BorderSide(color: borderColor, width: 1)),
      ),
      child: Row(
        children: [
          // ---------------- الشارة الثابتة (اليمين) ----------------
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.support_agent, size: 14, color: AppColors.onPrimary),
                const SizedBox(width: 4),
                Text(
                  'الدعم والتطوير',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // ---------------- النص المتحرك (الوسط) ----------------
          Expanded(
            child: _MarqueeScrollArea(
              text: text,
              onTap: phone.isNotEmpty ? () => _copyPhone(context, phone) : null,
            ),
          ),

          // ---------------- أزرار التواصل المباشر والنسخ (اليسار) ----------------
          if (phone.trim().isNotEmpty) ...[
            const SizedBox(width: 8),
            // زر محادثة واتساب المباشرة
            Tooltip(
              message: 'فتح محادثة واتساب مباشرة مع المطور',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () async {
                    await UrlLauncherUtils.openWhatsApp(
                      phone: phone,
                      message:
                          'السلام عليكم م/ عبد الله جميل، أتواصل معك بخصوص برنامج صيدليتي.',
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF25D366),
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF25D366).withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'واتساب',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            // زر النسخ السريع لرقم الهاتف
            Tooltip(
              message: 'انقر لنسخ رقم التواصل',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _copyPhone(context, phone),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.borderSoft),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          size: 12,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          phone,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _copyPhone(BuildContext context, String phone) {
    Clipboard.setData(ClipboardData(text: phone));
    showAppSnack(
      context,
      'تم نسخ رقم التواصل: $phone',
      kind: SnackKind.success,
    );
  }
}

class _MarqueeScrollArea extends StatefulWidget {
  const _MarqueeScrollArea({required this.text, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  State<_MarqueeScrollArea> createState() => _MarqueeScrollAreaState();
}

class _MarqueeScrollAreaState extends State<_MarqueeScrollArea>
    with SingleTickerProviderStateMixin {
  late final ScrollController _controller = ScrollController();
  late final AnimationController _animController;
  final GlobalKey _measureKey = GlobalKey();

  double _singleWidth = 0;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..addListener(_tick);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _calculateWidth();
      if (mounted) _startAnimation();
    });
  }

  @override
  void didUpdateWidget(covariant _MarqueeScrollArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _calculateWidth();
        _startAnimation();
      });
    }
  }

  void _calculateWidth() {
    final renderBox =
        _measureKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null && renderBox.hasSize) {
      setState(() {
        _singleWidth = renderBox.size.width;
      });
    }
  }

  void _startAnimation() {
    if (_singleWidth <= 0) return;
    // سرعة 45 بكسل في الثانية
    final durationSeconds = (_singleWidth / 45.0).clamp(10.0, 60.0);
    _animController.duration = Duration(
      milliseconds: (durationSeconds * 1000).round(),
    );
    _animController.repeat();
  }

  void _tick() {
    if (!mounted || _isHovered || _singleWidth <= 0) return;
    if (_controller.hasClients) {
      final newOffset = _animController.value * _singleWidth;
      _controller.jumpTo(newOffset);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );

    return MouseRegion(
      onEnter: (_) {
        setState(() => _isHovered = true);
        _animController.stop(canceled: false);
      },
      onExit: (_) {
        setState(() => _isHovered = false);
        if (_singleWidth > 0) _animController.repeat();
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: ClipRect(
          child: Stack(
            children: [
              // ودجت قياس عرض القطعة الواحدة في الخلفية
              Opacity(
                opacity: 0,
                child: Row(
                  key: _measureKey,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.text, style: textStyle),
                    const SizedBox(width: 48),
                    _Separator(),
                    const SizedBox(width: 48),
                  ],
                ),
              ),

              // شريط العرض المتحرك
              SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < 6; i++) ...[
                      Text(widget.text, style: textStyle),
                      const SizedBox(width: 48),
                      _Separator(),
                      const SizedBox(width: 48),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
    );
  }
}
