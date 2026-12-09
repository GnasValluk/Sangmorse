import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/app.dart';
import 'package:sangmorse_app/data/progress_controller.dart';

import 'support/fakes.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SangmorseApp(
      player: FakeMorsePlayer(),
      progress: ProgressController(store: MemoryProgressStore()),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('gear icon opens the settings tab and language switches', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.byKey(const Key('openSettingsTab')));
    await tester.pumpAndSettle();

    expect(find.text('Cài đặt'), findsWidgets);
    expect(find.text('Ngôn ngữ'), findsOneWidget);
    expect(find.byKey(const Key('languageSegmented')), findsOneWidget);

    await tester.tap(find.text('Tiếng Anh'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
  });

  testWidgets('random button replaces the composer text', (tester) async {
    await _pump(tester);

    final before = tester
        .widget<TextField>(find.byKey(const Key('messageField')))
        .controller!
        .text;
    expect(before, 'PARIS PARIS');

    await tester.tap(find.byKey(const Key('randomMessageButton')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('randomMode_letters')));
    await tester.pump();

    final after = tester
        .widget<TextField>(find.byKey(const Key('messageField')))
        .controller!
        .text;
    expect(after, isNot(before));
    expect(after.split(' '), hasLength(5));
    expect(after.split(' ').every((group) => group.length == 5), isTrue);
    expect(
      after.split(' ').every((group) => RegExp(r'^[A-Z]+$').hasMatch(group)),
      isTrue,
    );
  });

  testWidgets('opens the transmission library and saves the composer text', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.byKey(const Key('openMessageLibrary')));
    await tester.pumpAndSettle();

    expect(find.text('Thư viện bản điện'), findsOneWidget);
    await tester.tap(find.byKey(const Key('messageLibrarySave')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Đã lưu vào thư viện.'), findsOneWidget);
    expect(find.text('PARIS PARIS'), findsWidgets);
  });
}
