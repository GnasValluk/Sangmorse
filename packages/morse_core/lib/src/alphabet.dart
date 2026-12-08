/// ITU Morse alphabet, Vietnamese normalization and text helpers.
library;

/// Maps a Vietnamese character (lower or upper case) to its Latin base.
const Map<String, String> _vietnameseBase = {
  'à': 'a',
  'á': 'a',
  'ả': 'a',
  'ã': 'a',
  'ạ': 'a',
  'ă': 'a',
  'ằ': 'a',
  'ắ': 'a',
  'ẳ': 'a',
  'ẵ': 'a',
  'ặ': 'a',
  'â': 'a',
  'ầ': 'a',
  'ấ': 'a',
  'ẩ': 'a',
  'ẫ': 'a',
  'ậ': 'a',
  'đ': 'd',
  'è': 'e',
  'é': 'e',
  'ẻ': 'e',
  'ẽ': 'e',
  'ẹ': 'e',
  'ê': 'e',
  'ề': 'e',
  'ế': 'e',
  'ể': 'e',
  'ễ': 'e',
  'ệ': 'e',
  'ì': 'i',
  'í': 'i',
  'ỉ': 'i',
  'ĩ': 'i',
  'ị': 'i',
  'ò': 'o',
  'ó': 'o',
  'ỏ': 'o',
  'õ': 'o',
  'ọ': 'o',
  'ô': 'o',
  'ồ': 'o',
  'ố': 'o',
  'ổ': 'o',
  'ỗ': 'o',
  'ộ': 'o',
  'ơ': 'o',
  'ờ': 'o',
  'ớ': 'o',
  'ở': 'o',
  'ỡ': 'o',
  'ợ': 'o',
  'ù': 'u',
  'ú': 'u',
  'ủ': 'u',
  'ũ': 'u',
  'ụ': 'u',
  'ư': 'u',
  'ừ': 'u',
  'ứ': 'u',
  'ử': 'u',
  'ữ': 'u',
  'ự': 'u',
  'ỳ': 'y',
  'ý': 'y',
  'ỷ': 'y',
  'ỹ': 'y',
  'ỵ': 'y',
};

/// Strips Vietnamese diacritics, preserving the base Latin letter and case.
String stripVietnameseDiacritics(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final original = String.fromCharCode(rune);
    final lower = original.toLowerCase();
    final base = _vietnameseBase[lower];
    if (base == null) {
      buffer.write(original);
    } else {
      buffer.write(original == lower ? base : base.toUpperCase());
    }
  }
  return buffer.toString();
}

const Map<String, String> _ituCodes = {
  // Letters
  'A': '.-',
  'B': '-...',
  'C': '-.-.',
  'D': '-..',
  'E': '.',
  'F': '..-.',
  'G': '--.',
  'H': '....',
  'I': '..',
  'J': '.---',
  'K': '-.-',
  'L': '.-..',
  'M': '--',
  'N': '-.',
  'O': '---',
  'P': '.--.',
  'Q': '--.-',
  'R': '.-.',
  'S': '...',
  'T': '-',
  'U': '..-',
  'V': '...-',
  'W': '.--',
  'X': '-..-',
  'Y': '-.--',
  'Z': '--..',
  // Digits
  '0': '-----',
  '1': '.----',
  '2': '..---',
  '3': '...--',
  '4': '....-',
  '5': '.....',
  '6': '-....',
  '7': '--...',
  '8': '---..',
  '9': '----.',
  // Punctuation
  '.': '.-.-.-',
  ',': '--..--',
  '?': '..--..',
  "'": '.----.',
  '!': '-.-.--',
  '/': '-..-.',
  '(': '-.--.',
  ')': '-.--.-',
  '&': '.-...',
  ':': '---...',
  ';': '-.-.-.',
  '=': '-...-',
  '+': '.-.-.',
  '-': '-....-',
  '_': '..--.-',
  '"': '.-..-.',
  r'$': '...-..-',
  '@': '.--.-.',
};

/// Abbreviated digits used in Vietnamese reception training ("số tắt").
///
/// Each run of repeated elements in the full ITU digit is collapsed to one
/// element, so `0` becomes `-` and `9` becomes `-.`.
const Map<String, String> abbreviatedDigitCodes = {
  '0': '-',
  '1': '.-',
  '2': '..-',
  '3': '...-',
  '4': '....-',
  '5': '.....',
  '6': '-....',
  '7': '-...',
  '8': '-..',
  '9': '-.',
};

/// Prosigns and special signals, keyed by their written form.
const Map<String, String> ituProsigns = {
  'AR': '.-.-.',
  'AS': '.-...',
  'BT': '-...-',
  'HH': '........',
  'KA': '-.-.-',
  'KN': '-.--.',
  'SK': '...-.-',
  'SOS': '...---...',
  'VE': '...-.',
};

/// A Morse alphabet with lookup by single character.
final class MorseAlphabet {
  /// Creates an alphabet from a character-to-pattern map.
  const MorseAlphabet(this._codes, {this.name = 'custom'});

  /// The ITU-R M.1677 alphabet: letters, digits and punctuation.
  static const MorseAlphabet itu = MorseAlphabet(_ituCodes);

  /// ITU letters and punctuation with abbreviated Vietnamese digits.
  static final MorseAlphabet abbreviatedNumerals = MorseAlphabet({
    ..._ituCodes,
    ...abbreviatedDigitCodes,
  }, name: 'itu-abbreviated');

  final Map<String, String> _codes;

  /// Human readable alphabet name.
  final String name;

  /// Pattern for [character], or `null` when unsupported.
  String? codeFor(String character) {
    final key = stripVietnameseDiacritics(character).toUpperCase();
    if (key.length != 1) return null;
    return _codes[key];
  }

  /// Whether [character] has a Morse pattern.
  bool supports(String character) => codeFor(character) != null;

  /// Every supported character, sorted.
  List<String> get characters {
    final keys = _codes.keys.toList()..sort();
    return List.unmodifiable(keys);
  }

  /// Letters only, sorted.
  List<String> get letters {
    final result =
        _codes.keys.where((c) => RegExp('[A-Z]').hasMatch(c)).toList()..sort();
    return List.unmodifiable(result);
  }

  /// Digits only, sorted.
  List<String> get digits {
    final result =
        _codes.keys.where((c) => RegExp('[0-9]').hasMatch(c)).toList()..sort();
    return List.unmodifiable(result);
  }

  /// Punctuation only, sorted.
  List<String> get punctuation {
    final result =
        _codes.keys.where((c) => !RegExp('[A-Z0-9]').hasMatch(c)).toList()
          ..sort();
    return List.unmodifiable(result);
  }

  /// The full character-to-pattern map, unmodifiable.
  Map<String, String> get codes => Map.unmodifiable(_codes);
}
