import 'package:exam_protocol/exam_protocol.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import 'custom_symbols.dart';

/// Content families shown in calibration notes.
enum SpeedContentType {
  /// A–Z letters.
  letters,

  /// Full ITU five-element digits.
  fullDigits,

  /// Vietnamese abbreviated digits ("số tắt").
  abbreviatedDigits,

  /// Letters and digits together.
  mixed,

  /// Punctuation only.
  punctuation,

  /// Learner-defined symbols only.
  custom,
}

/// Calibration for a concrete bản điện, including its framing markers.
SpeedCalibration calibrationForBanDien(
  BanDien dien, {
  Set<String> slowSignals = const {},
  double slowSignalPercent = 0,
}) {
  if (!dien.hasContent) return SpeedCalibration.paris;
  return calibrationForText(
    dien.playable,
    alphabet: dien.alphabet,
    slowSignals: slowSignals,
    slowSignalPercent: slowSignalPercent,
  );
}

/// Calibration for a generated content pool.
///
/// [groups] and [groupSize] keep framing markers and group gaps weighted as
/// they will be in the real message.
SpeedCalibration calibrationForContent({
  required MessageKind kind,
  required NumeralStyle numeralStyle,
  Map<String, String> customSymbols = const {},
  int groups = 50,
  int groupSize = 5,
  Set<String> slowSignals = const {},
  double slowSignalPercent = 0,
  bool includeFraming = true,
  String customAlphabet = '',
}) {
  final alphabet = alphabetFor(numeralStyle, customSymbols: customSymbols);
  return calibrationForMessageConfig(
    MessageConfig(
      groups: groups,
      groupSize: groupSize,
      kind: kind,
      customAlphabet: customAlphabet,
    ),
    alphabet: alphabet,
    slowSignals: slowSignals,
    slowSignalPercent: slowSignalPercent,
    includeFraming: includeFraming,
  );
}

/// Calibration for a LAN exam.
///
/// Exams generate mixed letters and digits and are played with the usual
/// `=` / `+` framing by the server.
SpeedCalibration calibrationForExam(ExamSpec exam) => calibrationForContent(
  kind: MessageKind.mixed,
  numeralStyle: exam.numeralStyle,
  groups: exam.groups,
  groupSize: exam.groupSize,
);

/// Calibration for the effective pace when Farnsworth spacing is active.
///
/// Farnsworth stretches gaps until the overall pace reaches
/// [farnsworthWpm], but it never shortens a message whose natural content
/// timing is already slower (for example dense digits or slowed signals).
SpeedCalibration calibrationForFarnsworth(
  SpeedCalibration base, {
  required double wpm,
  required double? farnsworthWpm,
}) {
  if (farnsworthWpm == null || farnsworthWpm >= wpm) return base;
  final targetUnits = 10 * wpm / farnsworthWpm;
  return targetUnits > base.unitsPerCharacter
      ? SpeedCalibration(targetUnits)
      : base;
}

/// Maps a generated content kind to the calibration note label.
SpeedContentType contentTypeFor(MessageKind kind, NumeralStyle numeralStyle) {
  return switch (kind) {
    MessageKind.letters => SpeedContentType.letters,
    MessageKind.digits =>
      numeralStyle == NumeralStyle.abbreviated
          ? SpeedContentType.abbreviatedDigits
          : SpeedContentType.fullDigits,
    MessageKind.mixed => SpeedContentType.mixed,
    MessageKind.punctuation => SpeedContentType.punctuation,
    MessageKind.full => SpeedContentType.mixed,
    MessageKind.custom => SpeedContentType.custom,
  };
}

/// Classifies typed transmission text (without framing markers) by content.
SpeedContentType classifyTextContent(
  String body, {
  NumeralStyle numeralStyle = NumeralStyle.full,
}) {
  final text = stripVietnameseDiacritics(body).toUpperCase();
  final hasLetters = RegExp('[A-Z]').hasMatch(text);
  final hasDigits = RegExp('[0-9]').hasMatch(text);
  final hasPunctuation = RegExp(r'[^A-Z0-9\s]').hasMatch(text);
  if ((hasLetters && hasDigits) ||
      (hasLetters && hasPunctuation) ||
      (hasDigits && hasPunctuation)) {
    return SpeedContentType.mixed;
  }
  if (hasDigits) {
    return numeralStyle == NumeralStyle.abbreviated
        ? SpeedContentType.abbreviatedDigits
        : SpeedContentType.fullDigits;
  }
  if (hasLetters) return SpeedContentType.letters;
  if (hasPunctuation) return SpeedContentType.punctuation;
  return SpeedContentType.mixed;
}

/// Formats [wpm] with a content-aware calibration in [unit].
String formatCalibratedSpeed(
  double wpm, {
  required SpeedCalibration calibration,
  SpeedUnit unit = SpeedUnit.charactersPerMinute,
  bool english = false,
}) {
  return formatSpeed(
    wpm,
    unit: unit,
    english: english,
    cpmPerWpm: calibration.cpmPerWpm,
  );
}
