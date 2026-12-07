import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/data/progress_models.dart';
import 'package:sangmorse_app/screens/koch_screen.dart';
import 'package:sangmorse_app/screens/progress_screen.dart';
import 'package:sangmorse_app/screens/srs_screen.dart';
import 'package:ui_kit/ui_kit.dart';

import 'support/fakes.dart';

ProgressController _controller() {
  return ProgressController(
    store: MemoryProgressStore(),
    clock: () => DateTime.utc(2026, 12, 7, 9),
  );
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: child));
}

void main() {
  testWidgets('dashboard shows stats, history and weak characters', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    await controller.recordAttempt(
      PracticeAttempt(
        id: '1',
        at: DateTime.utc(2026, 12, 7, 8),
        target: 'PARIS',
        input: 'BARIS',
        score: 80,
        wpm: 20,
        toneHz: 650,
        confusion: const {'P->B': 1},
      ),
    );
    await _pump(
      tester,
      ProgressScreen(player: FakeMorsePlayer(), controller: controller),
    );

    expect(find.text('Tiến độ'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.text('P->B ×1'), findsOneWidget);
    expect(find.text('PARIS'), findsOneWidget);
    expect(find.text('Bản đồ ký tự'), findsOneWidget);
  });

  testWidgets('dashboard opens an SRS session and grades a card', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(tester, ProgressScreen(player: player, controller: controller));

    await tester.tap(find.text('Ôn 40 thẻ'));
    await tester.pumpAndSettle();

    expect(find.text('Ôn tập ngắt quãng'), findsOneWidget);
    expect(find.byKey(const Key('srsCharacter')), findsOneWidget);
    expect(find.text('?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('srsPlay')));
    await tester.pump();
    expect(player.patterns, hasLength(1));
    final character = player.patterns.single.label;

    await tester.tap(find.byKey(const Key('srsReveal')));
    await tester.pump();
    expect(find.text(character), findsWidgets);
    expect(find.byKey(const Key('srsGood')), findsOneWidget);

    await tester.tap(find.byKey(const Key('srsGood')));
    await tester.pumpAndSettle();

    expect(controller.data.deck.cardFor(character)!.repetitions, 1);
    expect(find.textContaining('2/12'), findsOneWidget);
  });

  testWidgets('SRS empty state explains when the next card is due', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    for (final card in controller.data.deck.cards) {
      await controller.reviewCharacter(card.character, 5);
    }
    final player = FakeMorsePlayer();
    await _pump(
      tester,
      SrsScreen(
        player: player,
        controller: controller,
        now: DateTime.utc(2026, 12, 7, 9),
      ),
    );

    expect(find.text('Hôm nay đã hết thẻ'), findsOneWidget);
    expect(find.textContaining('Thẻ tiếp theo'), findsOneWidget);
  });

  testWidgets('Koch session unlocks the next character after a perfect reply', (
    tester,
  ) async {
    final controller = _controller();
    await controller.load();
    final player = FakeMorsePlayer();
    await _pump(
      tester,
      KochScreen(player: player, controller: controller, seed: 42),
    );

    await tester.tap(find.byKey(const Key('kochStart')));
    await tester.pump();

    final target = player.played.single;
    expect(target.split(' '), hasLength(10));

    await tester.enterText(find.byKey(const Key('kochAnswer')), target);
    await tester.tap(find.byKey(const Key('kochScore')));
    await tester.pumpAndSettle();

    expect(find.text('100'), findsOneWidget);
    expect(controller.data.koch.unlockedCount, 3);
    expect(controller.data.attempts, hasLength(1));
    expect(find.textContaining('Đã mở R'), findsOneWidget);
  });
}
