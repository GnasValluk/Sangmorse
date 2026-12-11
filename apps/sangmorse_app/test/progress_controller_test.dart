import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/data/progress_models.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  final now = DateTime.utc(2026, 12, 7, 9);

  PracticeAttempt attempt({
    String target = 'PARIS',
    String input = 'PARIS',
    int score = 100,
    DateTime? at,
  }) {
    return PracticeAttempt(
      id: '${(at ?? now).microsecondsSinceEpoch}',
      at: at ?? now,
      target: target,
      input: input,
      score: score,
      wpm: 20,
      toneHz: 650,
      confusion: score == 100 ? const {} : const {'P->B': 1},
    );
  }

  group('ProgressData', () {
    test('new profile starts with a full due deck and K/M unlocked', () {
      final data = ProgressData.initial(now);
      expect(data.attempts, isEmpty);
      expect(data.deck.length, kochOrder.length);
      expect(data.deck.dueCount(now), kochOrder.length);
      expect(data.koch.characters, ['K', 'M']);
      expect(data.streakDays(now), 0);
      expect(data.averageScore, isNull);
    });

    test(
      'JSON round-trip preserves settings, attempts, deck and Koch state',
      () {
        var data = ProgressData.initial(now);
        data = data.copyWith(
          settings: const LearnerSettings(
            displayName: 'An',
            wpm: 24,
            toneHz: 700,
            farnsworth: true,
            farnsworthWpm: 14,
            customSymbols: {'A': '-.-.', '#': '....--'},
            radioEnabled: true,
            radioNoise: 0.55,
            radioFading: 0.4,
            radioCrackle: 0.3,
            radioBandwidth: 2100,
            radioDrive: 0.25,
            themeMode: 'dark',
            speedUnit: SpeedUnit.wordsPerMinute,
            liveControlStyle: LiveControlStyle.slider,
            quickSelfTest: QuickSelfTestVisibility.hide,
            selfTestGroups: 80,
            selfTestMinutes: 15,
            selfTestReplays: 2,
            selfTestKind: MessageKind.mixed,
          ),
          attempts: [attempt()],
          koch: KochState(unlockedCount: 5, wpm: 26, highAccuracyStreak: 2),
        );
        data = data.copyWith(deck: data.deck.review('K', 5, now));

        final decoded = jsonDecode(jsonEncode(data.toJson()));
        final restored = ProgressData.fromJson(
          decoded as Map<String, Object?>,
          now,
        );

        expect(restored.settings.displayName, 'An');
        expect(restored.settings.wpm, 24);
        expect(restored.settings.farnsworth, isTrue);
        expect(restored.settings.radioEnabled, isTrue);
        expect(restored.settings.radioNoise, 0.55);
        expect(restored.settings.radioConfig.enabled, isTrue);
        expect(restored.settings.radioConfig.bandwidthHz, 2100);
        expect(restored.settings.themeMode, 'dark');
        expect(restored.settings.speedUnit, SpeedUnit.wordsPerMinute);
        expect(restored.settings.liveControlStyle, LiveControlStyle.slider);
        expect(restored.settings.quickSelfTest, QuickSelfTestVisibility.hide);
        expect(restored.settings.selfTestGroups, 80);
        expect(restored.settings.selfTestMinutes, 15);
        expect(restored.settings.selfTestReplays, 2);
        expect(restored.settings.selfTestKind, MessageKind.mixed);
        expect(restored.settings.customSymbols, {'A': '-.-.', '#': '....--'});
        expect(restored.attempts, hasLength(1));
        expect(restored.attempts.single.target, 'PARIS');
        expect(restored.deck.cardFor('K')!.isDue(now), isFalse);
        expect(restored.koch.unlockedCount, 5);
        expect(restored.koch.wpm, 26);
        expect(restored.koch.highAccuracyStreak, 2);
      },
    );

    test('malformed JSON falls back to a usable profile', () {
      final restored = ProgressData.fromJson(const {}, now);
      expect(restored.settings.wpm, 20);
      expect(restored.settings.speedUnit, SpeedUnit.charactersPerMinute);
      expect(restored.settings.liveControlStyle, LiveControlStyle.stepper);
      expect(restored.settings.quickSelfTest, QuickSelfTestVisibility.auto);
      expect(restored.deck.length, kochOrder.length);
      expect(restored.attempts, isEmpty);
      expect(restored.koch.unlockedCount, 2);
    });

    test('streak counts consecutive local days including yesterday', () {
      final data = ProgressData.initial(now).copyWith(
        attempts: [
          attempt(at: now),
          attempt(at: now.subtract(const Duration(days: 1))),
          attempt(at: now.subtract(const Duration(days: 2))),
          attempt(at: now.subtract(const Duration(days: 5))),
        ],
      );
      expect(data.streakDays(now), 3);
    });

    test('streak allows yesterday when today has no attempt', () {
      final data = ProgressData.initial(now).copyWith(
        attempts: [
          attempt(at: now.subtract(const Duration(days: 1))),
          attempt(at: now.subtract(const Duration(days: 2))),
        ],
      );
      expect(data.streakDays(now), 2);
    });

    test('weak characters aggregate confusion across attempts', () {
      final data = ProgressData.initial(now).copyWith(
        attempts: [attempt(score: 80), attempt(score: 80), attempt(score: 100)],
      );
      expect(data.weakCharacters, {'P->B': 2});
    });
  });

  group('ProgressController', () {
    test('records an attempt and persists it', () async {
      final store = MemoryProgressStore();
      final controller = ProgressController(store: store, clock: () => now);
      await controller.load();

      await controller.recordAttempt(attempt(score: 90));
      expect(controller.data.attempts, hasLength(1));
      expect(controller.data.averageScore, 90);
      expect(store.value, isNotNull);

      final reloaded = ProgressController(store: store, clock: () => now);
      await reloaded.load();
      expect(reloaded.data.attempts, hasLength(1));
      expect(reloaded.data.attempts.single.score, 90);
    });

    test('reviews a character and persists the new due date', () async {
      final store = MemoryProgressStore();
      final controller = ProgressController(store: store, clock: () => now);
      await controller.load();

      await controller.reviewCharacter('K', 5);
      final card = controller.data.deck.cardFor('K')!;
      expect(card.repetitions, 1);
      expect(card.isDue(now.add(const Duration(hours: 12))), isFalse);

      final reloaded = ProgressController(store: store, clock: () => now);
      await reloaded.load();
      expect(reloaded.data.deck.cardFor('K')!.repetitions, 1);
    });

    test('settings and Koch state are persisted', () async {
      final store = MemoryProgressStore();
      final controller = ProgressController(store: store, clock: () => now);
      await controller.load();

      await controller.updateSettings(
        const LearnerSettings(displayName: 'Bình', wpm: 28),
      );
      await controller.updateKoch(KochState(unlockedCount: 7, wpm: 28));

      final reloaded = ProgressController(store: store, clock: () => now);
      await reloaded.load();
      expect(reloaded.data.settings.displayName, 'Bình');
      expect(reloaded.data.settings.wpm, 28);
      expect(reloaded.data.koch.unlockedCount, 7);
    });

    test('clearHistory keeps settings and the SRS deck', () async {
      final store = MemoryProgressStore();
      final controller = ProgressController(store: store, clock: () => now);
      await controller.load();
      await controller.updateSettings(const LearnerSettings(displayName: 'An'));
      await controller.recordAttempt(attempt());
      await controller.reviewCharacter('K', 4);

      await controller.clearHistory();
      expect(controller.data.attempts, isEmpty);
      expect(controller.data.settings.displayName, 'An');
      expect(controller.data.deck.cardFor('K')!.repetitions, 1);
    });

    test('a broken store is reported but never blocks the UI', () async {
      final controller = ProgressController(
        store: _BrokenStore(),
        clock: () => now,
      );
      await controller.load();
      expect(controller.isLoaded, isTrue);
      expect(controller.lastError, isNotNull);

      await controller.recordAttempt(attempt());
      expect(controller.data.attempts, hasLength(1));
      expect(controller.lastError, isNotNull);
    });
  });
}

final class _BrokenStore implements ProgressStore {
  @override
  Future<String?> read() async => throw StateError('read failed');

  @override
  Future<void> write(String json) async => throw StateError('write failed');
}
