import 'package:morse_core/morse_core.dart';

/// Builds the alphabet for [style] with the learner's [customSymbols] applied.
///
/// Custom entries may change the pattern of an existing character or add a new
/// one. Invalid entries are ignored by [MorseAlphabet.withOverrides].
MorseAlphabet alphabetFor(
  NumeralStyle style, {
  Map<String, String> customSymbols = const {},
}) {
  final base = style == NumeralStyle.abbreviated
      ? MorseAlphabet.abbreviatedNumerals
      : MorseAlphabet.itu;
  return base.withOverrides(customSymbols);
}

/// The base alphabet for [style], without learner overrides.
MorseAlphabet baseAlphabetFor(NumeralStyle style) {
  return style == NumeralStyle.abbreviated
      ? MorseAlphabet.abbreviatedNumerals
      : MorseAlphabet.itu;
}

/// Returns the other symbol that already uses [pattern], if any.
///
/// [except] is skipped so editing a symbol does not conflict with itself.
String? conflictingSymbol(
  MorseAlphabet alphabet,
  String pattern, {
  String? except,
}) {
  for (final entry in alphabet.codes.entries) {
    if (entry.key == except) continue;
    if (entry.value == pattern) return entry.key;
  }
  return null;
}

/// Drops invalid entries from a persisted custom symbol map.
Map<String, String> normalizeCustomSymbols(Map<String, String> raw) {
  final cleaned = <String, String>{};
  for (final entry in raw.entries) {
    final symbol = normalizeCustomSymbol(entry.key);
    final pattern = normalizeMorsePattern(entry.value);
    if (symbol == null || pattern == null) continue;
    cleaned[symbol] = pattern;
  }
  return Map.unmodifiable(cleaned);
}
