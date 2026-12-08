import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Soft moving colour wash used behind a page's content.
///
/// The effect is deliberately faint: it adds depth on a projector without
/// reducing text contrast. Pass [child] as the page body.
class AmbientBackdrop extends StatefulWidget {
  /// Creates an ambient backdrop.
  const AmbientBackdrop({super.key, required this.child, this.intensity = 1});

  /// Page content painted above the wash.
  final Widget child;

  /// Multiplier for the colour opacity; 0 disables the wash.
  final double intensity;

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _AmbientPainter(
                      time: _controller.value,
                      primary: scheme.primary,
                      secondary: scheme.secondary,
                      dark: dark,
                      intensity: widget.intensity,
                    ),
                  ),
                ),
              ),
            ),
            child!,
          ],
        );
      },
    );
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter({
    required this.time,
    required this.primary,
    required this.secondary,
    required this.dark,
    required this.intensity,
  });

  final double time;
  final Color primary;
  final Color secondary;
  final bool dark;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0 || size.isEmpty) return;
    final t = time * math.pi * 2;
    final base = dark ? const Color(0xFF081826) : Colors.white;
    canvas.drawRect(Offset.zero & size, Paint()..color = base);

    void orb(Offset center, double radius, Color color, double alpha) {
      if (radius <= 0) return;
      final rect = Rect.fromCircle(center: center, radius: radius);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha * intensity),
            color.withValues(alpha: 0),
          ],
        ).createShader(rect);
      canvas.drawCircle(center, radius, paint);
    }

    orb(
      Offset(
        size.width * (0.82 + 0.04 * math.sin(t)),
        size.height * (0.08 + 0.03 * math.cos(t * 0.8)),
      ),
      size.shortestSide * 0.85,
      primary,
      dark ? 0.22 : 0.10,
    );
    orb(
      Offset(
        size.width * (0.06 + 0.04 * math.cos(t * 0.7)),
        size.height * (0.9 + 0.03 * math.sin(t * 0.9)),
      ),
      size.shortestSide * 0.75,
      secondary,
      dark ? 0.14 : 0.06,
    );

    // A very faint engineering grid ties the surfaces together.
    final line = Paint()
      ..color = primary.withValues(alpha: dark ? 0.028 : 0.02)
      ..strokeWidth = 1;
    const step = 56.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter oldDelegate) =>
      oldDelegate.time != time ||
      oldDelegate.primary != primary ||
      oldDelegate.intensity != intensity ||
      oldDelegate.dark != dark;
}

/// Small animated level meter used for playback and receiver state.
class SignalBars extends StatefulWidget {
  /// Creates a level meter.
  const SignalBars({
    super.key,
    this.active = false,
    this.bars = 5,
    this.height = 20,
    this.color,
    this.idleColor,
    this.animate = true,
  });

  /// Whether the bars should dance.
  final bool active;

  /// Number of bars.
  final int bars;

  /// Maximum bar height.
  final double height;

  /// Active bar colour; defaults to the theme primary.
  final Color? color;

  /// Colour when idle.
  final Color? idleColor;

  /// When false, renders a static frozen pattern.
  final bool animate;

  @override
  State<SignalBars> createState() => _SignalBarsState();
}

class _SignalBarsState extends State<SignalBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active && widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant SignalBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && widget.animate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeColor = widget.color ?? scheme.primary;
    final idle = widget.idleColor ?? scheme.outlineVariant;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.bars; i++) ...[
              if (i > 0) const SizedBox(width: 2.5),
              _bar(i, widget.active ? activeColor : idle),
            ],
          ],
        );
      },
    );
  }

  Widget _bar(int index, Color color) {
    final phase = index * 0.9;
    final wave =
        0.35 +
        0.65 * (0.5 + 0.5 * math.sin(_controller.value * math.pi * 2 + phase));
    final idleShape = 0.28 + 0.16 * ((index % 3) / 2);
    final factor = widget.active && widget.animate ? wave : idleShape;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 3.2,
      height: math.max(3, widget.height * factor),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

/// Fade-and-rise entrance used for page sections.
class Entrance extends StatefulWidget {
  /// Creates an entrance wrapper.
  const Entrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 0.04),
  });

  /// Content to reveal.
  final Widget child;

  /// Delay before the animation starts.
  final Duration delay;

  /// Fractional slide distance.
  final Offset offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(widget.delay, () {
        if (!mounted || _cancelled) return;
        _controller.forward();
      });
    });
  }

  @override
  void dispose() {
    _cancelled = true;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final value = _curve.value;
        return Opacity(
          opacity: value,
          child: FractionalTranslation(
            translation: Offset(
              widget.offset.dx * (1 - value),
              widget.offset.dy * (1 - value),
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// A number that counts up when first shown.
class AnimatedCount extends StatelessWidget {
  /// Creates an animated count.
  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 650),
    this.suffix = '',
    this.fractionDigits = 0,
  });

  /// Target value.
  final num value;

  /// Text style.
  final TextStyle? style;

  /// Count-up duration.
  final Duration duration;

  /// Appended unit text.
  final String suffix;

  /// Decimal places for fractional values.
  final int fractionDigits;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, current, _) => Text(
        '${current.toStringAsFixed(fractionDigits)}$suffix',
        style: style,
      ),
    );
  }
}

/// Compact label/value metric used on the dashboard.
class StatTile extends StatelessWidget {
  /// Creates a stat tile.
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accent,
    this.dark = false,
  });

  /// Leading icon.
  final IconData icon;

  /// Supporting label.
  final String label;

  /// Main value.
  final Widget value;

  /// Accent colour; defaults to the current primary.
  final Color? accent;

  /// Use light text for a coloured tile.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ?? theme.colorScheme.primary;
    final fg = dark ? Colors.white : theme.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: dark
            ? Colors.white.withValues(alpha: 0.12)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.18)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: dark ? 0.25 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: dark ? Colors.white : color),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.72)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              DefaultTextStyle.merge(
                style: theme.textTheme.titleMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
                child: value,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
