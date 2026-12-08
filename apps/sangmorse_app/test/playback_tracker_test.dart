import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/audio/playback_tracker.dart';

void main() {
  test('starts on the first character and clears when stopped', () {
    final tracker = PlaybackTracker();
    addTearDown(tracker.dispose);
    final schedule = scheduleText(
      '= PARIS +',
      TimingConfig(wpm: 20),
    );

    tracker.start(schedule);

    expect(tracker.isTracking, isTrue);
    expect(tracker.characterIndex, 0);
    expect(tracker.character, '=');
    expect(tracker.pattern, isNotNull);
    expect(tracker.progress, greaterThanOrEqualTo(0));

    tracker.stop();

    expect(tracker.isTracking, isFalse);
    expect(tracker.characterIndex, isNull);
    expect(tracker.character, isNull);
    expect(tracker.progress, 0);
  });

  test('reports the character index that owns the current segment', () {
    final tracker = PlaybackTracker();
    addTearDown(tracker.dispose);
    final schedule = scheduleText(
      '= E +',
      TimingConfig(wpm: 20, includeTrailingWordGap: false),
    );

    tracker.start(schedule);

    // The schedule starts with the `=` marker, then the single letter E.
    final first = schedule.segments.indexWhere((s) => s.character == 'E');
    expect(first, greaterThan(0));
    expect(schedule.segments[first].characterIndex, 1);
  });
}
