import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../l10n/app_language.dart';

/// Shows a short branded intro before the app shell appears.
///
/// The intro is skipped when [enabled] is false, which keeps widget tests and
/// embedders on the fast path. It fades the shell in underneath the logo so the
/// transition does not flash a blank frame.
class SplashGate extends StatefulWidget {
  /// Creates the gate.
  const SplashGate({
    super.key,
    required this.child,
    this.enabled = true,
    this.duration = const Duration(milliseconds: 1900),
  });

  /// The app shell shown after the intro.
  final Widget child;

  /// Whether to play the intro at all.
  final bool enabled;

  /// Total intro duration.
  final Duration duration;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _logoScale = Tween<double>(begin: 0.72, end: 1)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0, 0.55, curve: Curves.easeOutBack),
        ),
      );
  late final Animation<double> _logoOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.35, curve: Curves.easeOut),
  );
  late final Animation<double> _signal = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.1, 0.8, curve: Curves.easeInOut),
  );
  late final Animation<double> _overlayOpacity = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween<double>(1), weight: 72),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 0,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      weight: 28,
    ),
  ]).animate(_controller);
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) {
      _done = true;
      return;
    }
    _controller.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    if (widget.enabled) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _done) return widget.child;
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: widget.child),
        AbsorbPointer(
          child: FadeTransition(
            opacity: _overlayOpacity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.scaffoldBackgroundColor,
                    theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
                    theme.scaffoldBackgroundColor,
                  ],
                ),
              ),
              child: Center(
                child: FadeTransition(
                  opacity: _logoOpacity,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrandMark(size: 96),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'sang',
                              style: TextStyle(
                                fontFamily: AppTheme.fontFamily,
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                                height: 1,
                                letterSpacing: -0.8,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            Text(
                              'morse',
                              style: TextStyle(
                                fontFamily: AppTheme.fontFamily,
                                fontSize: 34,
                                fontWeight: FontWeight.w600,
                                height: 1,
                                letterSpacing: -0.8,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          context.tr(
                            'NGHE · CHÉP · THÀNH THẠO',
                            'HEAR · COPY · MASTER',
                          ),
                          style: TextStyle(
                            fontFamily: AppTheme.monoFamily,
                            fontSize: 10,
                            letterSpacing: 2.4,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 26),
                        _SignalPulse(progress: _signal),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SignalPulse extends StatelessWidget {
  const _SignalPulse({required this.progress});

  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final lit = (progress.value * 5).floor().clamp(0, 5);
        const pattern = [true, false, false, true, false];
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < pattern.length; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: pattern[i] ? 26 : 9,
                height: 9,
                decoration: BoxDecoration(
                  color: i < lit
                      ? theme.colorScheme.primary
                      : theme.colorScheme.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
