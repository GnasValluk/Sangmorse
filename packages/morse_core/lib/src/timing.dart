/// ITU-R M.1677 timing, including Farnsworth spacing.
library;

import 'dart:math' as math;

import 'alphabet.dart';
import 'encoding.dart';

/// Converts WPM (PARIS standard) to the dot unit duration in milliseconds.
double unitMillisForWpm(double wpm) => 1200 / wpm;

/// Converts WPM to characters per minute (`CPM = WPM * 5`).
double wpmToCpm(double wpm) => wpm * 5;

/// Converts characters per minute to WPM (`WPM = CPM / 5`).
double cpmToWpm(double cpm) => cpm / 5;

/// Timing configuration for a Morse message.
final class TimingConfig {
  /// Creates a timing configuration.
  ///
  /// [wpm] is the character speed. When [farnsworthWpm] is set and lower than
  /// [wpm], dot/dash and intra-character timing stay at [wpm] while extra
  /// silence is inserted between characters and groups.
  TimingConfig({
    required this.wpm,
    this.farnsworthWpm,
    this.includeTrailingWordGap = true,
    this.slowSignals = const {},
    this.slowSignalPercent = 0,
  }) {
    if (wpm <= 0 || wpm > 100) {
      throw ArgumentError.value(wpm, 'wpm', 'must be in (0, 100]');
    }
    final effective = farnsworthWpm;
    if (effective != null && (effective <= 0 || effective > wpm)) {
      throw ArgumentError.value(
        effective,
        'farnsworthWpm',
        'must be in (0, wpm]',
      );
    }
    if (slowSignalPercent < 0 || slowSignalPercent > 80) {
      throw ArgumentError.value(
        slowSignalPercent,
        'slowSignalPercent',
        'must be in [0, 80]',
      );
    }
  }

  /// Character (sound) speed in WPM.
  final double wpm;

  /// Effective Farnsworth speed in WPM; `null` disables Farnsworth spacing.
  final double? farnsworthWpm;

  /// Whether the schedule ends with a 7-unit word gap.
  final bool includeTrailingWordGap;

  /// Characters whose own keying is stretched by [slowSignalPercent].
  ///
  /// The opening `=` and closing `+` markers are the defaults used by the app,
  /// but any character in the active alphabet may be listed.
  final Set<String> slowSignals;

  /// Extra keying time for [slowSignals], in percent (`0`–`80`).
  ///
  /// `50` makes the symbol take 1.5 times its normal duration. Gaps between
  /// characters are never stretched.
  final double slowSignalPercent;

  /// Effective speed in WPM.
  double get effectiveWpm => farnsworthWpm ?? wpm;

  /// Whether Farnsworth spacing is active.
  bool get isFarnsworth => farnsworthWpm != null && farnsworthWpm! < wpm;

  /// Duration multiplier for [character], or `1` when it is not slowed.
  double keyingScaleFor(String? character) {
    if (character == null || slowSignalPercent == 0) return 1;
    final symbol = stripVietnameseDiacritics(character).toUpperCase();
    if (!slowSignals.contains(symbol) && !slowSignals.contains(character)) {
      return 1;
    }
    return 1 + slowSignalPercent / 100;
  }

  /// Dot unit duration in milliseconds.
  double get unitMillis => unitMillisForWpm(wpm);

  /// Character rate in characters per minute.
  double get cpm => wpmToCpm(wpm);

  @override
  String toString() =>
      'TimingConfig(wpm: $wpm, farnsworthWpm: $farnsworthWpm, '
      'trailingWordGap: $includeTrailingWordGap)';
}

/// One timed segment on the playback timeline.
final class MorseSegment {
  /// Creates a segment.
  const MorseSegment({
    required this.on,
    required this.duration,
    required this.kind,
    this.character,
    this.pattern,
    this.characterIndex,
  });

  /// Whether the tone is on.
  final bool on;

  /// Exact segment duration.
  final Duration duration;

  /// Segment kind.
  final MorseElementKind kind;

  /// Owning character for marks.
  final String? character;

  /// Morse pattern of the owning character for marks.
  final String? pattern;

  /// Owning character index for marks.
  final int? characterIndex;

  @override
  String toString() =>
      'MorseSegment(${on ? 'on' : 'off'}, ${duration.inMilliseconds}ms, ${kind.name})';
}

/// Result of scheduling a message.
final class ScheduleResult {
  /// Creates a schedule result.
  const ScheduleResult({
    required this.segments,
    required this.totalDuration,
    required this.characterCount,
    required this.characterWpm,
    required this.effectiveWpm,
    required this.spacingFactor,
    required this.config,
  });

  /// Timed segments in playback order.
  final List<MorseSegment> segments;

  /// Sum of all segment durations.
  final Duration totalDuration;

  /// Number of encoded characters.
  final int characterCount;

  /// Character (sound) speed in WPM.
  final double characterWpm;

  /// Measured effective speed in WPM.
  final double effectiveWpm;

  /// Ratio of inserted gaps to nominal gaps (1.0 = no Farnsworth).
  final double spacingFactor;

  /// Configuration used to build the schedule.
  final TimingConfig config;

  /// Total duration in milliseconds.
  double get totalMillis => totalDuration.inMicroseconds / 1000;

  /// Actual characters transmitted per minute.
  ///
  /// Unlike nominal `WPM * 5`, this measures the real schedule duration, so it
  /// is accurate for digits, abbreviations and mixed messages as well.
  double get effectiveCpm => effectiveWpm * 5;

  /// Only key-down segments.
  Iterable<MorseSegment> get marks => segments.where((s) => s.on);

  /// Only key-up segments.
  Iterable<MorseSegment> get gaps => segments.where((s) => !s.on);
}

/// Builds a timeline from encoded [elements] using ITU timing.
///
/// PARIS at 20 WPM therefore lasts exactly 3000 ms, including the trailing
/// 7-unit word gap. With Farnsworth enabled the surplus silence is distributed
/// across character/word gaps in a 3:7 ratio and corrected for the real number
/// of gaps, so the measured effective speed matches [TimingConfig.effectiveWpm].
ScheduleResult schedule(List<MorseElement> elements, TimingConfig config) {
  if (elements.isEmpty) {
    return ScheduleResult(
      segments: const [],
      totalDuration: Duration.zero,
      characterCount: 0,
      characterWpm: config.wpm,
      effectiveWpm: config.effectiveWpm,
      spacingFactor: 1,
      config: config,
    );
  }

  final timed = <_Piece>[];
  var characters = 0;
  final seenCharacters = <int>{};
  var characterGaps = 0;
  var wordGaps = 0;

  void addPiece(MorseElement element, double millis) {
    timed.add(_Piece(element, millis));
    if (element.characterIndex != null) {
      seenCharacters.add(element.characterIndex!);
    }
    switch (element.kind) {
      case MorseElementKind.characterGap:
        characterGaps++;
      case MorseElementKind.wordGap:
        wordGaps++;
      case MorseElementKind.dot:
      case MorseElementKind.dash:
      case MorseElementKind.intraGap:
        break;
    }
  }

  final unit = config.unitMillis;
  String? activeCharacter;
  for (final element in elements) {
    if (element.character != null) activeCharacter = element.character;
    final units = switch (element.kind) {
      MorseElementKind.dot || MorseElementKind.intraGap => 1.0,
      MorseElementKind.dash || MorseElementKind.characterGap => 3.0,
      MorseElementKind.wordGap => 7.0,
    };
    // Only the symbol itself (marks and its internal gaps) is slowed. The
    // character and word gaps keep the real speed so groups stay separated.
    final slowed =
        element.kind == MorseElementKind.characterGap ||
            element.kind == MorseElementKind.wordGap
        ? 1.0
        : config.keyingScaleFor(activeCharacter);
    addPiece(element, units * unit * slowed);
  }

  final endsWithWordGap = elements.last.kind == MorseElementKind.wordGap;
  if (config.includeTrailingWordGap && !endsWithWordGap) {
    addPiece(const MorseElement(kind: MorseElementKind.wordGap), 7 * unit);
  }

  characters = seenCharacters.length;

  final baseTotal = timed.fold<double>(0, (sum, piece) => sum + piece.millis);
  var spacingFactor = 1.0;
  if (config.isFarnsworth && characters > 0) {
    // Farnsworth can only add silence: compare the real base duration of this
    // message with the target duration implied by the effective speed.
    final targetTotal = characters * 12000 / config.effectiveWpm;
    final totalSurplus = math.max(0.0, targetTotal - baseTotal);
    final weight = 3 * characterGaps + 7 * wordGaps;
    if (weight > 0 && totalSurplus > 0) {
      final unitExtra = totalSurplus / weight;
      for (var i = 0; i < timed.length; i++) {
        final piece = timed[i];
        final extra = switch (piece.element.kind) {
          MorseElementKind.characterGap => 3 * unitExtra,
          MorseElementKind.wordGap => 7 * unitExtra,
          _ => 0.0,
        };
        if (extra != 0) {
          timed[i] = piece.withExtra(extra);
        }
      }
      final stretchedGap = timed.firstWhere(
        (p) =>
            p.element.kind == MorseElementKind.characterGap ||
            p.element.kind == MorseElementKind.wordGap,
        orElse: () => timed.last,
      );
      final nominalUnits =
          stretchedGap.element.kind == MorseElementKind.characterGap
          ? 3.0
          : 7.0;
      spacingFactor = stretchedGap.millis / (nominalUnits * unit);
    }
  }

  final totalMicros = timed.fold<int>(
    0,
    (sum, piece) => sum + (piece.millis * 1000).round(),
  );

  final segments = <MorseSegment>[
    for (final piece in timed)
      MorseSegment(
        on: piece.element.isMark,
        duration: Duration(microseconds: (piece.millis * 1000).round()),
        kind: piece.element.kind,
        character: piece.element.character,
        pattern: piece.element.pattern,
        characterIndex: piece.element.characterIndex,
      ),
  ];

  final totalMillis = totalMicros / 1000;
  final measuredEffective = totalMillis > 0 && characters > 0
      ? characters * 12000 / totalMillis
      : config.effectiveWpm;

  return ScheduleResult(
    segments: List.unmodifiable(segments),
    totalDuration: Duration(microseconds: totalMicros),
    characterCount: characters,
    characterWpm: config.wpm,
    effectiveWpm: measuredEffective,
    spacingFactor: spacingFactor,
    config: config,
  );
}

/// Convenience wrapper: encode [text] and schedule it.
ScheduleResult scheduleText(
  String text,
  TimingConfig config, {
  MorseAlphabet alphabet = MorseAlphabet.itu,
}) {
  return schedule(encode(text, alphabet: alphabet), config);
}

/// Start time of [characterIndex] on the [schedule] timeline.
///
/// The returned duration is the end of the gap that precedes the character,
/// i.e. the moment its first mark starts. Returns `null` when the schedule does
/// not contain that character index.
Duration? characterStartTime(ScheduleResult schedule, int characterIndex) {
  if (characterIndex < 0) return null;
  var elapsed = Duration.zero;
  for (final segment in schedule.segments) {
    if (segment.characterIndex == characterIndex) return elapsed;
    elapsed += segment.duration;
  }
  return null;
}

final class _Piece {
  const _Piece(this.element, this.millis);

  final MorseElement element;
  final double millis;

  _Piece withExtra(double extra) => _Piece(element, millis + extra);
}

/// Formats a duration as `m:ss.mmm` for logs and diagnostics.
String formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  final millis = duration.inMilliseconds
      .remainder(1000)
      .toString()
      .padLeft(3, '0');
  return '$minutes:$seconds.$millis';
}

/// Rounds a duration to the nearest millisecond (diagnostics only).
Duration roundToMillisecond(Duration duration) {
  final millis = (duration.inMicroseconds / 1000).round();
  return Duration(milliseconds: math.max(0, millis));
}
