import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The Sangmorse mark: three broken concentric rings with Morse dots and
/// dashes orbiting between them, tuned to the current primary colour.
///
/// The reference artwork is a machined radio dial. This rendition keeps the
/// segmented rings and metallic depth but removes the grey studio lighting, so
/// the mark works on white, navy and printed report headers.
class BrandMark extends StatefulWidget {
  /// Creates the mark.
  const BrandMark({
    super.key,
    this.size = 44,
    this.animated = true,
    this.color,
  });

  /// Outer size in logical pixels.
  final double size;

  /// Whether the mark draws itself once when first shown.
  final bool animated;

  /// Optional colour override; defaults to [ColorScheme.primary].
  final Color? color;

  @override
  State<BrandMark> createState() => _BrandMarkState();
}

class _BrandMarkState extends State<BrandMark>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _draw;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    if (!widget.animated) return;
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _controller = controller;
    _draw = CurvedAnimation(parent: controller, curve: Curves.easeOutCubic);
    controller.forward();
  }

  @override
  void didUpdateWidget(covariant BrandMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animated != oldWidget.animated) {
      _controller?.dispose();
      _controller = null;
      _draw = null;
      if (widget.animated) _start();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    final painter = _OrbitPainter(color: color);
    return Semantics(
      label: 'Biểu tượng Sangmorse',
      image: true,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: _draw == null
            ? CustomPaint(painter: painter)
            : AnimatedBuilder(
                animation: _draw!,
                builder: (context, _) => CustomPaint(
                  painter: _OrbitPainter(color: color, progress: _draw!.value),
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
/// and the current primary colour.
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
    if (compact) return BrandMark(size: markSize, animated: false);

    final wordSize = dense ? 20.0 : 26.0;
    final morseSize = dense ? 8.5 : 10.5;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final second = Color.lerp(primary, theme.colorScheme.onSurface, 0.36)!;

    return Semantics(
      label: 'Sangmorse',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: markSize, animated: true),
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
                      letterSpacing: -0.9,
                      color: primary,
                    ),
                  ),
                  Text(
                    'morse',
                    style: TextStyle(
                      fontSize: wordSize,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      letterSpacing: -0.9,
                      color: second,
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
                    letterSpacing: 1.5,
                    color: primary.withValues(alpha: 0.68),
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

class _OrbitPainter extends CustomPainter {
  _OrbitPainter({required this.color, this.progress = 1});

  final Color color;
  final double progress;

  static const _outer = <(double, double)>[
    (-38, 92),
    (70, 88),
    (174, 68),
    (256, 72),
  ];
  static const _inner = <(double, double)>[
    (8, 88),
    (114, 74),
    (206, 74),
    (298, 66),
  ];
  static const _core = <(double, double)>[
    (32, 68),
    (140, 54),
    (232, 62),
    (324, 46),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final scale = size.shortestSide;
    final light = Color.lerp(color, Colors.white, 0.42)!;
    final mid = color;
    final deep = Color.lerp(color, Colors.black, 0.38)!;
    final ink = Color.lerp(color, Colors.black, 0.62)!;

    canvas.save();
    canvas.translate(center.dx, center.dy);

    // A soft halo makes the mark feel lit even on a plain white app bar.
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale * 0.11
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.12)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, scale * 0.055);
    canvas.drawCircle(Offset.zero, scale * 0.35, halo);

    final ringRect = Rect.fromCircle(center: Offset.zero, radius: scale * 0.41);
    final sweepShader = SweepGradient(
      colors: [light, mid, deep, ink, mid, light],
      stops: const [0, 0.18, 0.42, 0.62, 0.82, 1],
      transform: const GradientRotation(-0.45),
    ).createShader(ringRect);

    _drawRing(
      canvas,
      scale: scale,
      radius: 0.386,
      stroke: 0.098,
      segments: _outer,
      shader: sweepShader,
      shadow: ink,
      highlight: light,
    );
    _drawRing(
      canvas,
      scale: scale,
      radius: 0.266,
      stroke: 0.072,
      segments: _inner,
      shader: sweepShader,
      shadow: ink,
      highlight: light,
    );
    _drawRing(
      canvas,
      scale: scale,
      radius: 0.158,
      stroke: 0.043,
      segments: _core,
      shader: sweepShader,
      shadow: ink,
      highlight: light,
    );

    // Dots on the upper-left arc, like the reference dial's Morse beads.
    final dotProgress = ((progress - 0.38) / 0.62).clamp(0.0, 1.0);
    final dotPaint = Paint()..color = mid;
    final dotHighlight = Paint()..color = light.withValues(alpha: 0.9);
    for (var i = 0; i < 4; i++) {
      final angle = (-154 + i * 13) * math.pi / 180;
      final radius = scale * 0.302;
      final dotRadius =
          scale * 0.031 * Curves.easeOutBack.transform(dotProgress);
      if (dotRadius <= 0) continue;
      final offset = Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      canvas.drawCircle(offset, dotRadius, dotPaint);
      canvas.drawCircle(
        offset.translate(-dotRadius * 0.22, -dotRadius * 0.22),
        dotRadius * 0.48,
        dotHighlight,
      );
    }

    // Three dashes on the right, completing the dot/dash idea.
    final dashProgress = ((progress - 0.55) / 0.45).clamp(0.0, 1.0);
    final dashPaint = Paint()
      ..color = mid
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale * 0.049
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final start = (-1 + i * 14) * math.pi / 180;
      final sweep = (8.5 * math.pi / 180) * dashProgress;
      if (sweep <= 0) continue;
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: scale * 0.302),
        start,
        sweep,
        false,
        dashPaint,
      );
    }

    canvas.restore();
  }

  void _drawRing(
    Canvas canvas, {
    required double scale,
    required double radius,
    required double stroke,
    required List<(double, double)> segments,
    required Shader shader,
    required Color shadow,
    required Color highlight,
  }) {
    if (progress <= 0) return;
    final rect = Rect.fromCircle(center: Offset.zero, radius: scale * radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale * stroke
      ..strokeCap = StrokeCap.butt
      ..shader = shader;

    final shade = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale * stroke
      ..strokeCap = StrokeCap.butt
      ..color = shadow.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, scale * 0.008);

    final shine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale * stroke * 0.16
      ..strokeCap = StrokeCap.round
      ..color = highlight.withValues(alpha: 0.62);

    for (var i = 0; i < segments.length; i++) {
      final (startDeg, sweepDeg) = segments[i];
      final staggered = ((progress - i * 0.035) / (1 - 0.035 * 3)).clamp(
        0.0,
        1.0,
      );
      if (staggered <= 0) continue;
      final start = startDeg * math.pi / 180;
      final sweep = sweepDeg * math.pi / 180 * staggered;
      canvas.drawArc(
        rect.translate(0, scale * 0.006),
        start,
        sweep,
        false,
        shade,
      );
      canvas.drawArc(rect, start, sweep, false, base);
      canvas.drawArc(
        Rect.fromCircle(
          center: Offset.zero,
          radius: scale * (radius - stroke * 0.22),
        ),
        start,
        sweep,
        false,
        shine,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}
