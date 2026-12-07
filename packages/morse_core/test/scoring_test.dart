import 'dart:math';

import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

/// Independent OSA reference used to cross-check the production scorer.
int referenceOsa(String a, String b) {
  final n = a.length;
  final m = b.length;
  final d = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = 0; i <= n; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= m; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= n; i++) {
    for (var j = 1; j <= m; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      d[i][j] = [
        d[i - 1][j] + 1,
        d[i][j - 1] + 1,
        d[i - 1][j - 1] + cost,
      ].reduce(min);
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1);
      }
    }
  }
  return d[n][m];
}

void main() {
  group('normalization', () {
    test('uppercases, trims and collapses spaces', () {
      expect(normalizeForScoring('  paris   foo '), 'PARIS FOO');
    });

    test('strips Vietnamese diacritics', () {
      expect(normalizeForScoring('Đà Nẵng'), 'DA NANG');
    });

    test('replaces unsupported characters with question mark', () {
      expect(normalizeForScoring('A€B'), 'A?B');
    });
  });

  group('score', () {
    test('perfect answer scores 100', () {
      final report = score('PARIS', 'paris');
      expect(report.score, 100);
      expect(report.accuracy, 1);
      expect(report.editDistance, 0);
      expect(report.correctCharacters, 5);
      expect(report.passed, isTrue);
    });

    test('one substitution scores 80', () {
      final report = score('PARIS', 'PARIX');
      expect(report.editDistance, 1);
      expect(report.score, 80);
      expect(report.substitutions, 1);
      expect(report.confusion, containsPair('S->X', 1));
    });

    test('missing character is reported', () {
      final report = score('PARIS', 'PARI');
      expect(report.missing, 1);
      expect(report.confusion, containsPair('S->∅', 1));
      expect(report.editDistance, 1);
    });

    test('extra character is reported', () {
      final report = score('PARIS', 'PARISS');
      expect(report.extra, 1);
      expect(report.confusion, containsPair('∅->S', 1));
    });

    test('adjacent transposition costs one edit', () {
      final report = score('PARIS', 'PRAIS');
      expect(report.editDistance, 1);
      expect(report.transpositions, 1);
      expect(report.substitutions, 0);
    });

    test('diacritics and spacing do not count as errors', () {
      final report = score('ĐÀ NẴNG', '  da   nang ');
      expect(report.editDistance, 0);
      expect(report.score, 100);
    });

    test('pass threshold is configurable', () {
      final strict = score('PARIS', 'PARIX');
      final lenient = score(
        'PARIS',
        'PARIX',
        config: const ScoringConfig(passThreshold: 0.5),
      );
      expect(strict.passed, isFalse);
      expect(lenient.passed, isTrue);
    });

    test('reports per-group accuracy', () {
      final report = score('ABCDE FGHIJ', 'ABCDE FGXIJ');
      expect(report.groups, hasLength(2));
      expect(report.groups.first.accuracy, 1);
      expect(report.groups.last.accuracy, closeTo(0.8, 1e-9));
      expect(report.groups.last.editDistance, 1);
    });

    test('empty answer is handled', () {
      final report = score('', 'ABC');
      expect(report.accuracy, 0);
      expect(report.score, 0);
      expect(report.extra, 3);
    });

    test('scores at least match the OSA reference on 10,000 pairs', () {
      final random = Random(20261207);
      const pool = 'ABC';
      String randomText(int maxLength) {
        final length = random.nextInt(maxLength + 1);
        return String.fromCharCodes(
          List.generate(length, (_) => pool.codeUnitAt(random.nextInt(pool.length))),
        );
      }

      for (var i = 0; i < 10000; i++) {
        final a = randomText(18);
        final b = randomText(18);
        final report = score(a, b);
        expect(
          report.editDistance,
          referenceOsa(a, b),
          reason: 'pair #$i: "$a" vs "$b"',
        );
        expect(
          score(b, a).editDistance,
          report.editDistance,
          reason: 'symmetry #$i',
        );
      }
    });
  });
}
