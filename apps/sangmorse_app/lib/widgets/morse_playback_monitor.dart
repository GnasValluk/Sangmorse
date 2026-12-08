import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/playback_tracker.dart';
import '../l10n/app_language.dart';

/// Shows which character of a transmission is being keyed right now.
///
/// The framed [text] may include the `=` and `+` markers; whitespace is skipped
/// because the encoder counts only encoded characters. The text highlights the
/// same zero-based index that [PlaybackTracker] reports.
class MorsePlaybackText extends StatefulWidget {
  /// Creates a highlighted playback text.
  const MorsePlaybackText({
    super.key,
    required this.tracker,
    required this.text,
    this.style,
    this.selectable = false,
  });

  /// Playback position source.
  final PlaybackTracker tracker;

  /// Framed transmission that is being played.
  final String text;

  /// Base text style.
  final TextStyle? style;

  /// Whether the text can be selected and copied.
  final bool selectable;

  @override
  State<MorsePlaybackText> createState() => _MorsePlaybackTextState();
}

class _MorsePlaybackTextState extends State<MorsePlaybackText> {
  int? _currentIndex;
  bool _keyDown = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.tracker.characterIndex;
    _keyDown = widget.tracker.keyDown;
    widget.tracker.addListener(_onTrackerChanged);
  }

  @override
  void didUpdateWidget(MorsePlaybackText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tracker != widget.tracker) {
      oldWidget.tracker.removeListener(_onTrackerChanged);
      _currentIndex = widget.tracker.characterIndex;
      _keyDown = widget.tracker.keyDown;
      widget.tracker.addListener(_onTrackerChanged);
    }
  }

  void _onTrackerChanged() {
    final index = widget.tracker.characterIndex;
    final keyDown = widget.tracker.keyDown;
    if (index == _currentIndex && keyDown == _keyDown) return;
    if (!mounted) return;
    setState(() {
      _currentIndex = index;
      _keyDown = keyDown;
    });
  }

  @override
  void dispose() {
    widget.tracker.removeListener(_onTrackerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spans = <InlineSpan>[];
    var index = 0;
    for (final rune in widget.text.runes) {
      final char = String.fromCharCode(rune);
      if (char.trim().isEmpty) {
        spans.add(TextSpan(text: char));
        continue;
      }
      final current = index == _currentIndex;
      spans.add(
        TextSpan(
          text: char,
          style: current
              ? TextStyle(
                  color: _keyDown
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onPrimaryContainer,
                  backgroundColor: _keyDown
                      ? theme.colorScheme.primary
                      : theme.colorScheme.primaryContainer,
                  fontWeight: FontWeight.w800,
                  decoration: TextDecoration.underline,
                  decorationColor: theme.colorScheme.primary,
                  decorationThickness: 2.2,
                )
              : null,
        ),
      );
      index++;
    }

    final rich = TextSpan(style: widget.style, children: spans);
    if (widget.selectable) {
      return SelectableText.rich(rich);
    }
    return Text.rich(rich);
  }
}

/// Live playback status: the keyed character, its pattern and progress.
///
/// The transmission itself is rendered by [MorsePlaybackText], so nothing here
/// scrolls under the answer.
class MorsePlaybackMonitor extends StatelessWidget {
  /// Creates a monitor.
  const MorsePlaybackMonitor({
    super.key,
    required this.tracker,
    this.compact = false,
  });

  /// Playback position source.
  final PlaybackTracker tracker;

  /// Uses a denser layout for a card footer.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: tracker,
      builder: (context, _) {
        final index = tracker.characterIndex;
        final active = index != null;
        final color = tracker.keyDown
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant;
        return Container(
          key: const Key('playbackTracker'),
          padding: EdgeInsets.all(compact ? 10 : 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(
              color: active
                  ? theme.colorScheme.primary.withValues(alpha: 0.42)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    tracker.keyDown ? Icons.graphic_eq : Icons.more_horiz,
                    size: 18,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      active
                          ? context.tr(
                              'Đang phát ký tự ${(index + 1)}',
                              'Keying character ${(index + 1)}',
                            )
                          : context.tr(
                              'Theo dõi nốt đang phát',
                              'Live character tracking',
                            ),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (active)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadii.chip),
                      ),
                      child: Text(
                        '${tracker.character ?? '·'}  '
                        '${(tracker.pattern ?? '').replaceAll('.', '·').replaceAll('-', '−')}',
                        style: TextStyle(
                          fontFamily: AppTheme.monoFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: tracker.progress,
                  minHeight: 5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
