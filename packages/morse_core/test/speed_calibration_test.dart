import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('SpeedCalibration', () {
    test('PARIS reference converts 20 WPM to 100 CPM', () {
      expect(SpeedCalibration.paris.unitsPerCharacter, 10);
      expect(SpeedCalibration.paris.cpmPerWpm, 5);
      expect(SpeedCalibration.paris.cpmForWpm(20), 100);
      expect(SpeedCalibration.paris.wpmForCpm(100), 20);
      expect(SpeedCalibration.paris.cpmForWpm(25), 125);
      expect(SpeedCalibration.paris.wpmForCpm(102.459), closeTo(20.4918, 1e-4));
    });

    test('round-trips arbitrary calibrations', () {
      const calibration = SpeedCalibration(12.2);
      expect(calibration.cpmPerWpm, closeTo(50 / 12.2, 1e-12));
      expect(
        calibration.wpmForCpm(calibration.cpmForWpm(23.5)),
        closeTo(23.5, 1e-12),
      );
    });
  });

  group('calibrationForText', () {
    test('PARIS measures exactly 10 units per character', () {
      final calibration = calibrationForText('PARIS');
      expect(calibration.unitsPerCharacter, closeTo(10, 1e-9));
      expect(calibration.cpmForWpm(20), closeTo(100, 1e-9));
    });

    test('matches measured schedule effective CPM including framing/slow', () {
      const text = '= PARIS 01234 ABCD +';
      const slowSignals = {'=', '+'};
      const percent = 50.0;
      final calibration = calibrationForText(
        text,
        alphabet: MorseAlphabet.abbreviatedNumerals,
        slowSignals: slowSignals,
        slowSignalPercent: percent,
      );
      final schedule = scheduleText(
        text,
        TimingConfig(
          wpm: 25,
          slowSignals: slowSignals,
          slowSignalPercent: percent,
        ),
        alphabet: MorseAlphabet.abbreviatedNumerals,
      );

      expect(calibration.cpmForWpm(25), closeTo(schedule.effectiveCpm, 1e-3));
    });

    test('respects disabled trailing word gap', () {
      const text = 'PARIS 01234';
      const config = (wpm: 25.0, trailing: false);
      final calibration = calibrationForText(
        text,
        includeTrailingWordGap: config.trailing,
      );
      final schedule = scheduleText(
        text,
        TimingConfig(wpm: config.wpm, includeTrailingWordGap: config.trailing),
      );

      expect(
        calibration.cpmForWpm(config.wpm),
        closeTo(schedule.effectiveCpm, 1e-3),
      );
    });

    test('empty or whitespace text falls back to PARIS', () {
      expect(calibrationForText('').unitsPerCharacter, 10);
      expect(calibrationForText('   \n').unitsPerCharacter, 10);
    });
  });

  group('calibrationForMessageConfig', () {
    test('full digits are slower than PARIS', () {
      final calibration = calibrationForMessageConfig(
        const MessageConfig(groups: 50, groupSize: 5, kind: MessageKind.digits),
        includeFraming: false,
      );
      expect(calibration.unitsPerCharacter, closeTo(17.8, 1e-9));
      expect(calibration.cpmPerWpm, closeTo(50 / 17.8, 1e-9));
      expect(calibration.cpmForWpm(25), closeTo(70.2247, 1e-3));
    });

    test('abbreviated digits explain the reported 125 -> ~102 feeling', () {
      final calibration = calibrationForMessageConfig(
        const MessageConfig(groups: 50, groupSize: 5, kind: MessageKind.digits),
        alphabet: MorseAlphabet.abbreviatedNumerals,
        includeFraming: false,
      );
      expect(calibration.unitsPerCharacter, closeTo(12.2, 1e-9));
      expect(calibration.cpmForWpm(25), closeTo(102.4590, 1e-3));
      expect(calibration.wpmForCpm(125), closeTo(30.5, 1e-9));
    });

    test('letters and mixed content calibrate between PARIS and digits', () {
      final letters = calibrationForMessageConfig(
        const MessageConfig(
          groups: 50,
          groupSize: 5,
          kind: MessageKind.letters,
        ),
        includeFraming: false,
      );
      final mixed = calibrationForMessageConfig(
        const MessageConfig(groups: 50, groupSize: 5, kind: MessageKind.mixed),
        includeFraming: false,
      );
      final fullDigits = calibrationForMessageConfig(
        const MessageConfig(groups: 50, groupSize: 5, kind: MessageKind.digits),
        includeFraming: false,
      );

      expect(letters.cpmPerWpm, lessThan(5));
      expect(mixed.cpmPerWpm, lessThan(letters.cpmPerWpm));
      expect(fullDigits.cpmPerWpm, lessThan(mixed.cpmPerWpm));
    });

    test('matches exact text when every pool character is identical', () {
      const slowSignals = {'=', '+'};
      const percent = 50.0;
      final configCalibration = calibrationForMessageConfig(
        const MessageConfig(
          groups: 4,
          groupSize: 2,
          kind: MessageKind.custom,
          customAlphabet: 'EEEEE',
        ),
        slowSignals: slowSignals,
        slowSignalPercent: percent,
      );
      final textCalibration = calibrationForText(
        '= EE EE EE EE +',
        slowSignals: slowSignals,
        slowSignalPercent: percent,
      );

      expect(
        configCalibration.unitsPerCharacter,
        closeTo(textCalibration.unitsPerCharacter, 1e-9),
      );
    });

    test('framing and slow markers lower the effective rate', () {
      final plain = calibrationForMessageConfig(
        const MessageConfig(
          groups: 50,
          groupSize: 5,
          kind: MessageKind.letters,
        ),
      );
      final framed = calibrationForMessageConfig(
        const MessageConfig(
          groups: 50,
          groupSize: 5,
          kind: MessageKind.letters,
        ),
        slowSignals: const {'=', '+'},
        slowSignalPercent: 50,
      );
      expect(framed.unitsPerCharacter, greaterThan(plain.unitsPerCharacter));
    });

    test('invalid sizes fall back to PARIS', () {
      expect(
        calibrationForMessageConfig(
          const MessageConfig(groups: 0, groupSize: 5),
        ).unitsPerCharacter,
        10,
      );
      expect(
        calibrationForMessageConfig(
          const MessageConfig(groups: 5, groupSize: 0),
        ).unitsPerCharacter,
        10,
      );
    });
  });

  group('ScheduleResult.effectiveCpm', () {
    test('is the real characters-per-minute rate', () {
      final paris = scheduleText('PARIS', TimingConfig(wpm: 20));
      expect(paris.effectiveCpm, closeTo(100, 1e-9));

      final digits = scheduleText('01234', TimingConfig(wpm: 25));
      expect(
        digits.effectiveCpm,
        closeTo(calibrationForText('01234').cpmForWpm(25), 1e-3),
      );
      expect(digits.effectiveCpm, lessThan(125));
    });
  });
}
