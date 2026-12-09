import 'package:morse_core/morse_core.dart';

import 'custom_symbols.dart';

/// Content options for the "random transmission" button.
///
/// Short and long numbers differ only in the digit alphabet: abbreviated
/// digits ("số tắt") versus full ITU digits ("số đầy đủ"). Mixed text always
/// uses full digits, because an abbreviated digit is ambiguous next to letters.
enum RandomMessageMode {
  /// Digits using the abbreviated Vietnamese patterns.
  shortDigits(NumeralStyle.abbreviated, MessageKind.digits),

  /// Digits using the full ITU patterns.
  longDigits(NumeralStyle.full, MessageKind.digits),

  /// Letters only.
  letters(NumeralStyle.full, MessageKind.letters),

  /// Letters and full ITU digits.
  mixed(NumeralStyle.full, MessageKind.mixed);

  const RandomMessageMode(this.numeralStyle, this.kind);

  /// Numeral style that must be used when playing the generated text.
  final NumeralStyle numeralStyle;

  /// Character pool used by [generateMessage].
  final MessageKind kind;

  /// Alphabet that matches this mode, with learner overrides applied.
  MorseAlphabet alphabet({Map<String, String> customSymbols = const {}}) {
    return alphabetFor(numeralStyle, customSymbols: customSymbols);
  }

  /// Generates a five-by-five transmission in this mode.
  GeneratedMessage generate({
    int groups = 5,
    int groupSize = 5,
    Map<String, String> customSymbols = const {},
    int? seed,
  }) {
    return generateMessage(
      MessageConfig(groups: groups, groupSize: groupSize, kind: kind),
      alphabet: alphabet(customSymbols: customSymbols),
      seed: seed,
    );
  }
}
