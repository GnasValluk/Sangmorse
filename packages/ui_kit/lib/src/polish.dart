import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Static page background.
///
/// Earlier versions painted moving colour orbs and an engineering grid behind
/// the content. That decoration lowered contrast and made text harder to read.
/// This version keeps only a barely visible paper wash, so cards and text do
/// the work.
class AmbientBackdrop extends StatelessWidget {
  /// Creates a page background.
  const AmbientBackdrop({super.key, required this.child, this.intensity = 1});

  /// Page content painted above the wash.
  final Widget child;

  /// Multiplier for the wash; 0 disables it.
  final double intensity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (intensity <= 0) return child;
    final scheme = theme.colorScheme;
    final tint = Color.lerp(
      theme.scaffoldBackgroundColor,
      scheme.primary,
      theme.brightness == Brightness.dark ? 0.010 : 0.018,
    )!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint, theme.scaffoldBackgroundColor],
          stops: const [0, 0.45],
        ),
      ),
      child: child,
    );
  }
}

/// Small level meter used for playback and receiver state.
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
    duration: const Duration(milliseconds: 1400),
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
              if (i > 0) const SizedBox(width: 2),
              _bar(i, widget.active ? activeColor : idle),
            ],
          ],
        );
      },
    );
  }

  Widget _bar(int index, Color color) {
    if (!widget.active || !widget.animate) {
      final idleShape = 0.26 + 0.14 * ((index % 3) / 2);
      return Container(
        width: 3,
        height: math.max(3, widget.height * idleShape),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(1),
        ),
      );
    }
    final phase = index * 0.8;
    final wave =
        0.28 +
        0.72 * (0.5 + 0.5 * math.sin(_controller.value * math.pi * 2 + phase));
    return Container(
      width: 3,
      height: math.max(3, widget.height * wave),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}

/// Short fade used for page sections. Kept subtle; no bouncing or sliding.
class Entrance extends StatefulWidget {
  /// Creates an entrance wrapper.
  const Entrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = Offset.zero,
  });

  /// Content to reveal.
  final Widget child;

  /// Delay before the animation starts.
  final Duration delay;

  /// Kept for API compatibility. Motion is disabled in the current design.
  final Offset offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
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
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: widget.child,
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
    this.duration = const Duration(milliseconds: 500),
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

/// Compact label/value metric used on dashboards.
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
            ? Colors.white.withValues(alpha: 0.10)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.16)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: dark ? Colors.white : color),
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
                  fontWeight: FontWeight.w600,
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
