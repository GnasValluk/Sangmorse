import 'package:exam_protocol/exam_protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/data/speed_profile.dart';

void main() {
  group('calibrationForExam', () {
    test('uses mixed framed exam content and the digit style', () {
      const full = ExamSpec(
        title: 'Exam',
        groups: 50,
        groupSize: 5,
        wpm: 25,
        numeralStyle: NumeralStyle.full,
      );
      const abbreviated = ExamSpec(
        title: 'Exam',
        groups: 50,
        groupSize: 5,
        wpm: 25,
        numeralStyle: NumeralStyle.abbreviated,
      );

      final fullCalibration = calibrationForExam(full);
      final abbreviatedCalibration = calibrationForExam(abbreviated);

      expect(
        fullCalibration.unitsPerCharacter,
        closeTo(
          calibrationForContent(
            kind: MessageKind.mixed,
            numeralStyle: NumeralStyle.full,
            groups: 50,
            groupSize: 5,
          ).unitsPerCharacter,
          1e-9,
        ),
      );
      expect(
        abbreviatedCalibration.cpmPerWpm,
        greaterThan(fullCalibration.cpmPerWpm),
      );
      expect(fullCalibration.cpmForWpm(25), lessThan(125));
    });
  });

  group('calibrationForFarnsworth', () {
    final base = calibrationForText('01234');

    test('uses the Farnsworth target when it is slower than content', () {
      final effective = calibrationForFarnsworth(
        base,
        wpm: 25,
        farnsworthWpm: 12,
      );

      expect(base.cpmForWpm(25), greaterThan(60));
      expect(effective.cpmForWpm(25), closeTo(60, 1e-9));
    });

    test('never speeds up content that is already slower', () {
      final effective = calibrationForFarnsworth(
        base,
        wpm: 25,
        farnsworthWpm: 24,
      );

      expect(effective, same(base));
      expect(effective.cpmForWpm(25), closeTo(base.cpmForWpm(25), 1e-9));
    });

    test('ignores disabled or non-slowing Farnsworth settings', () {
      expect(
        calibrationForFarnsworth(base, wpm: 25, farnsworthWpm: null),
        same(base),
      );
      expect(
        calibrationForFarnsworth(base, wpm: 25, farnsworthWpm: 25),
        same(base),
      );
    });
  });
}
