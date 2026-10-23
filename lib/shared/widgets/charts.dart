import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';

/// رسوم بيانية خفيفة مبنية من ويدجتس Flutter مباشرة (بدون حزم خارجية)
/// وتحترم اتجاه RTL تلقائياً: أول عنصر في البيانات يظهر على اليمين.

/// اختصار المبالغ للمحور: 1250000 قرش ← "12.5 ألف"
String compactMoney(double piasters) {
  final pounds = piasters / 100;
  final String text;
  if (pounds.abs() >= 1000000) {
    text = '${(pounds / 1000000).toStringAsFixed(1)} مليون';
  } else if (pounds.abs() >= 1000) {
    text = '${(pounds / 1000).toStringAsFixed(1)} ألف';
  } else {
    text = pounds.toStringAsFixed(0);
  }
  return Fmt.digits(text.replaceAll('.0 ', ' '));
}

class BarDatum {
  const BarDatum({
    required this.label,
    required this.value,
    this.secondary,
    this.tooltip,
  });
  final String label;
  final double value;

  /// عمود ثانوي بجوار الأساسي (مثل المرتجعات)
  final double? secondary;
  final String? tooltip;
}

/// رسم أعمدة مع خطوط شبكة وقيم على المحور وتلميح عند المرور
class SimpleBarChart extends StatelessWidget {
  const SimpleBarChart({
    super.key,
    required this.data,
    this.height = 220,
    this.color = AppColors.primary,
    this.secondaryColor = AppColors.danger,
    this.axisFormatter = compactMoney,
    this.maxLabels = 12,
    this.emptyText = 'لا توجد بيانات في هذه الفترة',
    this.highlightIndex,
  });

  final List<BarDatum> data;
  final double height;
  final Color color;
  final Color secondaryColor;
  final String Function(double) axisFormatter;
  final int maxLabels;
  final String emptyText;
  final int? highlightIndex;

  static const double _axisWidth = 58;
  static const double _labelsHeight = 22;

  @override
  Widget build(BuildContext context) {
    final maxValue = data.fold<double>(
      0,
      (m, d) => math.max(m, math.max(d.value, d.secondary ?? 0)),
    );
    if (data.isEmpty || maxValue <= 0) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            emptyText,
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ),
      );
    }
    final step = math.max(1, (data.length / maxLabels).ceil());
    final hasSecondary = data.any((d) => (d.secondary ?? 0) > 0);

    return SizedBox(
      height: height,
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final h = c.maxHeight;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final f in const [0.0, 0.25, 0.5, 0.75, 1.0])
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        top: (1 - f) * h - 8,
                        height: 16,
                        child: Row(
                          children: [
                            SizedBox(
                              width: _axisWidth,
                              child: Text(
                                axisFormatter(maxValue * f),
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                            const Expanded(
                              child: Divider(
                                height: 1,
                                color: AppColors.borderSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    PositionedDirectional(
                      start: _axisWidth,
                      end: 0,
                      top: 0,
                      bottom: 0,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < data.length; i++)
                            Expanded(
                              child: _bar(
                                data[i],
                                h,
                                maxValue,
                                hasSecondary,
                                i == highlightIndex,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          SizedBox(
            height: _labelsHeight,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: _axisWidth),
              child: Row(
                children: [
                  for (var i = 0; i < data.length; i++)
                    Expanded(
                      child: i % step == 0
                          ? Text(
                              data[i].label,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textSecondary,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(
    BarDatum d,
    double h,
    double maxValue,
    bool hasSecondary,
    bool highlight,
  ) {
    double barHeight(double v) => v <= 0 ? 0 : math.max(2, v / maxValue * h);
    return Tooltip(
      message: d.tooltip ?? d.label,
      waitDuration: const Duration(milliseconds: 150),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: SizedBox(
          height: h,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: _rect(
                  barHeight(d.value),
                  highlight ? AppColors.secondary : color,
                ),
              ),
              if (hasSecondary) ...[
                const SizedBox(width: 1),
                Flexible(
                  child: _rect(
                    barHeight(d.secondary ?? 0),
                    secondaryColor.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _rect(double height, Color c) => Container(
    height: height,
    constraints: const BoxConstraints(maxWidth: 28),
    decoration: BoxDecoration(
      color: c,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
    ),
  );
}

// =============================================================================

class DonutSegment {
  const DonutSegment({
    required this.value,
    required this.color,
    required this.label,
  });
  final double value;
  final Color color;
  final String label;
}

/// رسم دائري مجوف مع محتوى في المنتصف
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.segments,
    this.size = 160,
    this.thickness = 22,
    this.center,
  });

  final List<DonutSegment> segments;
  final double size;
  final double thickness;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DonutPainter(segments, thickness),
        child: Center(child: center),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments, this.thickness);
  final List<DonutSegment> segments;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final arcRect = (Offset.zero & size).deflate(thickness / 2);
    Paint stroke(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = c;

    canvas.drawArc(
      arcRect,
      0,
      math.pi * 2,
      false,
      stroke(AppColors.surfaceAlt),
    );
    final total = segments.fold<double>(0, (s, e) => s + math.max(0, e.value));
    if (total <= 0) return;

    final visible = segments.where((s) => s.value > 0).length;
    final gap = visible > 1 ? 0.03 : 0.0;
    var start = -math.pi / 2;
    for (final s in segments) {
      if (s.value <= 0) continue;
      final sweep = s.value / total * math.pi * 2;
      canvas.drawArc(
        arcRect,
        start + gap / 2,
        math.max(0.001, sweep - gap),
        false,
        stroke(s.color),
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.segments != segments || old.thickness != thickness;
}

// =============================================================================

/// صف بشريط أفقي (أعلى التصنيفات، أسباب المرتجع ...)
class HBarRow extends StatelessWidget {
  const HBarRow({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    this.color = AppColors.primary,
    this.hint,
    this.leadingColor,
  });

  final String label;
  final String value;
  final double fraction;
  final Color color;
  final String? hint;
  final Color? leadingColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leadingColor != null) ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: leadingColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (hint != null) ...[
                Text(
                  hint!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: fraction.isNaN ? 0 : fraction.clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              backgroundColor: AppColors.surfaceAlt,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// مفتاح ألوان صغير
class LegendDot extends StatelessWidget {
  const LegendDot({super.key, required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
    ],
  );
}
