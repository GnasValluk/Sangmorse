import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('ITU PARIS golden timing', () {
    test('PARIS at 20 WPM lasts 3000 ms', () {
      final result = scheduleText('PARIS', TimingConfig(wpm: 20));
      expect(result.totalDuration.inMicroseconds, 3000000);
      expect(result.characterCount, 5);
      expect(result.effectiveWpm, closeTo(20, 0.001));
    });

    test('dot, dash, intra, char and word gaps match ITU units', () {
      final result = scheduleText('PARIS', TimingConfig(wpm: 20));
      final marks = result.marks.toList();

      expect(marks.first.duration, const Duration(milliseconds: 60));
      expect(marks[1].duration, const Duration(milliseconds: 180));
      expect(marks[2].duration, const Duration(milliseconds: 180));
      expect(marks[3].duration, const Duration(milliseconds: 60));

      final gaps = result.gaps.toList();
      expect(
        gaps.where((g) => g.kind == MorseElementKind.intraGap).first.duration,
        const Duration(milliseconds: 60),
      );
      expect(
        gaps
            .where((g) => g.kind == MorseElementKind.characterGap)
            .first
            .duration,
        const Duration(milliseconds: 180),
      );
      expect(gaps.last.kind, MorseElementKind.wordGap);
      expect(gaps.last.duration, const Duration(milliseconds: 420));
    });

    test('PARIS at 10 WPM lasts 6000 ms with a 120 ms unit', () {
      final result = scheduleText('PARIS', TimingConfig(wpm: 10));
      expect(result.totalDuration, const Duration(seconds: 6));
      expect(unitMillisForWpm(10), 120);
    });

    test('schedule starts with a mark and alternates on/off', () {
      final result = scheduleText('SOS', TimingConfig(wpm: 18));
      expect(result.segments.first.on, isTrue);
      expect(result.segments.last.on, isFalse);
      for (var i = 1; i < result.segments.length; i++) {
        expect(result.segments[i].on, isNot(result.segments[i - 1].on));
      }
    });

    test('trailing word gap can be disabled', () {
      final withGap = scheduleText('PARIS', TimingConfig(wpm: 20));
      final withoutGap = scheduleText(
        'PARIS',
        TimingConfig(wpm: 20, includeTrailingWordGap: false),
      );
      expect(
        withGap.totalDuration - withoutGap.totalDuration,
        const Duration(milliseconds: 420),
      );
    });

    test('empty text produces an empty schedule', () {
      final result = scheduleText('', TimingConfig(wpm: 20));
      expect(result.segments, isEmpty);
      expect(result.totalDuration, Duration.zero);
    });

    test('characterStartTime reports the gap before each character', () {
      final result = scheduleText('PARIS', TimingConfig(wpm: 20));

      expect(characterStartTime(result, 0), Duration.zero);

      // The second character starts after the first one and its 3-unit gap.
      final second = characterStartTime(result, 1);
      expect(second, isNotNull);
      expect(second, greaterThan(Duration.zero));
      final firstCharEnd = result.segments
          .takeWhile((segment) => segment.characterIndex != 1)
          .fold(Duration.zero, (sum, segment) => sum + segment.duration);
      expect(second, firstCharEnd);

      expect(characterStartTime(result, 5), isNull);
      expect(characterStartTime(result, -1), isNull);
    });
  });

  group('WPM / CPM conversion', () {
    test('uses the PARIS five-character word', () {
      expect(wpmToCpm(20), 100);
      expect(cpmToWpm(75), 15);
      expect(cpmToWpm(250), 50);
    });
  });

  group('signal slowdown', () {
    test('stretches only the selected symbols', () {
      final result = scheduleText(
        '=E+',
        TimingConfig(
          wpm: 20,
          slowSignals: const {'=', '+'},
          slowSignalPercent: 50,
        ),
      );

      final equalsMarks = result.marks
          .where((mark) => mark.character == '=')
          .toList();
      // '=' is dash-dot-dot-dot-dash: 180·1.5 = 270 ms, dots 60·1.5 = 90 ms.
      expect(equalsMarks.first.duration, const Duration(microseconds: 270000));
      expect(equalsMarks[1].duration, const Duration(microseconds: 90000));

      // The plain letter keeps the normal 20 WPM keying.
      final eMark = result.marks.firstWhere((mark) => mark.character == 'E');
      expect(eMark.duration, const Duration(microseconds: 60000));

      // Character gaps between symbols are not stretched.
      final charGap = result.gaps.firstWhere(
        (gap) => gap.kind == MorseElementKind.characterGap,
      );
      expect(charGap.duration, const Duration(microseconds: 180000));
    });

    test('zero percent leaves timing untouched', () {
      final normal = scheduleText('= E +', TimingConfig(wpm: 20));
      final slow = scheduleText(
        '= E +',
        TimingConfig(
          wpm: 20,
          slowSignals: const {'=', '+'},
          slowSignalPercent: 0,
        ),
      );

      expect(slow.totalDuration, normal.totalDuration);
    });

    test('rejects a slowdown above 80 percent', () {
      expect(
        () => TimingConfig(
          wpm: 20,
          slowSignals: const {'='},
          slowSignalPercent: 81,
        ),
        throwsArgumentError,
      );
    });
  });

  group('Farnsworth', () {
    test('keeps character speed while stretching gaps', () {
      final result = scheduleText(
        'PARIS PARIS',
        TimingConfig(wpm: 25, farnsworthWpm: 10),
      );

      // Marks keep the 25 WPM unit (48 ms).
      expect(result.marks.first.duration, const Duration(milliseconds: 48));
      // Effective speed measured over 10 characters is exactly 10 WPM.
      expect(result.effectiveWpm, closeTo(10, 0.01));
      expect(result.totalDuration, const Duration(seconds: 12));
      expect(result.spacingFactor, greaterThan(1));
    });

    test('disables Farnsworth when effective speed equals character speed', () {
      final result = scheduleText(
        'PARIS',
        TimingConfig(wpm: 20, farnsworthWpm: 20),
      );
      expect(result.spacingFactor, 1);
      expect(result.totalDuration, const Duration(milliseconds: 3000));
    });

    test('effective speed within 2% for several configurations', () {
      for (final wc in [15.0, 20.0, 25.0, 30.0]) {
        for (final we in [5.0, 10.0, 15.0]) {
          if (we >= wc) continue;
          final result = scheduleText(
            'KMRSU APTLO WJIFV GHDBN',
            TimingConfig(wpm: wc, farnsworthWpm: we),
          );
          expect(
            result.effectiveWpm,
            closeTo(we, we * 0.02),
            reason: 'Wc=$wc We=$we',
          );
        }
      }
    });

    test('rejects effective speed above character speed', () {
      expect(
        () => TimingConfig(wpm: 20, farnsworthWpm: 25),
        throwsArgumentError,
      );
    });
  });
}
