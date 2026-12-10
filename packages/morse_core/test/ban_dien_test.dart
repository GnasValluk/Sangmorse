import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('BanDien', () {
    test('frames the body with the opening and closing markers', () {
      final dien = BanDien.fromInput('PARIS PARIS');

      expect(dien.body, 'PARIS PARIS');
      expect(dien.playable, '= PARIS PARIS +');
      expect(dien.framed, dien.playable);
    });

    test('markers are not part of the scoring target', () {
      final dien = BanDien.fromInput('= PARIS +');

      expect(dien.scoringTarget, 'PARIS');
    });

    test('strips typed markers, diacritics and unsupported characters', () {
      final dien = BanDien.fromInput('= Tín hiệu € +');

      expect(dien.body, 'TIN HIEU');
      expect(dien.hasContent, isTrue);
    });

    test('empty input has no playable content', () {
      final dien = BanDien.fromInput('   = +  ');

      expect(dien.body, isEmpty);
      expect(dien.hasContent, isFalse);
      expect(dien.playable, isEmpty);
      expect(dien.groups, isEmpty);
      expect(dien.allGroupsValid, isFalse);
    });

    test('normalize regroups characters into blocks of five', () {
      final dien = BanDien.normalize('PARISPARISPARIS');

      expect(dien.body, 'PARIS PARIS PARIS');
      expect(dien.groups, ['PARIS', 'PARIS', 'PARIS']);
      expect(dien.allGroupsValid, isTrue);
      expect(dien.wordCount, 15);
    });

    test('normalize is idempotent', () {
      final once = BanDien.normalize('ABCDEFGHIJK');
      final twice = BanDien.normalize(once.body);

      expect(twice, once);
    });

    test('normalize can preserve the learner grouping', () {
      final dien = BanDien.normalize('AB CDE', regroup: false);

      expect(dien.groups, ['AB', 'CDE']);
      expect(dien.allGroupsValid, isFalse);
    });

    test('summary reports characters, groups and group size', () {
      final dien = BanDien.fromInput('PARIS PARIS');

      expect(dien.summary, '10 từ · 2 nhóm · 5 từ/nhóm');
    });

    test('preserveFraming keeps only the markers the learner typed', () {
      final both = BanDien.fromInput('= PARIS +', preserveFraming: true);
      expect(both.hasStartMarker, isTrue);
      expect(both.hasEndMarker, isTrue);
      expect(both.playable, '= PARIS +');

      final startOnly = BanDien.fromInput('= PARIS', preserveFraming: true);
      expect(startOnly.hasStartMarker, isTrue);
      expect(startOnly.hasEndMarker, isFalse);
      expect(startOnly.playable, '= PARIS');

      final endOnly = BanDien.fromInput('PARIS +', preserveFraming: true);
      expect(endOnly.hasStartMarker, isFalse);
      expect(endOnly.hasEndMarker, isTrue);
      expect(endOnly.playable, 'PARIS +');

      final none = BanDien.fromInput('PARIS', preserveFraming: true);
      expect(none.playable, 'PARIS');
    });

    test('legacy mode always frames even when markers are typed', () {
      final dien = BanDien.fromInput('= PARIS +');

      expect(dien.hasStartMarker, isTrue);
      expect(dien.hasEndMarker, isTrue);
      expect(dien.playable, '= PARIS +');
    });

    test('normalize can keep the framing markers', () {
      final dien = BanDien.normalize('= PARISPARIS +', preserveFraming: true);

      expect(dien.body, 'PARIS PARIS');
      expect(dien.playable, '= PARIS PARIS +');
    });
  });

  group('stripBanDienFraming', () {
    test('removes the markers a learner may type by habit', () {
      expect(stripBanDienFraming('= PARIS PARIS +'), 'PARIS PARIS');
      expect(stripBanDienFraming('  =ABC+  '), 'ABC');
    });

    test('leaves a body without markers untouched', () {
      expect(stripBanDienFraming('PARIS'), 'PARIS');
    });

    test('keeps a plus that belongs to the body', () {
      expect(stripBanDienFraming('= A+B +'), 'A+B');
    });
  });

  group('abbreviated numerals', () {
    test('only digits with a real abbreviation are shortened', () {
      const expected = {
        '0': '-',
        '1': '.-',
        '2': '..-',
        '3': '...--',
        '4': '....-',
        '5': '.....',
        '6': '-....',
        '7': '--...',
        '8': '-..',
        '9': '-.',
      };

      for (final entry in expected.entries) {
        expect(
          MorseAlphabet.abbreviatedNumerals.codeFor(entry.key),
          entry.value,
        );
      }
    });

    test('letters keep their ITU codes', () {
      expect(MorseAlphabet.abbreviatedNumerals.codeFor('A'), '.-');
      expect(MorseAlphabet.abbreviatedNumerals.codeFor('Z'), '--..');
    });

    test('BanDien exposes the matching alphabet', () {
      final full = BanDien.fromInput('123', numeralStyle: NumeralStyle.full);
      final short = BanDien.fromInput(
        '123',
        numeralStyle: NumeralStyle.abbreviated,
      );

      expect(full.alphabet.codeFor('1'), '.----');
      expect(short.alphabet.codeFor('1'), '.-');
      expect(short.alphabet, same(MorseAlphabet.abbreviatedNumerals));
    });

    test('NumeralStyle.fromName falls back to full', () {
      expect(NumeralStyle.fromName('abbreviated'), NumeralStyle.abbreviated);
      expect(NumeralStyle.fromName('full'), NumeralStyle.full);
      expect(NumeralStyle.fromName('unknown'), NumeralStyle.full);
      expect(NumeralStyle.fromName(null), NumeralStyle.full);
    });
  });

  group('custom symbols', () {
    test('overrides an existing signal and adds a new character', () {
      final alphabet = MorseAlphabet.itu.withOverrides({
        'A': '-.-.',
        'Đ': '..-..',
      });

      expect(alphabet.codeFor('A'), '-.-.');
      expect(alphabet.codeFor('Đ'), '..-..');
      expect(alphabet.codeFor('B'), '-...');
    });

    test('accepts typographic dots and dashes', () {
      expect(normalizeMorsePattern('·−·'), '.-.');
      expect(normalizeMorsePattern('. - .'), isNull);
      expect(normalizeMorsePattern(''), isNull);
    });

    test('symbols fold diacritics and must be one character', () {
      expect(normalizeCustomSymbol(' đ '), 'D');
      expect(normalizeCustomSymbol('AB'), isNull);
      expect(normalizeCustomSymbol(' '), isNull);
    });

    test('BanDien keeps custom characters when an alphabet is supplied', () {
      final alphabet = MorseAlphabet.itu.withOverrides({'#': '....--'});
      final dien = BanDien.fromInput('A # €', alphabet: alphabet);

      expect(dien.body, 'A #');
      expect(dien.alphabet.codeFor('#'), '....--');
      expect(dien.playable, '= A # +');
    });

    test('withOverrides ignores invalid entries', () {
      final alphabet = MorseAlphabet.itu.withOverrides({
        'AB': '.-',
        'X': 'abc',
      });

      expect(alphabet.codeFor('X'), '-..-');
      expect(alphabet.codeFor('A'), '.-');
    });
  });
}
