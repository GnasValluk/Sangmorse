import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/audio/playback_tracker.dart';

void main() {
  test('starts on the first character and clears when stopped', () {
    final tracker = PlaybackTracker();
    addTearDown(tracker.dispose);
    final schedule = scheduleText('= PARIS +', TimingConfig(wpm: 20));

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

  test('next character and gap wait follow the live timeline', () {
    final tracker = PlaybackTracker();
    addTearDown(tracker.dispose);
    final schedule = scheduleText(
      '= E +',
      TimingConfig(wpm: 20, includeTrailingWordGap: false),
    );

    tracker.start(schedule);

    expect(tracker.nextCharacterIndex, 1);
    final wait = tracker.timeUntilNextCharacterStarts;
    final start = characterStartTime(schedule, 1)!;
    expect(wait, isNotNull);
    expect(wait!, greaterThan(Duration.zero));
    // From the very start of the transmission the wait is the start time of
    // the second character, minus the microseconds that have already elapsed.
    expect(wait, lessThanOrEqualTo(start));
    expect(wait, greaterThan(start - const Duration(milliseconds: 50)));
  });

  test('translates the next character to the global index after a resume', () {
    final tracker = PlaybackTracker();
    addTearDown(tracker.dispose);
    final schedule = scheduleText(
      'IS PARIS +',
      TimingConfig(wpm: 20, includeTrailingWordGap: false),
    );

    // The message was resumed at its fifth character, so the schedule's own
    // indices start at zero while the full text keeps counting from four.
    tracker.start(schedule, characterOffset: 4);

    expect(tracker.characterIndex, 4);
    expect(tracker.character, 'I');
    expect(tracker.nextCharacterIndex, 5);
    final start = characterStartTime(schedule, 1)!;
    final wait = tracker.timeUntilNextCharacterStarts!;
    expect(wait, lessThanOrEqualTo(start));
    expect(wait, greaterThan(start - const Duration(milliseconds: 50)));
  });

  test('can start part-way through a schedule without losing the index', () {
    final tracker = PlaybackTracker();
    addTearDown(tracker.dispose);
    final schedule = scheduleText(
      '= E +',
      TimingConfig(wpm: 20, includeTrailingWordGap: false),
    );

    tracker.start(schedule, startCharacter: 2);

    expect(tracker.isTracking, isTrue);
    expect(tracker.characterIndex, 2);
    expect(tracker.character, '+');
    expect(tracker.nextCharacterIndex, isNull);
    expect(tracker.timeUntilNextCharacterStarts, isNull);
  });
}
