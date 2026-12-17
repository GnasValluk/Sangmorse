/// Speed helpers shared by the training, self-test and exam screens.
library;

/// Number of Morse characters in one standard PARIS word.
const double morseCharactersPerWord = 5;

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
///
/// [cpmPerWpm] defaults to the PARIS standard (`5`). Pass a content-aware
/// calibration for message types whose average Morse timing differs.
int charactersPerMinute(
  double wpm, {
  double cpmPerWpm = morseCharactersPerWord,
}) => (wpm * cpmPerWpm).round();

/// Multiplier between WPM and the displayed [unit].
///
/// [cpmPerWpm] defaults to the PARIS standard (`5`). Pass a content-aware
/// calibration when showing real characters per minute.
double speedUnitScale(
  SpeedUnit unit, {
  double cpmPerWpm = morseCharactersPerWord,
}) {
  return unit == SpeedUnit.wordsPerMinute ? 1 : cpmPerWpm;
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
  double cpmPerWpm = morseCharactersPerWord,
}) {
  final value = (wpm * speedUnitScale(unit, cpmPerWpm: cpmPerWpm)).round();
  return '$value${speedUnitSuffix(unit, english: english)}';
}

/// Short characters-per-minute label, e.g. `100 chữ/phút`.
String formatCharactersPerMinute(
  double wpm, {
  double cpmPerWpm = morseCharactersPerWord,
}) => '${charactersPerMinute(wpm, cpmPerWpm: cpmPerWpm)} chữ/phút';

/// A speed delta or range in the chosen unit, e.g. `2 WPM` or `10–15 chữ/phút`.
String formatSpeedAmount(
  double low,
  double high, {
  SpeedUnit unit = SpeedUnit.charactersPerMinute,
  bool english = false,
  double cpmPerWpm = morseCharactersPerWord,
}) {
  final scale = speedUnitScale(unit, cpmPerWpm: cpmPerWpm);
  final suffix = speedUnitSuffix(unit, english: english);
  final from = (low * scale).round();
  final to = (high * scale).round();
  return from == to ? '$from$suffix' : '$from–$to$suffix';
}
