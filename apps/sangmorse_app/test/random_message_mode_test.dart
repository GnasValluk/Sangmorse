import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/data/random_message_mode.dart';

void main() {
  group('RandomMessageMode', () {
    test('short digits use the abbreviated numeral alphabet', () {
      final generated = RandomMessageMode.shortDigits.generate(seed: 11);
      final characters = generated.text.replaceAll(' ', '').split('');

      expect(characters, isNotEmpty);
      for (final character in characters) {
        expect(RegExp(r'^[0-9]$').hasMatch(character), isTrue);
        expect(MorseAlphabet.abbreviatedNumerals.codeFor(character), isNotNull);
      }
      expect(
        MorseAlphabet.abbreviatedNumerals.codeFor('0'),
        abbreviatedDigitCodes['0'],
      );
    });

    test('long digits stay on full ITU patterns', () {
      final generated = RandomMessageMode.longDigits.generate(seed: 12);
      final characters = generated.text.replaceAll(' ', '').split('');

      for (final character in characters) {
        expect(RegExp(r'^[0-9]$').hasMatch(character), isTrue);
        expect(MorseAlphabet.itu.codeFor(character)?.length, 5);
      }
    });

    test('letters contain no digits', () {
      final generated = RandomMessageMode.letters.generate(seed: 13);
      final characters = generated.text.replaceAll(' ', '').split('');

      for (final character in characters) {
        expect(RegExp(r'^[A-Z]$').hasMatch(character), isTrue);
      }
    });

    test('mixed text uses full digits so abbreviations stay unambiguous', () {
      final generated = RandomMessageMode.mixed.generate(seed: 9);
      final characters = generated.text.replaceAll(' ', '').split('');
      final digits = characters.where((c) => RegExp(r'[0-9]').hasMatch(c));

      expect(characters.any((c) => RegExp(r'[A-Z]').hasMatch(c)), isTrue);
      expect(digits, isNotEmpty);
      for (final digit in digits) {
        expect(MorseAlphabet.itu.codeFor(digit)?.length, 5);
      }
    });
  });
}
