/// Spaced-repetition scheduling (SM-2) for Morse characters.
///
/// The scheduler is intentionally small and pure: the app owns persistence and
/// the UI owns the review buttons, while this library decides when each
/// character should be seen again.
library;

import 'dart:math' as math;

/// One scheduled character.
final class SrsCard {
  /// Creates a card.
  const SrsCard({
    required this.character,
    required this.dueAt,
    this.repetitions = 0,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    this.lapses = 0,
    this.lastReviewedAt,
  });

  /// Creates a brand-new card that is due immediately.
  factory SrsCard.newCard(String character, DateTime now) =>
      SrsCard(character: character, dueAt: now);

  /// Character shown on the card, e.g. `K` or `?`.
  final String character;

  /// Next review time.
  final DateTime dueAt;

  /// Number of successful reviews in a row.
  final int repetitions;

  /// Current interval in days.
  final int intervalDays;

  /// SM-2 ease factor, between 1.3 and 3.0.
  final double easeFactor;

  /// Number of times the learner forgot this character.
  final int lapses;

  /// When the card was last reviewed, if ever.
  final DateTime? lastReviewedAt;

  /// Whether the card has never been reviewed successfully.
  bool get isNew => repetitions == 0 && lapses == 0 && lastReviewedAt == null;

  /// Whether the card has been mastered (at least a 21-day interval).
  bool get isMastered => repetitions >= 3 && intervalDays >= 21;

  /// Whether the card is due at [now].
  bool isDue(DateTime now) => !dueAt.isAfter(now);

  /// Applies a review grade in `0..5` and returns the updated card.
  ///
  /// Grades below 3 count as a lapse: the card becomes due again in ten
  /// minutes so a study session can retry it. Grades 3 and above follow the
  /// classic SM-2 intervals (1 day, 6 days, then `interval * ease`).
  SrsCard review(int quality, DateTime now) {
    if (quality < 0 || quality > 5) {
      throw ArgumentError.value(quality, 'quality', 'must be in [0, 5]');
    }

    final delta = 0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02);
    final ease = (easeFactor + delta).clamp(1.3, 3.0);

    if (quality < 3) {
      return SrsCard(
        character: character,
        dueAt: now.add(const Duration(minutes: 10)),
        repetitions: 0,
        intervalDays: 0,
        easeFactor: ease,
        lapses: lapses + 1,
        lastReviewedAt: now,
      );
    }

    final nextRepetitions = repetitions + 1;
    final int nextInterval;
    if (nextRepetitions == 1) {
      nextInterval = 1;
    } else if (nextRepetitions == 2) {
      nextInterval = 6;
    } else {
      nextInterval = math.max(1, (intervalDays * ease).round());
    }

    return SrsCard(
      character: character,
      dueAt: now.add(Duration(days: nextInterval)),
      repetitions: nextRepetitions,
      intervalDays: nextInterval,
      easeFactor: ease,
      lapses: lapses,
      lastReviewedAt: now,
    );
  }

  /// Returns a copy with a different due time.
  SrsCard copyWith({DateTime? dueAt}) => SrsCard(
    character: character,
    dueAt: dueAt ?? this.dueAt,
    repetitions: repetitions,
    intervalDays: intervalDays,
    easeFactor: easeFactor,
    lapses: lapses,
    lastReviewedAt: lastReviewedAt,
  );

  @override
  String toString() =>
      'SrsCard($character, due: ${dueAt.toIso8601String()}, '
      'reps: $repetitions, interval: ${intervalDays}d, ease: '
      '${easeFactor.toStringAsFixed(2)}, lapses: $lapses)';
}

/// A set of [SrsCard]s keyed by character.
final class SrsDeck {
  /// Creates a deck from an existing map. The map is copied.
  SrsDeck(Iterable<SrsCard> cards)
    : _cards = {for (final card in cards) card.character: card};

  /// Creates a deck where every character is due at [now].
  factory SrsDeck.fromCharacters(Iterable<String> characters, DateTime now) {
    return SrsDeck([
      for (final character in characters) SrsCard.newCard(character, now),
    ]);
  }

  final Map<String, SrsCard> _cards;

  /// Cards in insertion order.
  List<SrsCard> get cards => List.unmodifiable(_cards.values);

  /// Number of cards in the deck.
  int get length => _cards.length;

  /// Looks up [character].
  SrsCard? cardFor(String character) => _cards[character];

  /// Cards that are due at [now], soonest first.
  List<SrsCard> due(DateTime now) {
    final result = _cards.values.where((card) => card.isDue(now)).toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return List.unmodifiable(result);
  }

  /// Number of cards due at [now].
  int dueCount(DateTime now) =>
      _cards.values.where((card) => card.isDue(now)).length;

  /// Number of mastered cards.
  int get masteredCount =>
      _cards.values.where((card) => card.isMastered).length;

  /// Earliest due time, or `null` for an empty deck.
  DateTime? get nextDueAt {
    DateTime? next;
    for (final card in _cards.values) {
      if (next == null || card.dueAt.isBefore(next)) next = card.dueAt;
    }
    return next;
  }

  /// Reviews [character] with [quality] and returns a new deck.
  ///
  /// Unknown characters are ignored, which keeps imported progress safe when
  /// the character set changes between releases.
  SrsDeck review(String character, int quality, DateTime now) {
    final card = _cards[character];
    if (card == null) return this;
    return SrsDeck([
      for (final entry in _cards.values)
        if (entry.character == character) entry.review(quality, now) else entry,
    ]);
  }
}
