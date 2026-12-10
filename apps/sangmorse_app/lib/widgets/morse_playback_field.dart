import 'package:flutter/material.dart';

import '../audio/playback_tracker.dart';

/// A [TextEditingController] that highlights the character being keyed.
///
/// The controller renders the composer text through [buildTextSpan], so the
/// native [TextField] itself blinks the current character while a transmission
/// plays. Whitespace is skipped because [PlaybackTracker] counts only encoded
/// characters, exactly like the on-air text.
class MorsePlaybackEditingController extends TextEditingController {
  /// Creates the controller and follows [tracker].
  MorsePlaybackEditingController({super.text, required this.tracker}) {
    _lastIndex = tracker.characterIndex;
    _lastKeyDown = tracker.keyDown;
    tracker.addListener(_onPlaybackChanged);
  }

  /// Playback position source.
  final PlaybackTracker tracker;

  int? _lastIndex;
  bool _lastKeyDown = false;

  void _onPlaybackChanged() {
    final index = tracker.characterIndex;
    final keyDown = tracker.keyDown;
    if (index == _lastIndex && keyDown == _lastKeyDown) return;
    _lastIndex = index;
    _lastKeyDown = keyDown;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final theme = Theme.of(context);
    final index = tracker.characterIndex;
    final keyDown = tracker.keyDown;
    final spans = <InlineSpan>[];
    var characterIndex = 0;

    for (final rune in text.runes) {
      final character = String.fromCharCode(rune);
      if (character.trim().isEmpty) {
        spans.add(TextSpan(text: character));
        continue;
      }
      final current = characterIndex == index;
      spans.add(
        TextSpan(
          text: character,
          style: current
              ? TextStyle(
                  color: keyDown
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onPrimaryContainer,
                  backgroundColor: keyDown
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
      characterIndex++;
    }

    return TextSpan(style: style, children: spans);
  }

  @override
  void dispose() {
    tracker.removeListener(_onPlaybackChanged);
    super.dispose();
  }
}
