/// Speed helpers shared by the training, self-test and exam screens.
library;

/// Number of Morse characters in one standard PARIS word.
const int morseCharactersPerWord = 5;

/// Unit used when a speed is shown to the learner.
enum SpeedUnit {
  /// Characters per minute, the default (`20 WPM` → `100 chữ/phút`).
  charactersPerMinute('cpm'),

  /// Words per minute, the PARIS standard.
  wordsPerMinute('wpm');

  const SpeedUnit(this.storageName);

  /// Value persisted in the learner profile.
  final String storageName;

  /// Reads a persisted unit, falling back to characters per minute.
  static SpeedUnit fromName(String? name) {
    return switch (name) {
      'wpm' => SpeedUnit.wordsPerMinute,
      _ => SpeedUnit.charactersPerMinute,
    };
  }
}

/// Characters (letters, digits and punctuation) sent per minute at [wpm].
int charactersPerMinute(double wpm) => (wpm * morseCharactersPerWord).round();

/// Multiplier between WPM and the displayed [unit].
double speedUnitScale(SpeedUnit unit) {
  return unit == SpeedUnit.wordsPerMinute
      ? 1
      : morseCharactersPerWord.toDouble();
}

/// Suffix used by sliders and compact labels, e.g. ` WPM` or ` chữ/phút`.
String speedUnitSuffix(SpeedUnit unit, {bool english = false}) {
  return switch (unit) {
    SpeedUnit.wordsPerMinute => ' WPM',
    SpeedUnit.charactersPerMinute => english ? ' characters/min' : ' chữ/phút',
  };
}

/// Speed label in the learner's chosen unit, e.g. `100 chữ/phút`.
String formatSpeed(
  double wpm, {
  SpeedUnit unit = SpeedUnit.charactersPerMinute,
  bool english = false,
}) {
  final value = (wpm * speedUnitScale(unit)).round();
  return '$value${speedUnitSuffix(unit, english: english)}';
}

/// Short characters-per-minute label, e.g. `100 chữ/phút`.
String formatCharactersPerMinute(double wpm) =>
    '${charactersPerMinute(wpm)} chữ/phút';

/// A speed delta or range in the chosen unit, e.g. `2 WPM` or `10–15 chữ/phút`.
String formatSpeedAmount(
  double low,
  double high, {
  SpeedUnit unit = SpeedUnit.charactersPerMinute,
  bool english = false,
}) {
  final scale = speedUnitScale(unit);
  final suffix = speedUnitSuffix(unit, english: english);
  final from = (low * scale).round();
  final to = (high * scale).round();
  return from == to ? '$from$suffix' : '$from–$to$suffix';
}
