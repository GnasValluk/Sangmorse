import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/playback_tracker.dart';
import '../l10n/app_language.dart';

/// Shows which character of a transmission is being keyed right now.
///
/// The framed [text] may include the `=` and `+` markers; whitespace is skipped
/// because the encoder counts only encoded characters. The strip highlights the
/// same zero-based index that [PlaybackTracker] reports.
class MorsePlaybackMonitor extends StatelessWidget {
  /// Creates a monitor.
  const MorsePlaybackMonitor({
    super.key,
    required this.tracker,
    required this.text,
    this.compact = false,
  });

  /// Playback position source.
  final PlaybackTracker tracker;

  /// Framed transmission that is being played.
  final String text;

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
              const SizedBox(height: 9),
              SizedBox(
                height: 34,
                child: _TrackedStrip(
                  text: text,
                  currentIndex: index,
                  keyDown: tracker.keyDown,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TrackedStrip extends StatefulWidget {
  const _TrackedStrip({
    required this.text,
    required this.currentIndex,
    required this.keyDown,
  });

  final String text;
  final int? currentIndex;
  final bool keyDown;

  @override
  State<_TrackedStrip> createState() => _TrackedStripState();
}

class _TrackedStripState extends State<_TrackedStrip> {
  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _TrackedStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex &&
        widget.currentIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    }
  }

  void _follow() {
    if (!_scroll.hasClients) return;
    final target = (widget.currentIndex! * 28.0) - 80;
    final max = _scroll.position.maxScrollExtent;
    _scroll.animateTo(
      target.clamp(0, max),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cells = <Widget>[];
    var index = 0;
    for (final rune in widget.text.runes) {
      final char = String.fromCharCode(rune);
      if (char.trim().isEmpty) {
        cells.add(const SizedBox(width: 8));
        continue;
      }
      final current = index == widget.currentIndex;
      cells.add(
        Container(
          width: 22,
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: current
                ? (widget.keyDown
                      ? theme.colorScheme.primary
                      : theme.colorScheme.primaryContainer)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: current
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Text(
            char,
            style: TextStyle(
              fontFamily: AppTheme.monoFamily,
              fontSize: 12,
              fontWeight: current ? FontWeight.w800 : FontWeight.w500,
              color: current && widget.keyDown
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
            ),
          ),
        ),
      );
      index++;
    }

    return ListView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      children: cells,
    );
  }
}
