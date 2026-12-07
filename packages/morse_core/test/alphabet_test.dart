import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('MorseAlphabet', () {
    test('contains the full ITU letter set', () {
      expect(MorseAlphabet.itu.letters, hasLength(26));
      expect(MorseAlphabet.itu.codeFor('a'), '.-');
      expect(MorseAlphabet.itu.codeFor('Z'), '--..');
    });

    test('contains digits and punctuation', () {
      expect(MorseAlphabet.itu.digits, hasLength(10));
      expect(MorseAlphabet.itu.codeFor('0'), '-----');
      expect(MorseAlphabet.itu.codeFor('9'), '----.');
      expect(MorseAlphabet.itu.codeFor(','), '--..--');
      expect(MorseAlphabet.itu.codeFor('?'), '..--..');
      expect(MorseAlphabet.itu.punctuation, hasLength(18));
    });

    test('lookup is case insensitive and accepts Vietnamese diacritics', () {
      expect(MorseAlphabet.itu.codeFor('đ'), '-..');
      expect(MorseAlphabet.itu.codeFor('Ơ'), '---');
      expect(MorseAlphabet.itu.supports('ạ'), isTrue);
      expect(MorseAlphabet.itu.supports('€'), isFalse);
    });

    test('prosign table uses ITU patterns', () {
      expect(ituProsigns['AR'], '.-.-.');
      expect(ituProsigns['SK'], '...-.-');
      expect(ituProsigns['SOS'], '...---...');
    });
  });

  group('stripVietnameseDiacritics', () {
    test('maps every Vietnamese vowel to its base', () {
      expect(stripVietnameseDiacritics('ĐÀ NẴNG'), 'DA NANG');
      expect(stripVietnameseDiacritics('Tín hiệu Morse'), 'Tin hieu Morse');
      expect(stripVietnameseDiacritics('Ứ Ử Ữ Ự'), 'U U U U');
    });
  });
}
