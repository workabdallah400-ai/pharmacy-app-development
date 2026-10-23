import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

enum SnackKind { info, success, warning, error }

/// رسالة سريعة موحّدة الشكل في كل التطبيق
void showAppSnack(
  BuildContext context,
  String message, {
  SnackKind kind = SnackKind.info,
  Duration duration = const Duration(milliseconds: 2600),
}) {
  final (IconData icon, Color color) = switch (kind) {
    SnackKind.info => (Icons.info_outline, AppColors.info),
    SnackKind.success => (Icons.check_circle_outline, AppColors.success),
    SnackKind.warning => (Icons.warning_amber_rounded, AppColors.warning),
    SnackKind.error => (Icons.error_outline, AppColors.danger),
  };

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        width: 560,
        duration: duration,
        backgroundColor: AppColors.surfaceAlt,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: color.withValues(alpha: 0.5)),
        ),
        content: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}
