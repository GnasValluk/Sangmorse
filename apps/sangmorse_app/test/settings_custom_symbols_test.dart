import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/screens/settings_screen.dart';
import 'package:ui_kit/ui_kit.dart';

Future<ProgressController> _pumpSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = ProgressController(store: MemoryProgressStore());
  await controller.load();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: SettingsScreen(controller: controller),
    ),
  );
  return controller;
}

Future<void> _openAddDialog(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('settingsAddCustomSymbol')));
  await tester.tap(find.byKey(const Key('settingsAddCustomSymbol')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adds and removes a custom symbol', (tester) async {
    final controller = await _pumpSettings(tester);
    await _openAddDialog(tester);

    await tester.enterText(find.byKey(const Key('customSymbolName')), 'Đ');
    await tester.enterText(
      find.byKey(const Key('customSymbolPattern')),
      '..-..',
    );
    await tester.tap(find.byKey(const Key('customSymbolSave')));
    await tester.pumpAndSettle();

    expect(controller.data.settings.customSymbols, {'D': '..-..'});
    expect(find.byKey(const Key('customSymbol_D')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('customSymbol_D')),
        matching: find.byIcon(Icons.delete_outline),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.data.settings.customSymbols, isEmpty);
    expect(find.byKey(const Key('customSymbolsEmpty')), findsOneWidget);
  });

  testWidgets('warns before saving a duplicate signal', (tester) async {
    final controller = await _pumpSettings(tester);
    await _openAddDialog(tester);

    await tester.enterText(find.byKey(const Key('customSymbolName')), 'Q');
    await tester.enterText(find.byKey(const Key('customSymbolPattern')), '.-');
    await tester.pump();

    expect(find.byKey(const Key('customSymbolWarning')), findsOneWidget);

    await tester.tap(find.byKey(const Key('customSymbolSave')));
    await tester.pumpAndSettle();

    expect(find.text('Tín hiệu bị trùng'), findsOneWidget);
    expect(controller.data.settings.customSymbols, isEmpty);

    await tester.tap(find.byKey(const Key('customSymbolConfirmDuplicate')));
    await tester.pumpAndSettle();

    expect(controller.data.settings.customSymbols, {'Q': '.-'});
  });
}
