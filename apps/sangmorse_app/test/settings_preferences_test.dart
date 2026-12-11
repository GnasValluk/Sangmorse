import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/data/progress_models.dart';
import 'package:sangmorse_app/screens/settings_screen.dart';
import 'package:ui_kit/ui_kit.dart';

Future<ProgressController> _pumpSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 1800);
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

void main() {
  testWidgets('speed unit, live controls and self-test card are saved', (
    tester,
  ) async {
    final controller = await _pumpSettings(tester);
    final defaults = controller.data.settings;
    expect(defaults.speedUnit, SpeedUnit.charactersPerMinute);
    expect(defaults.liveControlStyle, LiveControlStyle.stepper);
    expect(defaults.quickSelfTest, QuickSelfTestVisibility.auto);

    await tester.ensureVisible(find.byKey(const Key('settingsSpeedUnit')));
    await tester.tap(find.text('WPM'));
    await tester.pumpAndSettle();
    expect(controller.data.settings.speedUnit, SpeedUnit.wordsPerMinute);

    await tester.ensureVisible(
      find.byKey(const Key('settingsLiveControlStyle')),
    );
    await tester.tap(find.text('Thanh trượt'));
    await tester.pumpAndSettle();
    expect(controller.data.settings.liveControlStyle, LiveControlStyle.slider);

    await tester.ensureVisible(find.byKey(const Key('settingsQuickSelfTest')));
    await tester.tap(find.text('Ẩn'));
    await tester.pumpAndSettle();
    expect(
      controller.data.settings.quickSelfTest,
      QuickSelfTestVisibility.hide,
    );
  });
}
