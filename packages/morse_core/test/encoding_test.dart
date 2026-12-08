import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('encode', () {
    test('encodes PARIS as 14 marks and 4 character gaps', () {
      final elements = encode('PARIS');
      expect(elements.where((e) => e.isMark), hasLength(14));
      expect(
        elements.where((e) => e.kind == MorseElementKind.characterGap),
        hasLength(4),
      );
      expect(
        elements.where((e) => e.kind == MorseElementKind.wordGap),
        isEmpty,
      );
      expect(
        elements.where((e) => e.kind == MorseElementKind.intraGap),
        hasLength(9),
      );
    });

    test('uses one word gap between words regardless of whitespace', () {
      final elements = encode('AB   CD');
      expect(
        elements.where((e) => e.kind == MorseElementKind.wordGap),
        hasLength(1),
      );
      expect(elements.where((e) => e.character == 'A'), hasLength(2));
    });

    test('is case insensitive and strips diacritics', () {
      expect(encode('đà'), encode('DA'));
      expect(encode('abc'), encode('ABC'));
    });

    test('replaces unsupported characters with question mark', () {
      final elements = encode('A€');
      final second = elements.where((e) => e.character == '?').toList();
      expect(second, isNotEmpty);
      expect(second.first.pattern, '..--..');
    });

    test('empty or whitespace-only text has no elements', () {
      expect(encode(''), isEmpty);
      expect(encode('   '), isEmpty);
    });

    test('character indexes increase across words', () {
      final elements = encode('AB CD');
      final indices =
          elements
              .map((e) => e.characterIndex)
              .whereType<int>()
              .toSet()
              .toList()
            ..sort();
      expect(indices, [0, 1, 2, 3]);
      expect(characterCount(elements), 4);
    });
  });

  group('encodePattern', () {
    test('encodes prosign AR as five marks and four intra gaps', () {
      final elements = encodePattern('.-.-.', character: 'AR');
      expect(elements.where((e) => e.isMark), hasLength(5));
      expect(
        elements.where((e) => e.kind == MorseElementKind.intraGap),
        hasLength(4),
      );
      expect(elements.first.character, 'AR');
      expect(characterCount(elements), 1);
    });

    test('rejects invalid symbols', () {
      expect(() => encodePattern('.-x'), throwsArgumentError);
      expect(() => encodePattern(''), returnsNormally);
      expect(encodePattern(''), isEmpty);
    });
  });
}
