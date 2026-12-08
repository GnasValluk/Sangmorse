import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Semantic tone of a [StatusBanner].
enum StatusTone {
  /// Neutral information.
  info,

  /// Operation succeeded.
  success,

  /// Something needs attention but playback can continue.
  warning,

  /// Operation failed.
  error,
}

/// Inline banner with an optional action.
class StatusBanner extends StatelessWidget {
  /// Creates a banner.
  const StatusBanner({
    super.key,
    required this.message,
    this.tone = StatusTone.info,
    this.actionLabel,
    this.onAction,
    this.onClose,
  });

  /// Banner text.
  final String message;

  /// Visual tone.
  final StatusTone tone;

  /// Optional action label, e.g. `Thử lại`.
  final String? actionLabel;

  /// Optional action callback.
  final VoidCallback? onAction;

  /// Optional close callback.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final (color, icon) = switch (tone) {
      StatusTone.info => (theme.colorScheme.primary, Icons.info_outline),
      StatusTone.success => (
        light ? AppColors.green : AppColors.greenBright,
        Icons.check_circle_outline,
      ),
      StatusTone.warning => (
        light ? const Color(0xFFB45309) : AppColors.warning,
        Icons.warning_amber_rounded,
      ),
      StatusTone.error => (theme.colorScheme.error, Icons.error_outline),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: color),
              child: Text(actionLabel!),
            ),
          if (onClose != null)
            IconButton(
              tooltip: 'Đóng',
              onPressed: onClose,
              icon: Icon(
                Icons.close,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
