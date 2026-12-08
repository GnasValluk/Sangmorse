/// Text-to-element encoding: dots, dashes and the gaps between them.
library;

import 'alphabet.dart';

/// Kind of a Morse element on the timeline.
enum MorseElementKind {
  /// A key-down dot.
  dot,

  /// A key-down dash.
  dash,

  /// A key-up gap between elements of the same character.
  intraGap,

  /// A key-up gap between two characters of the same word.
  characterGap,

  /// A key-up gap between two words/groups.
  wordGap,
}

/// One symbol or gap produced by [encode].
final class MorseElement {
  /// Creates an element.
  const MorseElement({
    required this.kind,
    this.character,
    this.pattern,
    this.characterIndex,
  });

  /// Whether this element is a gap (key-up).
  bool get isGap =>
      kind == MorseElementKind.intraGap ||
      kind == MorseElementKind.characterGap ||
      kind == MorseElementKind.wordGap;

  /// Whether this element is a dot or a dash (key-down).
  bool get isMark => !isGap;

  /// The character this element belongs to (marks only).
  final String? character;

  /// The full Morse pattern of the owning character (marks only).
  final String? pattern;

  /// Zero-based character index within the encoded text.
  final int? characterIndex;

  /// Element kind.
  final MorseElementKind kind;

  @override
  bool operator ==(Object other) {
    return other is MorseElement &&
        other.kind == kind &&
        other.character == character &&
        other.pattern == pattern &&
        other.characterIndex == characterIndex;
  }

  @override
  int get hashCode => Object.hash(kind, character, pattern, characterIndex);

  @override
  String toString() =>
      'MorseElement(kind: ${kind.name}, character: $character)';
}

/// Encodes [text] into Morse elements.
///
/// Unsupported characters are replaced with `?`. Whitespace separates words;
/// any run of whitespace becomes a single [MorseElementKind.wordGap].
/// No trailing gap is appended; [schedule] adds it for timing purposes.
List<MorseElement> encode(
  String text, {
  MorseAlphabet alphabet = MorseAlphabet.itu,
}) {
  final normalized = stripVietnameseDiacritics(text).toUpperCase();
  final words = normalized
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final elements = <MorseElement>[];
  var characterIndex = 0;

  for (var wordIndex = 0; wordIndex < words.length; wordIndex++) {
    final word = words[wordIndex];
    for (var charIndex = 0; charIndex < word.length; charIndex++) {
      final original = word[charIndex];
      final pattern = alphabet.codeFor(original) ?? alphabet.codeFor('?');
      if (pattern == null) {
        // A custom alphabet without '?' still needs a placeholder.
        throw StateError("Alphabet '${alphabet.name}' cannot encode '?'");
      }
      final character = alphabet.supports(original) ? original : '?';

      for (var i = 0; i < pattern.length; i++) {
        elements.add(
          MorseElement(
            kind: pattern[i] == '.'
                ? MorseElementKind.dot
                : MorseElementKind.dash,
            character: character,
            pattern: pattern,
            characterIndex: characterIndex,
          ),
        );
        if (i < pattern.length - 1) {
          elements.add(const MorseElement(kind: MorseElementKind.intraGap));
        }
      }

      final isLastCharacterOfWord = charIndex == word.length - 1;
      if (!isLastCharacterOfWord) {
        elements.add(const MorseElement(kind: MorseElementKind.characterGap));
      } else if (wordIndex < words.length - 1) {
        elements.add(const MorseElement(kind: MorseElementKind.wordGap));
      }

      characterIndex++;
    }
  }

  return List.unmodifiable(elements);
}

/// Encodes one Morse [pattern] (dots and dashes) as a single character.
///
/// Useful for prosigns and for playing a raw pattern without looking it up in
/// an alphabet. Throws [ArgumentError] when [pattern] contains anything other
/// than `.` and `-`.
List<MorseElement> encodePattern(
  String pattern, {
  String character = '?',
  int characterIndex = 0,
}) {
  final elements = <MorseElement>[];
  for (var i = 0; i < pattern.length; i++) {
    final symbol = pattern[i];
    if (symbol != '.' && symbol != '-') {
      throw ArgumentError.value(
        pattern,
        'pattern',
        'must contain only "." and "-"',
      );
    }
    elements.add(
      MorseElement(
        kind: symbol == '.' ? MorseElementKind.dot : MorseElementKind.dash,
        character: character,
        pattern: pattern,
        characterIndex: characterIndex,
      ),
    );
    if (i < pattern.length - 1) {
      elements.add(const MorseElement(kind: MorseElementKind.intraGap));
    }
  }
  return List.unmodifiable(elements);
}

/// Counts the distinct characters in [elements].
int characterCount(List<MorseElement> elements) {
  final indices = <int>{};
  for (final element in elements) {
    final index = element.characterIndex;
    if (index != null) indices.add(index);
  }
  return indices.length;
}
