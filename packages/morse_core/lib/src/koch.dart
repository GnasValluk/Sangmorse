/// Koch progression engine.
library;

import 'dart:math' as math;

/// Default Koch character order used by Sangmorse (matches the sample app).
const List<String> kochOrder = [
  'K',
  'M',
  'R',
  'S',
  'U',
  'A',
  'P',
  'T',
  'L',
  'O',
  'W',
  'I',
  '.',
  'N',
  'J',
  'E',
  'F',
  '0',
  'Y',
  ',',
  'V',
  'G',
  '5',
  '/',
  'Q',
  '9',
  'Z',
  'H',
  '3',
  '8',
  'B',
  '?',
  '4',
  '2',
  '7',
  'C',
  '1',
  'D',
  '6',
  'X',
];

/// Persistent Koch state for one learner.
final class KochState {
  /// Creates a Koch state.
  KochState({
    this.unlockedCount = 2,
    this.wpm = 20,
    this.highAccuracyStreak = 0,
  }) {
    if (unlockedCount < 2 || unlockedCount > kochOrder.length) {
      throw ArgumentError.value(
        unlockedCount,
        'unlockedCount',
        'must be in [2, ${kochOrder.length}]',
      );
    }
    if (wpm <= 0) {
      throw ArgumentError.value(wpm, 'wpm', 'must be > 0');
    }
  }

  /// Number of unlocked characters (at least 2).
  final int unlockedCount;

  /// Current character speed in WPM.
  final double wpm;

  /// Consecutive sessions at >= 95% accuracy.
  final int highAccuracyStreak;

  /// Unlocked characters, in learning order.
  List<String> get characters =>
      List.unmodifiable(kochOrder.take(unlockedCount));

  /// Most recently unlocked character.
  String get newestCharacter => kochOrder[unlockedCount - 1];

  /// Next character to unlock, or `null` when the order is complete.
  String? get nextCharacter =>
      unlockedCount < kochOrder.length ? kochOrder[unlockedCount] : null;

  /// Whether every Koch character is unlocked.
  bool get isComplete => unlockedCount == kochOrder.length;

  /// Returns a copy with the given changes.
  KochState copyWith({
    int? unlockedCount,
    double? wpm,
    int? highAccuracyStreak,
  }) {
    return KochState(
      unlockedCount: unlockedCount ?? this.unlockedCount,
      wpm: wpm ?? this.wpm,
      highAccuracyStreak: highAccuracyStreak ?? this.highAccuracyStreak,
    );
  }

  @override
  String toString() =>
      'KochState(unlocked: $unlockedCount, newest: $newestCharacter, wpm: $wpm, '
      'streak: $highAccuracyStreak)';
}

/// Result of one Koch session.
final class KochSessionResult {
  /// Creates a session result.
  const KochSessionResult({
    required this.overallAccuracy,
    required this.newestCharacterAccuracy,
    required this.groups,
  });

  /// Overall accuracy in 0..1.
  final double overallAccuracy;

  /// Accuracy for the newest unlocked character in 0..1.
  final double newestCharacterAccuracy;

  /// Number of groups practiced.
  final int groups;
}

/// Outcome of applying a session to a Koch state.
final class KochAdvance {
  /// Creates an advance result.
  const KochAdvance({
    required this.state,
    required this.unlockedCharacter,
    required this.wpmDelta,
    required this.reason,
  });

  /// Updated state.
  final KochState state;

  /// Character unlocked by this session, if any.
  final String? unlockedCharacter;

  /// Speed change applied by this session (0 when unchanged).
  final double wpmDelta;

  /// Human readable explanation (Vietnamese).
  final String reason;
}

/// Applies the Koch rules to [state].
///
/// Unlock when overall accuracy >= 90%, newest character >= 80%, and at least
/// 10 groups were practiced. Add 2 WPM after 3 consecutive sessions >= 95%,
/// subtract 2 WPM after a session below 80%. Characters are never removed.
KochAdvance advanceKoch(KochState state, KochSessionResult result) {
  final accuracy = result.overallAccuracy.clamp(0.0, 1.0);
  final newestAccuracy = result.newestCharacterAccuracy.clamp(0.0, 1.0);
  final reasons = <String>[];

  var unlockedCount = state.unlockedCount;
  String? unlockedCharacter;
  var wpm = state.wpm;
  var streak = state.highAccuracyStreak;

  if (result.groups < 10) {
    reasons.add('Cần tối thiểu 10 nhóm để đánh giá');
  } else {
    if (accuracy >= 0.9 && newestAccuracy >= 0.8 && !state.isComplete) {
      unlockedCharacter = kochOrder[unlockedCount];
      unlockedCount++;
      reasons.add('Mở khóa $unlockedCharacter');
    }

    if (accuracy >= 0.95) {
      streak++;
      if (streak >= 3) {
        final next = math.min(40.0, wpm + 2);
        if (next != wpm) {
          reasons.add('Tăng tốc +${(next - wpm).toStringAsFixed(0)} WPM');
        }
        wpm = next;
        streak = 0;
      }
    } else if (accuracy < 0.8) {
      final next = math.max(10.0, wpm - 2);
      if (next != wpm) {
        reasons.add('Giảm tốc ${(next - wpm).toStringAsFixed(0)} WPM');
      }
      wpm = next;
      streak = 0;
    } else {
      streak = 0;
    }
  }

  if (reasons.isEmpty) reasons.add('Giữ nguyên tiến trình');

  return KochAdvance(
    state: state.copyWith(
      unlockedCount: unlockedCount,
      wpm: wpm,
      highAccuracyStreak: streak,
    ),
    unlockedCharacter: unlockedCharacter,
    wpmDelta: wpm - state.wpm,
    reason: reasons.join('; '),
  );
}
