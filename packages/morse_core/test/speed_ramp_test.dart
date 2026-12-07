import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('SpeedRampConfig', () {
    test('matches the sample 45 -> 75 CPM ramp', () {
      final values = SpeedRampConfig(
        startWpm: cpmToWpm(45),
        endWpm: cpmToWpm(75),
        groups: 50,
      ).build();

      expect(values, hasLength(50));
      expect(values.first, 9);
      expect(values.last, 15);
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThanOrEqualTo(values[i - 1]));
      }
    });

    test('increments by a fixed step and pins the final value', () {
      final values = SpeedRampConfig(
        startWpm: 9,
        endWpm: 15,
        groups: 6,
        stepWpm: 2,
      ).build();
      expect(values, [9, 11, 13, 15, 15, 15]);
    });

    test('single-group ramp returns the end speed', () {
      expect(
        SpeedRampConfig(startWpm: 10, endWpm: 14, groups: 1).build(),
        [14],
      );
    });

    test('rejects invalid ranges', () {
      expect(
        () => SpeedRampConfig(startWpm: 20, endWpm: 10, groups: 5),
        throwsArgumentError,
      );
      expect(
        () => SpeedRampConfig(startWpm: 10, endWpm: 20, groups: 0),
        throwsArgumentError,
      );
    });
  });
}
