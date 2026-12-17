import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/data/progress_models.dart';
import 'package:sangmorse_app/data/speed_profile.dart';
import 'package:sangmorse_app/screens/self_test_screen.dart';
import 'package:sangmorse_app/screens/settings_screen.dart';
import 'package:ui_kit/ui_kit.dart';

import 'support/fakes.dart';

ProgressController _controller() {
  return ProgressController(
    store: MemoryProgressStore(),
    clock: () => DateTime.utc(2026, 12, 7, 9),
  );
}

Future<void> _pump(WidgetTester tester, MorsePlayerFixture fixture) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (fixture.controller.isLoaded) {
    await fixture.controller.updateSettings(
      fixture.controller.data.settings.copyWith(
        selfTestGroups: 5,
        selfTestMinutes: 1,
        selfTestReplays: 1,
      ),
    );
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: SelfTestScreen(
        player: fixture.player,
        progress: fixture.controller,
        seed: 42,
        initialGroups: 5,
        initialTimeLimitMinutes: 1,
      ),
    ),
  );
}

void main() {
  testWidgets('runs a self-test, scores it and stores the attempt', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    expect(find.text('Cấu hình bài kiểm tra'), findsOneWidget);

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(player.played, hasLength(1));
    final target = player.played.single;
    expect(target.split(' '), hasLength(5));
    expect(find.byKey(const Key('selfTestClock')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('selfTestAnswer')), target);
    await tester.tap(find.byKey(const Key('selfTestSubmit')));
    await tester.pump();

    expect(find.byKey(const Key('selfTestScore')), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.textContaining('Đạt'), findsOneWidget);
    expect(controller.data.attempts, hasLength(1));
    expect(controller.data.attempts.single.mode, 'self_test');
    expect(controller.data.attempts.single.score, 100);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('auto-submits when the clock runs out', (tester) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    expect(player.played, hasLength(1));

    await tester.enterText(
      find.byKey(const Key('selfTestAnswer')),
      player.played.single,
    );

    for (var i = 0; i < 61; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(find.byKey(const Key('selfTestScore')), findsOneWidget);
    expect(find.text('Hết giờ, bài được nộp tự động.'), findsOneWidget);
    expect(controller.data.attempts, hasLength(1));
    expect(controller.data.attempts.single.score, 100);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('limits replays and shows a character diff after submitting', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    final target = player.played.single;

    // The first pass must finish before a replay is allowed.
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Đề đã phát xong'), findsOneWidget);
    expect(find.text('Nghe lại (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('selfTestReplay')));
    await tester.pump();
    expect(player.played, hasLength(2));
    expect(find.text('Nghe lại (0)'), findsOneWidget);

    final wrong = 'Z${target.substring(1)}';
    await tester.enterText(find.byKey(const Key('selfTestAnswer')), wrong);
    await tester.tap(find.byKey(const Key('selfTestSubmit')));
    await tester.pump();

    expect(find.textContaining('→'), findsWidgets);
    expect(find.text('Đối chiếu từng ký tự'), findsOneWidget);
    expect(controller.data.attempts.single.score, lessThan(100));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('compares the score with the previous self-test', (tester) async {
    final controller = _controller();
    await controller.load();
    await controller.recordAttempt(
      PracticeAttempt(
        id: 'previous',
        at: DateTime.utc(2026, 12, 7, 8),
        target: 'PARIS',
        input: 'PARIX',
        score: 80,
        wpm: 20,
        toneHz: 650,
        mode: 'self_test',
      ),
    );
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('selfTestAnswer')),
      player.played.single,
    );
    await tester.tap(find.byKey(const Key('selfTestSubmit')));
    await tester.pump();

    expect(find.text('Tăng 20 điểm so với lần trước (80).'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('digits mode only generates digits', (tester) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.text('Số'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    final target = player.played.single;
    expect(RegExp(r'^[0-9 ]+$').hasMatch(target), isTrue, reason: target);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('abbreviated numerals are sent to the player', (tester) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.text('Số'));
    await tester.pump();
    await tester.tap(find.text('Số tắt'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(player.playedStyles.single, NumeralStyle.abbreviated);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'calibrates speed per content and keeps displayed CPM on change',
    (tester) async {
      final controller = _controller();
      await controller.load();
      final player = FakeMorsePlayer();
      await _pump(tester, MorsePlayerFixture(player, controller));

      expect(
        find.byKey(const Key('selfTestSpeedCalibrationNote')),
        findsOneWidget,
      );
      final lettersCalibration = calibrationForContent(
        kind: MessageKind.letters,
        numeralStyle: NumeralStyle.full,
        groups: 5,
        groupSize: 5,
        slowSignals: const {'=', '+'},
        slowSignalPercent: 50,
      );
      final initialDisplayed = lettersCalibration.cpmForWpm(20).round();
      expect(find.text('$initialDisplayed chữ/phút'), findsWidgets);

      await tester.tap(find.text('Số'));
      await tester.pump();
      await tester.tap(find.text('Số tắt'));
      await tester.pump();

      // The chosen real speed stays fixed while the content changes.
      expect(find.text('$initialDisplayed chữ/phút'), findsWidgets);
      expect(find.textContaining('hiệu chỉnh theo số tắt'), findsWidgets);

      final abbreviatedCalibration = calibrationForContent(
        kind: MessageKind.digits,
        numeralStyle: NumeralStyle.abbreviated,
        groups: 5,
        groupSize: 5,
        slowSignals: const {'=', '+'},
        slowSignalPercent: 50,
      );
      await tester.tap(find.byKey(const Key('selfTestStart')));
      await tester.pump();
      expect(
        player.playedWpms.single,
        closeTo(
          lettersCalibration.cpmForWpm(20) / abbreviatedCalibration.cpmPerWpm,
          1e-6,
        ),
      );
      expect(player.playedStyles.single, NumeralStyle.abbreviated);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('settings shows a speed calibration note', (tester) async {
    final controller = _controller();
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: SettingsScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('settingsSpeedCalibrationNote')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('settingsSpeedCalibrationNote')),
      findsOneWidget,
    );
    expect(find.textContaining('hiệu chỉnh theo chữ cái'), findsWidgets);
  });

  testWidgets('custom symbols are used for playback', (tester) async {
    final controller = _controller();
    await controller.load();
    await controller.updateSettings(
      controller.data.settings.copyWith(customSymbols: {'A': '-.-.'}),
    );
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(player.playedAlphabets.single?.codeFor('A'), '-.-.');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reveals the answer as highlighted playback text', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    await controller.updateSettings(
      controller.data.settings.copyWith(revealAnswersDuringTest: true),
    );
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(find.byKey(const Key('selfTestRevealDuring')), findsOneWidget);
    expect(find.byKey(const Key('selfTestRevealText')), findsOneWidget);
    expect(find.byKey(const Key('playbackTracker')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('live speed change swaps to a new voice without stopping', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    expect(player.played, hasLength(1));
    expect(find.byKey(const Key('selfTestLiveControls')), findsOneWidget);

    await tester.tap(find.byKey(const Key('selfTestLiveWpmIncrease')));
    await tester.pump();

    expect(find.text('78 chữ/phút'), findsWidgets);
    expect(player.played, hasLength(2));
    expect(player.playedTransitions, [false, true]);
    expect(player.stopCount, 0);
    expect(player.playedStartCharacters.last, 1);
    expect(player.playedStartedAt.last, 1);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('live speed change keeps the character highlighted', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    expect(find.textContaining('Đang phát ký tự'), findsOneWidget);

    // Hold the replacement open as if its render were still running.
    final gate = Completer<void>();
    player.playGate = gate;
    await tester.tap(find.byKey(const Key('selfTestLiveWpmIncrease')));
    await tester.pump();

    // The old tracker must keep blinking while the new voice renders.
    expect(find.textContaining('Đang phát ký tự'), findsOneWidget);

    gate.complete();
    await tester.pump();
    expect(find.textContaining('Đang phát ký tự'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the default exercise has 50 groups', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final player = FakeMorsePlayer();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: SelfTestScreen(player: player, seed: 9),
      ),
    );

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(player.played.single.split(' '), hasLength(50));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('remembers kind and duration between visits', (tester) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.text('Số'));
    await tester.pump();
    expect(controller.data.settings.selfTestKind, MessageKind.digits);

    await tester.ensureVisible(find.byKey(const Key('selfTestMinutesValue')));
    await tester.tap(find.byKey(const Key('selfTestMinutesValue')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();

    expect(controller.data.settings.selfTestMinutes, 12);

    // A fresh visit reads the stored setup instead of the constructor defaults.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: SelfTestScreen(player: player, progress: controller, seed: 42),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('12 phút'), findsWidgets);
    expect(controller.data.settings.selfTestKind, MessageKind.digits);

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    final target = player.played.single;
    expect(RegExp(r'^[0-9 ]+$').hasMatch(target), isTrue, reason: target);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('saves the generated test and its setup to the library', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();
    final target = player.played.single;

    await tester.ensureVisible(find.byKey(const Key('selfTestSave')));
    await tester.tap(find.byKey(const Key('selfTestSave')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('selfTestSaveName')),
      'Bài kiểm tra buổi sáng',
    );
    await tester.tap(find.byKey(const Key('selfTestSaveConfirm')));
    await tester.pumpAndSettle();

    expect(controller.data.messages, hasLength(1));
    final saved = controller.data.messages.single;
    expect(saved.name, 'Bài kiểm tra buổi sáng');
    expect(saved.text, target);
    expect(saved.selfTest, isNotNull);
    expect(saved.selfTest!.groups, 5);
    expect(saved.selfTest!.timeLimitMinutes, 1);
    expect(saved.selfTest!.replays, 1);
    expect(saved.selfTest!.kind, MessageKind.letters);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('loads a saved test from the library', (tester) async {
    final controller = _controller();
    await controller.load();
    await controller.saveMessage(
      SavedMessage(
        id: 'saved-self-test',
        name: 'Đề đã lưu',
        text: 'ABCDE FGHIJ',
        createdAt: DateTime.utc(2026, 12, 7, 8),
        selfTest: const SelfTestConfig(
          groups: 7,
          timeLimitMinutes: 3,
          replays: 2,
          kind: MessageKind.letters,
        ),
      ),
    );
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.ensureVisible(find.byKey(const Key('selfTestLibrary')));
    await tester.tap(find.byKey(const Key('selfTestLibrary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('messageTest-saved-self-test')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selfTestLoadedTarget')), findsOneWidget);
    expect(find.text('ABCDE FGHIJ'), findsOneWidget);
    expect(find.text('7 nhóm'), findsOneWidget);
    expect(find.textContaining('3 phút'), findsWidgets);
    expect(controller.data.settings.selfTestGroups, 7);

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(player.played.single, 'ABCDE FGHIJ');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('loads a plain saved transmission as a test', (tester) async {
    final controller = _controller();
    await controller.load();
    await controller.saveMessage(
      SavedMessage(
        id: 'plain-message',
        name: 'Bản điện tự do',
        text: 'PARIS PARIS',
        createdAt: DateTime.utc(2026, 12, 7, 8),
      ),
    );
    final player = FakeMorsePlayer();
    await _pump(tester, MorsePlayerFixture(player, controller));

    await tester.ensureVisible(find.byKey(const Key('selfTestLibrary')));
    await tester.tap(find.byKey(const Key('selfTestLibrary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('messageTest-plain-message')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('selfTestLoadedTarget')), findsOneWidget);
    expect(find.text('PARIS PARIS'), findsOneWidget);

    await tester.tap(find.byKey(const Key('selfTestStart')));
    await tester.pump();

    expect(player.played.single, 'PARIS PARIS');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sends a library item back to free practice', (tester) async {
    final controller = _controller();
    await controller.load();
    await controller.saveMessage(
      SavedMessage(
        id: 'practice-source',
        name: 'Đề luyện',
        text: 'PARIS PARIS',
        createdAt: DateTime.utc(2026, 12, 7, 8),
        selfTest: const SelfTestConfig(groups: 5, timeLimitMinutes: 1),
      ),
    );
    final player = FakeMorsePlayer();
    String? practiced;
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('openTestRoute'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SelfTestScreen(
                        player: player,
                        progress: controller,
                        onUsePractice: (text) => practiced = text,
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('openTestRoute')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('selfTestLibrary')));
    await tester.tap(find.byKey(const Key('selfTestLibrary')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('messageTest-practice-source')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('messagePractice-practice-source')),
    );
    await tester.pumpAndSettle();

    expect(practiced, 'PARIS PARIS');
    expect(find.byKey(const Key('openTestRoute')), findsOneWidget);
    expect(find.byKey(const Key('selfTestStart')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// Small holder so tests pass the same player and controller around.
final class MorsePlayerFixture {
  const MorsePlayerFixture(this.player, this.controller);

  final FakeMorsePlayer player;
  final ProgressController controller;
}
