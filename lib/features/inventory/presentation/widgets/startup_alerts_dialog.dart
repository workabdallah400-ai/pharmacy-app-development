import 'package:flutter/material.dart';

import '../../../../core/database/database_helper.dart' show InventoryFilter;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/startup_alerts.dart';

/// حوار تنبيهات بدء التشغيل.
///
/// يُرجع فلتر المخزون الذي اختار المستخدم فتحه (أو null عند الإغلاق).
Future<InventoryFilter?> showStartupAlertsDialog(
  BuildContext context, {
  required StartupAlerts alerts,
  required int nearExpiryDays,
  bool canOpenInventory = true,
}) {
  return showDialog<InventoryFilter>(
    context: context,
    builder: (_) => _StartupAlertsDialog(
      alerts: alerts,
      nearExpiryDays: nearExpiryDays,
      canOpenInventory: canOpenInventory,
    ),
  );
}

class _StartupAlertsDialog extends StatelessWidget {
  const _StartupAlertsDialog({
    required this.alerts,
    required this.nearExpiryDays,
    required this.canOpenInventory,
  });

  final StartupAlerts alerts;
  final int nearExpiryDays;
  final bool canOpenInventory;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      title: Row(
        children: [
          const Icon(
            Icons.notifications_active_outlined,
            color: AppColors.warning,
          ),
          const SizedBox(width: 10),
          const Text('تنبيهات بدء التشغيل'),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              '${Fmt.number(alerts.total)} ملاحظة تحتاج انتباهك',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 840,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Summary(alerts: alerts, nearExpiryDays: nearExpiryDays),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                children: [
                  if (alerts.expired.isNotEmpty)
                    _BatchSection(
                      title: 'منتهية الصلاحية',
                      icon: Icons.dangerous_outlined,
                      color: AppColors.danger,
                      batches: alerts.expired,
                      emptyText: '',
                    ),
                  if (alerts.nearExpiry.isNotEmpty)
                    _BatchSection(
                      title:
                          'قاربت على الانتهاء (خلال '
                          '${Fmt.number(nearExpiryDays)} يوم)',
                      icon: Icons.hourglass_bottom,
                      color: AppColors.warning,
                      batches: alerts.nearExpiry,
                      emptyText: '',
                    ),
                  if (alerts.lowStock.isNotEmpty)
                    _LowStockSection(items: alerts.lowStock),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('لاحقًا'),
        ),
        if (canOpenInventory)
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(
              alerts.expired.isNotEmpty
                  ? InventoryFilter.expired
                  : alerts.nearExpiry.isNotEmpty
                  ? InventoryFilter.nearExpiry
                  : InventoryFilter.lowStock,
            ),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('فتح المخزون'),
          )
        else
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('تم'),
          ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.alerts, required this.nearExpiryDays});
  final StartupAlerts alerts;
  final int nearExpiryDays;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        _Chip(
          color: AppColors.danger,
          icon: Icons.event_busy,
          text:
              'منتهية: ${Fmt.number(alerts.expired.length)}'
              '${alerts.expired.isEmpty ? '' : ' — ${Fmt.egp(alerts.expiredValuePiasters)}'}',
        ),
        _Chip(
          color: AppColors.warning,
          icon: Icons.hourglass_bottom,
          text:
              'قاربت: ${Fmt.number(alerts.nearExpiry.length)}'
              '${alerts.nearExpiry.isEmpty ? '' : ' — ${Fmt.egp(alerts.nearExpiryValuePiasters)}'}',
        ),
        _Chip(
          color: AppColors.info,
          icon: Icons.trending_down,
          text: 'رصيد منخفض: ${Fmt.number(alerts.lowStock.length)}',
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.color, required this.icon, required this.text});
  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 7),
          Text(
            text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _BatchSection extends StatelessWidget {
  const _BatchSection({
    required this.title,
    required this.icon,
    required this.color,
    required this.batches,
    required this.emptyText,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<ExpiringBatch> batches;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (batches.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: '$title (${Fmt.number(batches.length)})',
          icon: icon,
          color: color,
        ),
        for (final b in batches) _BatchRow(batch: b, color: color),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _BatchRow extends StatelessWidget {
  const _BatchRow({required this.batch, required this.color});
  final ExpiringBatch batch;
  final Color color;

  String get _daysLabel {
    final d = batch.daysLeft;
    if (d < 0) return 'منتهية منذ ${Fmt.number(-d)} يوم';
    if (d == 0) return 'تنتهي اليوم';
    return 'متبقي ${Fmt.number(d)} يوم';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              batch.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(
            width: 110,
            child: Text(
              batch.batchNumber,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              Fmt.expiry(batch.expiryDate),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 150,
            child: Text(
              _daysLabel,
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          SizedBox(
            width: 90,
            child: Text(
              '${Fmt.number(batch.quantity)} ${batch.unitName}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
          SizedBox(
            width: 100,
            child: Text(
              Fmt.egp(batch.valuePiasters),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockSection extends StatelessWidget {
  const _LowStockSection({required this.items});
  final List<LowStockItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title:
              'رصيد منخفض / عند حد إعادة الطلب (${Fmt.number(items.length)})',
          icon: Icons.trending_down,
          color: AppColors.info,
        ),
        for (final p in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.borderSoft)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(
                  width: 130,
                  child: Text(
                    'الرصيد: ${_qty(p.sellableQuantity, p.perUnit, p.unitName, p.subUnitName)}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                SizedBox(
                  width: 130,
                  child: Text(
                    'حد الطلب: ${_qty(p.reorderLevel, p.perUnit, p.unitName, p.subUnitName)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: Text(
                    p.nearestExpiry == null
                        ? '—'
                        : Fmt.expiry(p.nearestExpiry!),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

String _qty(int units, int perUnit, String unitName, String? subUnitName) {
  if (perUnit <= 1 || subUnitName == null) {
    return '${Fmt.number(units)} $unitName';
  }
  final whole = units ~/ perUnit;
  final rest = units % perUnit;
  if (rest == 0) return '${Fmt.number(whole)} $unitName';
  if (whole == 0) return '${Fmt.number(rest)} $subUnitName';
  return '${Fmt.number(whole)} $unitName + ${Fmt.number(rest)} $subUnitName';
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.color,
  });
  final String title;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
