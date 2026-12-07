import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('KochState', () {
    test('starts with K and M', () {
      final state = KochState();
      expect(state.characters, ['K', 'M']);
      expect(state.newestCharacter, 'M');
      expect(state.nextCharacter, 'R');
      expect(state.isComplete, isFalse);
    });

    test('copyWith preserves untouched fields', () {
      final state = KochState(unlockedCount: 4, wpm: 22, highAccuracyStreak: 1);
      final copy = state.copyWith(wpm: 24);
      expect(copy.unlockedCount, 4);
      expect(copy.wpm, 24);
      expect(copy.highAccuracyStreak, 1);
    });
  });

  group('advanceKoch', () {
    test('unlocks the next character at 90% overall and 80% newest', () {
      final result = advanceKoch(
        KochState(),
        const KochSessionResult(
          overallAccuracy: 0.9,
          newestCharacterAccuracy: 0.8,
          groups: 10,
        ),
      );
      expect(result.unlockedCharacter, 'R');
      expect(result.state.characters, ['K', 'M', 'R']);
    });

    test('does not unlock below the newest-character threshold', () {
      final result = advanceKoch(
        KochState(),
        const KochSessionResult(
          overallAccuracy: 0.95,
          newestCharacterAccuracy: 0.79,
          groups: 20,
        ),
      );
      expect(result.unlockedCharacter, isNull);
      expect(result.state.unlockedCount, 2);
    });

    test('does not unlock with fewer than 10 groups', () {
      final result = advanceKoch(
        KochState(),
        const KochSessionResult(
          overallAccuracy: 1,
          newestCharacterAccuracy: 1,
          groups: 9,
        ),
      );
      expect(result.unlockedCharacter, isNull);
      expect(result.state.unlockedCount, 2);
    });

    test('raises speed by 2 WPM after three sessions >= 95%', () {
      var state = KochState();
      for (var i = 0; i < 2; i++) {
        final step = advanceKoch(
          state,
          const KochSessionResult(
            overallAccuracy: 0.96,
            newestCharacterAccuracy: 0.79,
            groups: 20,
          ),
        );
        state = step.state;
        expect(state.wpm, 20);
        expect(state.highAccuracyStreak, i + 1);
      }

      final third = advanceKoch(
        state,
        const KochSessionResult(
          overallAccuracy: 0.96,
          newestCharacterAccuracy: 0.79,
          groups: 20,
        ),
      );
      expect(third.state.wpm, 22);
      expect(third.state.highAccuracyStreak, 0);
      expect(third.wpmDelta, 2);
    });

    test('lowers speed by 2 WPM below 80%', () {
      final step = advanceKoch(
        KochState(wpm: 20, unlockedCount: 5),
        const KochSessionResult(
          overallAccuracy: 0.5,
          newestCharacterAccuracy: 0.5,
          groups: 20,
        ),
      );
      expect(step.state.wpm, 18);
      expect(step.wpmDelta, -2);
    });

    test('never removes unlocked characters, even when accuracy is low', () {
      final step = advanceKoch(
        KochState(unlockedCount: 8),
        const KochSessionResult(
          overallAccuracy: 0.1,
          newestCharacterAccuracy: 0.1,
          groups: 20,
        ),
      );
      expect(step.state.unlockedCount, 8);
    });

    test('caps speed at 40 WPM and floors it at 10 WPM', () {
      var state = KochState(wpm: 40);
      var step = advanceKoch(
        state,
        const KochSessionResult(
          overallAccuracy: 0.96,
          newestCharacterAccuracy: 0.79,
          groups: 20,
        ),
      );
      state = step.state;
      for (var i = 0; i < 2; i++) {
        step = advanceKoch(
          state,
          const KochSessionResult(
            overallAccuracy: 0.96,
            newestCharacterAccuracy: 0.79,
            groups: 20,
          ),
        );
        state = step.state;
      }
      expect(state.wpm, 40);

      final floored = advanceKoch(
        KochState(wpm: 10),
        const KochSessionResult(
          overallAccuracy: 0.2,
          newestCharacterAccuracy: 0.2,
          groups: 20,
        ),
      );
      expect(floored.state.wpm, 10);
    });

    test('does nothing once every character is unlocked', () {
      final state = KochState(unlockedCount: kochOrder.length);
      final step = advanceKoch(
        state,
        const KochSessionResult(
          overallAccuracy: 1,
          newestCharacterAccuracy: 1,
          groups: 20,
        ),
      );
      expect(step.unlockedCharacter, isNull);
      expect(step.state.unlockedCount, kochOrder.length);
    });
  });
}
