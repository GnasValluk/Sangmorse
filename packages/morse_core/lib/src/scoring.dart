/// Scoring and error analysis for Morse reception exercises.
library;

import 'dart:math' as math;

import 'alphabet.dart';

/// Scoring options.
final class ScoringConfig {
  /// Creates a scoring configuration.
  const ScoringConfig({this.passThreshold = 0.9});

  /// Accuracy needed to pass (0..1).
  final double passThreshold;
}

/// Normalizes text before scoring.
///
/// Uppercases, strips Vietnamese diacritics, collapses whitespace, and turns
/// unsupported characters into `?`.
String normalizeForScoring(
  String text, {
  MorseAlphabet alphabet = MorseAlphabet.itu,
}) {
  final normalized = stripVietnameseDiacritics(text).toUpperCase();
  final buffer = StringBuffer();
  var pendingSpace = false;

  for (final rune in normalized.runes) {
    final char = String.fromCharCode(rune);
    if (RegExp(r'\s').hasMatch(char)) {
      if (buffer.isNotEmpty) pendingSpace = true;
      continue;
    }
    if (pendingSpace) {
      buffer.write(' ');
      pendingSpace = false;
    }
    buffer.write(alphabet.supports(char) ? char : '?');
  }

  return buffer.toString();
}

/// Optimal-string-alignment Damerau-Levenshtein distance.
///
/// Counts insertions, deletions, substitutions and adjacent transpositions.
int damerauLevenshteinDistance(String a, String b) {
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  if (a == b) return 0;

  final n = a.length;
  final m = b.length;
  var previousPrevious = List<int>.filled(m + 1, 0);
  var previous = List<int>.generate(m + 1, (j) => j);

  for (var i = 1; i <= n; i++) {
    final current = List<int>.filled(m + 1, 0);
    current[0] = i;
    for (var j = 1; j <= m; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      current[j] = math.min(
        math.min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + cost,
      );
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        current[j] = math.min(current[j], previousPrevious[j - 2] + 1);
      }
    }
    previousPrevious = previous;
    previous = current;
  }

  return previous[m];
}

/// Kind of one character-level diff segment.
enum DiffKind {
  /// Expected and typed character are the same.
  match,

  /// Expected character was typed as a different one.
  substitution,

  /// Expected character was not typed.
  missing,

  /// Extra character was typed.
  extra,

  /// Two adjacent characters were typed in the wrong order.
  transposition,
}

/// One aligned piece of a character-by-character diff.
///
/// A [DiffKind.transposition] segment carries two characters on each side;
/// every other kind carries exactly one character, or none for the missing
/// side of an [DiffKind.extra] segment.
final class DiffSegment {
  /// Creates a diff segment.
  const DiffSegment({
    required this.kind,
    required this.expected,
    required this.input,
  });

  /// What happened at this position.
  final DiffKind kind;

  /// Expected characters; empty for an extra input.
  final String expected;

  /// Typed characters; empty for a missing answer character.
  final String input;

  @override
  String toString() => 'DiffSegment(${kind.name}: $expected -> $input)';
}

/// Aligns [input] against [answer] and returns the edit operations in reading
/// order, using the same normalization and OSA algorithm as [score].
///
/// The result is intended for showing character-level feedback: matches keep
/// their place, substitutions show both characters, missing and extra
/// characters are marked on the side where they occurred.
List<DiffSegment> diffCharacters(
  String answer,
  String input, {
  MorseAlphabet alphabet = MorseAlphabet.itu,
}) {
  final normalizedAnswer = normalizeForScoring(answer, alphabet: alphabet);
  final normalizedInput = normalizeForScoring(input, alphabet: alphabet);
  return List.unmodifiable(
    _align(normalizedAnswer, normalizedInput).operations,
  );
}

/// Score for one group of characters.
final class GroupScore {
  /// Creates a group score.
  const GroupScore({
    required this.index,
    required this.answer,
    required this.input,
    required this.accuracy,
    required this.editDistance,
  });

  /// Zero-based group index.
  final int index;

  /// Expected group.
  final String answer;

  /// Typed group.
  final String input;

  /// Accuracy in 0..1.
  final double accuracy;

  /// Edit distance for the group.
  final int editDistance;

  @override
  String toString() =>
      'GroupScore($index: $answer vs $input, ${(accuracy * 100).round()}%)';
}

/// Full scoring report for one attempt.
final class ScoreReport {
  /// Creates a score report.
  const ScoreReport({
    required this.answer,
    required this.input,
    required this.editDistance,
    required this.accuracy,
    required this.score,
    required this.passed,
    required this.correctCharacters,
    required this.substitutions,
    required this.missing,
    required this.extra,
    required this.transpositions,
    required this.confusion,
    required this.groups,
  });

  /// Normalized expected answer.
  final String answer;

  /// Normalized typed input.
  final String input;

  /// Edit distance between [answer] and [input].
  final int editDistance;

  /// Accuracy in 0..1.
  final double accuracy;

  /// Rounded percentage 0..100.
  final int score;

  /// Whether [accuracy] meets the configured threshold.
  final bool passed;

  /// Characters that matched exactly.
  final int correctCharacters;

  /// Wrong characters.
  final int substitutions;

  /// Characters missing from the input.
  final int missing;

  /// Extra characters typed.
  final int extra;

  /// Adjacent transpositions.
  final int transpositions;

  /// Confusion counts, e.g. `Q->Y`, `A->∅` (missing), `∅->B` (extra).
  final Map<String, int> confusion;

  /// Per-group breakdown; empty when the answer has one group.
  final List<GroupScore> groups;

  /// Length of the expected answer.
  int get answerLength => answer.length;
}

/// Scores [input] against [answer].
ScoreReport score(
  String answer,
  String input, {
  ScoringConfig config = const ScoringConfig(),
  MorseAlphabet alphabet = MorseAlphabet.itu,
}) {
  final normalizedAnswer = normalizeForScoring(answer, alphabet: alphabet);
  final normalizedInput = normalizeForScoring(input, alphabet: alphabet);
  final alignment = _align(normalizedAnswer, normalizedInput);

  final denominator = math.max(normalizedAnswer.length, 1);
  final accuracy = (1 - alignment.distance / denominator).clamp(0.0, 1.0);

  final answerGroups = normalizedAnswer.isEmpty
      ? <String>[]
      : normalizedAnswer.split(' ');
  final inputGroups = normalizedInput.isEmpty
      ? <String>[]
      : normalizedInput.split(' ');
  final groupScores = <GroupScore>[];
  if (answerGroups.length > 1 || inputGroups.length > 1) {
    final count = math.max(answerGroups.length, inputGroups.length);
    for (var i = 0; i < count; i++) {
      final expected = i < answerGroups.length ? answerGroups[i] : '';
      final actual = i < inputGroups.length ? inputGroups[i] : '';
      final distance = damerauLevenshteinDistance(expected, actual);
      final groupDenominator = math.max(expected.length, 1);
      groupScores.add(
        GroupScore(
          index: i,
          answer: expected,
          input: actual,
          accuracy: (1 - distance / groupDenominator).clamp(0.0, 1.0),
          editDistance: distance,
        ),
      );
    }
  }

  return ScoreReport(
    answer: normalizedAnswer,
    input: normalizedInput,
    editDistance: alignment.distance,
    accuracy: accuracy,
    score: (accuracy * 100).round(),
    passed: accuracy >= config.passThreshold,
    correctCharacters: alignment.matches,
    substitutions: alignment.substitutions,
    missing: alignment.deletions,
    extra: alignment.insertions,
    transpositions: alignment.transpositions,
    confusion: Map.unmodifiable(alignment.confusion),
    groups: List.unmodifiable(groupScores),
  );
}

final class _Alignment {
  const _Alignment({
    required this.distance,
    required this.matches,
    required this.substitutions,
    required this.deletions,
    required this.insertions,
    required this.transpositions,
    required this.confusion,
    required this.operations,
  });

  final int distance;
  final int matches;
  final int substitutions;
  final int deletions;
  final int insertions;
  final int transpositions;
  final Map<String, int> confusion;

  /// Edit operations in reading order.
  final List<DiffSegment> operations;
}

_Alignment _align(String a, String b) {
  final n = a.length;
  final m = b.length;
  final d = List<List<int>>.generate(n + 1, (_) => List<int>.filled(m + 1, 0));

  for (var i = 0; i <= n; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= m; j++) {
    d[0][j] = j;
  }

  for (var i = 1; i <= n; i++) {
    for (var j = 1; j <= m; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var best = math.min(
        math.min(d[i - 1][j] + 1, d[i][j - 1] + 1),
        d[i - 1][j - 1] + cost,
      );
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        best = math.min(best, d[i - 2][j - 2] + 1);
      }
      d[i][j] = best;
    }
  }

  var matches = 0;
  var substitutions = 0;
  var deletions = 0;
  var insertions = 0;
  var transpositions = 0;
  final confusion = <String, int>{};
  final reversedOperations = <DiffSegment>[];

  void confuse(String key) {
    confusion[key] = (confusion[key] ?? 0) + 1;
  }

  var i = n;
  var j = m;
  while (i > 0 || j > 0) {
    if (i > 0 && j > 0 && a[i - 1] == b[j - 1] && d[i][j] == d[i - 1][j - 1]) {
      matches++;
      reversedOperations.add(
        DiffSegment(kind: DiffKind.match, expected: a[i - 1], input: b[j - 1]),
      );
      i--;
      j--;
      continue;
    }
    if (i > 1 &&
        j > 1 &&
        a[i - 1] == b[j - 2] &&
        a[i - 2] == b[j - 1] &&
        d[i][j] == d[i - 2][j - 2] + 1) {
      transpositions++;
      confuse('${a[i - 2]}${a[i - 1]}->${b[j - 2]}${b[j - 1]}');
      reversedOperations.add(
        DiffSegment(
          kind: DiffKind.transposition,
          expected: a.substring(i - 2, i),
          input: b.substring(j - 2, j),
        ),
      );
      i -= 2;
      j -= 2;
      continue;
    }
    if (i > 0 && j > 0 && d[i][j] == d[i - 1][j - 1] + 1) {
      substitutions++;
      confuse('${a[i - 1]}->${b[j - 1]}');
      reversedOperations.add(
        DiffSegment(
          kind: DiffKind.substitution,
          expected: a[i - 1],
          input: b[j - 1],
        ),
      );
      i--;
      j--;
      continue;
    }
    if (i > 0 && d[i][j] == d[i - 1][j] + 1) {
      deletions++;
      confuse('${a[i - 1]}->∅');
      reversedOperations.add(
        DiffSegment(kind: DiffKind.missing, expected: a[i - 1], input: ''),
      );
      i--;
      continue;
    }
    if (j > 0 && d[i][j] == d[i][j - 1] + 1) {
      insertions++;
      confuse('∅->${b[j - 1]}');
      reversedOperations.add(
        DiffSegment(kind: DiffKind.extra, expected: '', input: b[j - 1]),
      );
      j--;
      continue;
    }
    // Defensive fallback; should be unreachable.
    i = i > 0 ? i - 1 : 0;
    j = j > 0 ? j - 1 : 0;
  }

  return _Alignment(
    distance: d[n][m],
    matches: matches,
    substitutions: substitutions,
    deletions: deletions,
    insertions: insertions,
    transpositions: transpositions,
    confusion: confusion,
    operations: reversedOperations.reversed.toList(growable: false),
  );
}
