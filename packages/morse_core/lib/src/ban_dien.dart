/// Bản điện formatting for Vietnamese Morse training.
///
/// A complete bản điện always starts with `=` (`-...-`, read
/// "tà tịch tịch tịch tà") and ends with `+` (`.-.-.`, read
/// "tịch tà tịch tà tịch"). Groups contain exactly [groupSize] characters,
/// five by convention.
library;

import 'alphabet.dart';

/// How digits are encoded.
enum NumeralStyle {
  /// Full ITU five-element digits (`0` = `-----`, …).
  full('Số đầy đủ'),

  /// Abbreviated digits used in Vietnamese training (`0` = `-`, …).
  abbreviated('Số tắt');

  const NumeralStyle(this.label);

  /// Vietnamese label for controls.
  final String label;

  /// Parses a persisted or wire value, falling back to [full].
  static NumeralStyle fromName(String? name) {
    return switch (name) {
      'abbreviated' => abbreviated,
      _ => full,
    };
  }
}

/// Opening marker of a bản điện.
const String banDienStart = '=';

/// Closing marker of a bản điện.
const String banDienEnd = '+';

/// Human readable reading of the opening marker.
const String banDienStartReading = 'tà tịch tịch tịch tà';

/// Human readable reading of the closing marker.
const String banDienEndReading = 'tịch tà tịch tà tịch';

/// Removes the `=`/`+` framing markers that a learner may type by habit.
///
/// Only markers at the two ends are removed; a `+` inside the body is kept.
String stripBanDienFraming(String input) {
  var text = input.trim();
  if (text.startsWith(banDienStart)) {
    text = text.substring(banDienStart.length).trimLeft();
  }
  if (text.endsWith(banDienEnd)) {
    text = text.substring(0, text.length - banDienEnd.length).trimRight();
  }
  return text;
}

/// A parsed bản điện: the body between the `=` and `+` markers.
final class BanDien {
  /// Creates a bản điện from an already clean [body].
  const BanDien({
    required this.body,
    this.groupSize = 5,
    this.numeralStyle = NumeralStyle.full,
  });

  /// Parses free-form [input] without regrouping it.
  ///
  /// Markers typed by the learner are removed, unsupported characters are
  /// dropped and whitespace is collapsed. Group boundaries are preserved so the
  /// UI can warn about groups that are not [groupSize] characters long.
  factory BanDien.fromInput(
    String input, {
    int groupSize = 5,
    NumeralStyle numeralStyle = NumeralStyle.full,
  }) {
    return BanDien(
      body: cleanBody(input),
      groupSize: groupSize,
      numeralStyle: numeralStyle,
    );
  }

  /// Creates a bản điện from a generated message.
  factory BanDien.fromGenerated(
    String message, {
    int groupSize = 5,
    NumeralStyle numeralStyle = NumeralStyle.full,
  }) {
    return BanDien.fromInput(
      message,
      groupSize: groupSize,
      numeralStyle: numeralStyle,
    );
  }

  /// Normalizes [input] and optionally regroups it into blocks of [groupSize].
  ///
  /// This is idempotent: calling it twice returns the same body.
  static BanDien normalize(
    String input, {
    int groupSize = 5,
    NumeralStyle numeralStyle = NumeralStyle.full,
    bool regroup = true,
  }) {
    final parsed = BanDien.fromInput(
      input,
      groupSize: groupSize,
      numeralStyle: numeralStyle,
    );
    if (!regroup) return parsed;
    return parsed.regrouped();
  }

  /// Character count of one group.
  final int groupSize;

  /// Body without the `=` and `+` markers.
  final String body;

  /// Digit style used for previews and encoding.
  final NumeralStyle numeralStyle;

  /// The alphabet matching [numeralStyle].
  MorseAlphabet get alphabet => numeralStyle == NumeralStyle.abbreviated
      ? MorseAlphabet.abbreviatedNumerals
      : MorseAlphabet.itu;

  /// Whether the body contains at least one supported character.
  bool get hasContent => body.isNotEmpty;

  /// Groups separated by whitespace.
  List<String> get groups => body.isEmpty ? const [] : body.split(' ');

  /// Total number of characters across all groups.
  int get wordCount => groups.fold(0, (sum, group) => sum + group.length);

  /// Whether every group has exactly [groupSize] characters.
  bool get allGroupsValid =>
      groups.isNotEmpty && groups.every((group) => group.length == groupSize);

  /// Human readable counter, e.g. `10 từ · 2 nhóm · 5 từ/nhóm`.
  String get summary =>
      '$wordCount từ · ${groups.length} nhóm · $groupSize từ/nhóm';

  /// Audio text with the opening and closing markers.
  String get playable => body.isEmpty ? '' : '$banDienStart $body $banDienEnd';

  /// Alias used by audio code.
  String get framed => playable;

  /// Text that should be compared when scoring; markers are not scored.
  String get scoringTarget => body;

  /// Returns a copy with a different [body].
  BanDien withBody(String newBody) => BanDien(
    body: cleanBody(newBody),
    groupSize: groupSize,
    numeralStyle: numeralStyle,
  );

  /// Returns a copy using [style].
  BanDien withNumeralStyle(NumeralStyle style) =>
      BanDien(body: body, groupSize: groupSize, numeralStyle: style);

  /// Regroups the body into blocks of [groupSize] characters.
  BanDien regrouped() {
    if (body.isEmpty) return this;
    final collapsed = body.replaceAll(' ', '');
    final buffer = StringBuffer();
    for (var i = 0; i < collapsed.length; i++) {
      if (i > 0 && i % groupSize == 0) buffer.write(' ');
      buffer.write(collapsed[i]);
    }
    return BanDien(
      body: buffer.toString(),
      groupSize: groupSize,
      numeralStyle: numeralStyle,
    );
  }

  /// Removes markers, diacritics and unsupported characters from [input].
  static String cleanBody(String input) {
    var normalized = stripVietnameseDiacritics(input).toUpperCase();

    // Learners often paste the whole bản điện including its markers.
    normalized = normalized
        .replaceAll(banDienStart, ' ')
        .replaceAll(banDienEnd, ' ');

    final tokens = normalized
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty);

    final cleaned = <String>[];
    for (final token in tokens) {
      final buffer = StringBuffer();
      for (final rune in token.runes) {
        final char = String.fromCharCode(rune);
        if (MorseAlphabet.itu.supports(char)) buffer.write(char);
      }
      if (buffer.isNotEmpty) cleaned.add(buffer.toString());
    }
    return cleaned.join(' ');
  }

  @override
  bool operator ==(Object other) {
    return other is BanDien &&
        other.body == body &&
        other.groupSize == groupSize &&
        other.numeralStyle == numeralStyle;
  }

  @override
  int get hashCode => Object.hash(body, groupSize, numeralStyle);

  @override
  String toString() =>
      'BanDien(body: $body, groupSize: $groupSize, style: ${numeralStyle.name})';
}
