import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  test('converts WPM to characters per minute at five characters per word', () {
    expect(charactersPerMinute(20), 100);
    expect(charactersPerMinute(12), 60);
    expect(formatCharactersPerMinute(20), '100 chữ/phút');
    expect(formatSpeed(20), '20 WPM · 100 chữ/phút');
  });
}
