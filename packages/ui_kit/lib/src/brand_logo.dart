import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The Sangmorse mark: a simple radio dial with a dot–dash–dot signal.
///
/// The previous mark used three metallic segmented rings, a sweep gradient and
/// a blurred halo. It looked busy at small sizes. This version is a flat,
/// high-contrast badge that stays legible in an app bar and in print.
class BrandMark extends StatelessWidget {
  /// Creates the mark.
  const BrandMark({
    super.key,
    this.size = 40,
    this.animated = true,
    this.color,
  });

  /// Outer size in logical pixels.
  final double size;

  /// Kept for API compatibility; the mark is static in the current design.
  final bool animated;

  /// Optional colour override; defaults to [ColorScheme.primary].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = color ?? theme.colorScheme.primary;
    return Semantics(
      label: 'Biểu tượng Sangmorse',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _MarkPainter(
            primary: primary,
            signal: theme.colorScheme.tertiary,
            dark: theme.brightness == Brightness.dark,
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.primary,
    required this.signal,
    required this.dark,
  });

  final Color primary;
  final Color signal;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final plate = RRect.fromRectAndRadius(
      Rect.fromLTWH(side * 0.06, side * 0.06, side * 0.88, side * 0.88),
      Radius.circular(side * 0.20),
    );

    canvas.drawRRect(
      plate,
      Paint()..color = primary.withValues(alpha: dark ? 0.20 : 0.08),
    );
    canvas.drawRRect(
      plate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, side * 0.045)
        ..color = primary,
    );

    final centerY = side * 0.5;
    final dotRadius = side * 0.055;
    final dashWidth = side * 0.17;
    final elementPaint = Paint()..color = primary;

    // Dot · Dash − Dot.
    canvas.drawCircle(Offset(side * 0.27, centerY), dotRadius, elementPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(side * 0.5, centerY),
          width: dashWidth,
          height: dotRadius * 2,
        ),
        Radius.circular(dotRadius),
      ),
      elementPaint,
    );
    canvas.drawCircle(Offset(side * 0.73, centerY), dotRadius, elementPaint);

    // A tiny amber LED in the corner: the only decorative accent.
    canvas.drawCircle(
      Offset(side * 0.745, side * 0.755),
      side * 0.06,
      Paint()..color = signal,
    );
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.signal != signal ||
      oldDelegate.dark != dark;
}

/// Wordmark used in the app bar and the navigation rail.
class BrandLogo extends StatelessWidget {
  /// Creates the wordmark.
  const BrandLogo({
    super.key,
    this.compact = false,
    this.dense = false,
    this.showMorse = true,
  });

  /// Shows only the mark; useful for a narrow navigation rail.
  final bool compact;

  /// Smaller text, for an app bar.
  final bool dense;

  /// Whether to show the small line under the wordmark.
  final bool showMorse;

  @override
  Widget build(BuildContext context) {
    final markSize = dense ? 30.0 : 38.0;
    if (compact) return BrandMark(size: markSize, animated: false);

    final theme = Theme.of(context);
    final wordSize = dense ? 18.0 : 22.0;
    final detailSize = dense ? 9.0 : 10.0;

    return Semantics(
      label: 'Sangmorse',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: markSize, animated: false),
          SizedBox(width: dense ? 9 : 11),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'sang',
                    style: TextStyle(
                      fontSize: wordSize,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      letterSpacing: -0.4,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Text(
                    'morse',
                    style: TextStyle(
                      fontSize: wordSize,
                      fontWeight: FontWeight.w600,
                      height: 1,
                      letterSpacing: -0.4,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              if (showMorse) ...[
                const SizedBox(height: 4),
                Text(
                  'LUYỆN THU · PHÁT',
                  style: TextStyle(
                    fontFamily: AppTheme.monoFamily,
                    fontSize: detailSize,
                    height: 1,
                    letterSpacing: 1.1,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
