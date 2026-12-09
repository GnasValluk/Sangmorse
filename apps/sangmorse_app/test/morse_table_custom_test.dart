import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/screens/morse_table_screen.dart';
import 'package:ui_kit/ui_kit.dart';

import 'support/fakes.dart';

Future<ProgressController> _pumpTable(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = ProgressController(store: MemoryProgressStore());
  await controller.load();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: MorseTableScreen(player: FakeMorsePlayer(), progress: controller),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('alphabet table overrides an existing signal', (tester) async {
    final controller = await _pumpTable(tester);

    await tester.longPress(find.byKey(const Key('morseKey_Y')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('customSymbolPattern')),
      '..--',
    );
    await tester.tap(find.byKey(const Key('customSymbolSave')));
    await tester.pumpAndSettle();

    expect(controller.data.settings.customSymbols, {'Y': '..--'});
    expect(find.byKey(const Key('morseTableCustomCount')), findsOneWidget);
    expect(find.text('1 tín hiệu riêng', skipOffstage: false), findsOneWidget);
  });

  testWidgets('edit mode keeps the table in sync with the profile', (
    tester,
  ) async {
    final controller = await _pumpTable(tester);
    await controller.updateSettings(
      controller.data.settings.copyWith(customSymbols: const {'Y': '-.--.'}),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 tín hiệu riêng'), findsOneWidget);
    await tester.tap(find.byKey(const Key('morseTableEditToggle')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('morseKey_Y')));
    await tester.pumpAndSettle();

    expect(find.text('Sửa ký hiệu'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(controller.data.settings.customSymbols, {'Y': '-.--.'});
  });
}
