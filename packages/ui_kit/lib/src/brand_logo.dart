import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The Sangmorse concert-style mark: a saturated gradient tile with a
/// five-bar equaliser.
class BrandMark extends StatelessWidget {
  /// Creates the mark.
  const BrandMark({super.key, this.size = 44});

  /// Outer size in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final barWidth = size * 0.085;
    final gap = size * 0.045;
    final heights = [0.30, 0.55, 0.78, 0.48, 0.66];
    return Semantics(
      label: 'Biểu tượng Sangmorse',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.tealBright, AppColors.teal, AppColors.amber],
            stops: [0, 0.62, 1],
          ),
          borderRadius: BorderRadius.circular(size * 0.3),
          boxShadow: [
            BoxShadow(
              color: AppColors.teal.withValues(alpha: 0.4),
              blurRadius: size * 0.5,
              offset: Offset(0, size * 0.12),
            ),
          ],
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < heights.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Container(
                  width: barWidth,
                  height: size * heights[i],
                  decoration: BoxDecoration(
                    color: i == 2
                        ? const Color(0xFF04121F)
                        : const Color(0xFF04121F).withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(barWidth),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Wordmark used in the app bar and the navigation rail.
///
/// The reference artwork pairs a short word with its Morse code; this widget
/// keeps that idea, using the Vietnamese reading of "sang" (`··· ·− −· −−·`)
/// and saturated teal/amber instead of washed-out pastels.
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

  /// Whether to show the Morse line under the wordmark.
  final bool showMorse;

  @override
  Widget build(BuildContext context) {
    final markSize = dense ? 34.0 : 44.0;
    if (compact) return BrandMark(size: markSize);

    final wordSize = dense ? 20.0 : 26.0;
    final morseSize = dense ? 9.0 : 11.0;
    final theme = Theme.of(context);

    return Semantics(
      label: 'Sangmorse',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: markSize),
          SizedBox(width: dense ? 9 : 12),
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
                      fontWeight: FontWeight.w900,
                      height: 1,
                      letterSpacing: -0.8,
                      color: AppColors.tealBright,
                    ),
                  ),
                  Text(
                    'morse',
                    style: TextStyle(
                      fontSize: wordSize,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      letterSpacing: -0.8,
                      color: AppColors.amber,
                    ),
                  ),
                ],
              ),
              if (showMorse) ...[
                const SizedBox(height: 3),
                Text(
                  '··· ·− −· −−·',
                  style: TextStyle(
                    fontFamily: AppTheme.monoFamily,
                    fontSize: morseSize,
                    height: 1,
                    letterSpacing: 1.6,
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
