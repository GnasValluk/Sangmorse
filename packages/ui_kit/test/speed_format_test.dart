import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  test('converts WPM to characters per minute at five characters per word', () {
    expect(charactersPerMinute(20), 100);
    expect(charactersPerMinute(12), 60);
    expect(formatCharactersPerMinute(20), '100 chữ/phút');
  });

  test('formats a speed in one chosen unit only', () {
    expect(formatSpeed(20), '100 chữ/phút');
    expect(formatSpeed(20, unit: SpeedUnit.wordsPerMinute), '20 WPM');
    expect(
      formatSpeed(20, unit: SpeedUnit.charactersPerMinute, english: true),
      '100 characters/min',
    );
    expect(speedUnitSuffix(SpeedUnit.charactersPerMinute), ' chữ/phút');
    expect(speedUnitSuffix(SpeedUnit.wordsPerMinute), ' WPM');
    expect(formatSpeedAmount(2, 2, unit: SpeedUnit.wordsPerMinute), '2 WPM');
    expect(formatSpeedAmount(2, 3), '10–15 chữ/phút');
  });
}
