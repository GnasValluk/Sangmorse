import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/app.dart';
import 'package:sangmorse_app/audio/morse_player.dart';
import 'package:sangmorse_app/data/progress_controller.dart';
import 'package:sangmorse_app/data/progress_models.dart';

import 'support/fakes.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  MorsePlayer player, {
  ProgressController? progress,
}) async {
  // Use a laptop/tablet-sized surface so both cards are laid out side by side
  // and every control is on screen for tapping.
  tester.view.physicalSize = const Size(1280, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(SangmorseApp(player: player, progress: progress));
}

double _actualCpm(FakeMorsePlayer player) {
  final index = player.played.length - 1;
  final alphabet =
      player.playedAlphabets[index] ??
      (player.playedStyles[index] == NumeralStyle.abbreviated
          ? MorseAlphabet.abbreviatedNumerals
          : MorseAlphabet.itu);
  final dien = BanDien.fromInput(
    player.played[index],
    numeralStyle: player.playedStyles[index],
    alphabet: alphabet,
    preserveFraming: player.playedPreserveFraming[index],
  );
  final schedule = scheduleText(
    dien.playable,
    TimingConfig(
      wpm: player.playedWpms[index],
      slowSignals: player.playedSlowSignals[index],
      slowSignalPercent: player.playedSlowSignalPercents[index],
    ),
    alphabet: alphabet,
  );
  return schedule.characterCount * 60000 / schedule.totalMillis;
}

Future<void> _enterQuickSpeed(WidgetTester tester, String value) async {
  await tester.tap(find.byKey(const Key('wpmValueButton')));
  await tester.pumpAndSettle();
  final dialogField = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(dialogField, value);
  await tester.tap(find.text('Áp dụng'));
  await tester.pumpAndSettle();
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

Future<void> _setQuickSpeed(WidgetTester tester, String value) async {
  await tester.tap(find.byTooltip('Cài đặt nhanh'));
  await tester.pumpAndSettle();
  await _enterQuickSpeed(tester, value);
  await _closeSheet(tester);
}

void main() {
  testWidgets('renders the main training sections', (tester) async {
    await _pumpApp(tester, FakeMorsePlayer());

    expect(find.text('sang'), findsOneWidget);
    expect(find.text('morse'), findsOneWidget);
    expect(find.text('Soạn điện'), findsOneWidget);
    expect(find.text('Tự kiểm tra'), findsOneWidget);
    expect(find.text('Phát'), findsOneWidget);
    expect(find.text('= PARIS PARIS +'), findsOneWidget);
    expect(find.byKey(const Key('homeSpeedCalibrationNote')), findsOneWidget);
    expect(find.textContaining('hiệu chỉnh theo chữ cái'), findsWidgets);
  });

  testWidgets('transmission box can be resized by dragging the handle', (
    tester,
  ) async {
    await _pumpApp(tester, FakeMorsePlayer());

    final field = find.byKey(const Key('messageField'));
    final before = tester.getSize(field).height;

    await tester.drag(
      find.byKey(const Key('messageResizeHandle')),
      const Offset(0, 60),
    );
    await tester.pump();

    expect(tester.getSize(field).height, greaterThan(before + 20));
  });

  testWidgets('logo intro fades into the trainer', (tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      SangmorseApp(player: FakeMorsePlayer(), showSplash: true),
    );
    await tester.pump();
    expect(find.text('NGHE · CHÉP · THÀNH THẠO'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pumpAndSettle();

    expect(find.text('NGHE · CHÉP · THÀNH THẠO'), findsNothing);
    expect(find.text('Soạn điện'), findsOneWidget);
  });

  testWidgets('play button sends the current message to the player', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();

    expect(player.played, ['= PARIS PARIS +']);
    expect(player.playedPreserveFraming, [true]);
    expect(find.text('Đang phát…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Phát'), findsOneWidget);
  });

  testWidgets('live speed change hands off to the new voice without stopping', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();
    expect(player.played, ['= PARIS PARIS +']);
    expect(find.byKey(const Key('liveWpmControl')), findsOneWidget);
    expect(find.byKey(const Key('liveWpmIncrease')), findsOneWidget);

    await tester.tap(find.byKey(const Key('liveWpmIncrease')));
    await tester.pump();

    expect(find.text('79 chữ/phút'), findsWidgets);
    expect(player.played, hasLength(2));
    expect(player.playedTransitions, [false, true]);
    expect(player.stopCount, 0);
    // The prepared voice starts at the next character, not the one already
    // sounding.
    expect(player.playedStartCharacters.last, 1);
    expect(player.playedStartedAt.last, 1);
  });

  testWidgets('live speed change keeps the current character highlighted', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();
    expect(find.textContaining('Đang phát ký tự'), findsOneWidget);

    // Hold the replacement open as if its render were still running.
    final gate = Completer<void>();
    player.playGate = gate;
    await tester.tap(find.byKey(const Key('liveWpmIncrease')));
    await tester.pump();

    // The old tracker must keep blinking while the new voice renders.
    expect(find.textContaining('Đang phát ký tự'), findsOneWidget);

    gate.complete();
    await tester.pump();
    expect(find.textContaining('Đang phát ký tự'), findsOneWidget);
  });

  testWidgets('stop button asks the player to stop', (tester) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();
    await tester.tap(find.text('Dừng'));
    await tester.pump();

    expect(player.stopped, isTrue);
  });

  testWidgets(
    'practice flow generates, plays and scores 100 for a perfect answer',
    (tester) async {
      final player = FakeMorsePlayer();
      await _pumpApp(tester, player);

      await tester.tap(find.byKey(const Key('practiceButton')));
      await tester.pump();

      final target = player.played.single;
      expect(target.split(' '), hasLength(5));
      expect(score(target, target).score, 100);

      await tester.enterText(find.byKey(const Key('answerField')), target);
      await tester.tap(find.byKey(const Key('scoreButton')));
      await tester.pump();

      expect(find.text('100'), findsOneWidget);
      expect(find.textContaining('Đạt'), findsOneWidget);
      expect(find.widgetWithText(SelectableText, target), findsOneWidget);
    },
  );

  testWidgets('Farnsworth switch shows the measured effective speed', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('openSettings')));
    await tester.pumpAndSettle();
    expect(find.text('Hiệu dụng'), findsNothing);

    await tester.tap(find.byKey(const Key('farnsworthSwitch')));
    await tester.pump();

    expect(find.text('Hiệu dụng'), findsOneWidget);
    expect(find.textContaining('Với Farnsworth'), findsWidgets);
  });

  testWidgets('theme toggle switches between the light and dark themes', (
    tester,
  ) async {
    await _pumpApp(tester, FakeMorsePlayer());

    expect(find.byTooltip('Giao diện tối'), findsOneWidget);
    final scaffold = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(scaffold).brightness, Brightness.light);

    await tester.tap(find.byTooltip('Giao diện tối'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Giao diện sáng'), findsOneWidget);
    final darkScaffold = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(darkScaffold).brightness, Brightness.dark);
  });

  testWidgets('opens the timed self-test from the practice card', (
    tester,
  ) async {
    await _pumpApp(tester, FakeMorsePlayer());

    await tester.ensureVisible(find.byKey(const Key('openSelfTest')));
    await tester.tap(find.byKey(const Key('openSelfTest')));
    await tester.pumpAndSettle();

    expect(find.text('Cấu hình bài kiểm tra'), findsOneWidget);
    expect(find.byKey(const Key('selfTestStart')), findsOneWidget);
  });

  testWidgets('library uses a saved self-test for practice when asked', (
    tester,
  ) async {
    final controller = ProgressController(store: MemoryProgressStore());
    await controller.load();
    await controller.saveMessage(
      SavedMessage(
        id: 'saved-test',
        name: 'Đề kiểm tra',
        text: 'ABCDE FGHIJ',
        createdAt: DateTime.utc(2026, 12, 11, 8),
        selfTest: const SelfTestConfig(groups: 5, timeLimitMinutes: 1),
      ),
    );
    await _pumpApp(tester, FakeMorsePlayer(), progress: controller);

    await tester.ensureVisible(find.byKey(const Key('openMessageLibrary')));
    await tester.tap(find.byKey(const Key('openMessageLibrary')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('messageTest-saved-test')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('messagePractice-saved-test')));
    await tester.pumpAndSettle();

    expect(find.text('Cấu hình bài kiểm tra'), findsNothing);
    final composer = tester.widget<TextField>(
      find.byKey(const Key('messageField')),
    );
    expect(composer.controller?.text, 'ABCDE FGHIJ');
  });

  testWidgets('library opens a plain transmission as a timed test', (
    tester,
  ) async {
    final controller = ProgressController(store: MemoryProgressStore());
    await controller.load();
    await controller.saveMessage(
      SavedMessage(
        id: 'plain-message',
        name: 'Kịch bản tự soạn',
        text: 'PARIS PARIS',
        createdAt: DateTime.utc(2026, 12, 11, 8),
      ),
    );
    await _pumpApp(tester, FakeMorsePlayer(), progress: controller);

    await tester.ensureVisible(find.byKey(const Key('openMessageLibrary')));
    await tester.tap(find.byKey(const Key('openMessageLibrary')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('messagePractice-plain-message')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('messageTest-plain-message')));
    await tester.pumpAndSettle();

    expect(find.text('Cấu hình bài kiểm tra'), findsOneWidget);
    expect(find.byKey(const Key('selfTestLoadedTarget')), findsOneWidget);
    expect(find.text('PARIS PARIS'), findsOneWidget);
  });

  testWidgets('library adds and edits a transmission', (tester) async {
    final controller = ProgressController(store: MemoryProgressStore());
    await controller.load();
    await _pumpApp(tester, FakeMorsePlayer(), progress: controller);

    await tester.ensureVisible(find.byKey(const Key('openMessageLibrary')));
    await tester.tap(find.byKey(const Key('openMessageLibrary')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('messageLibraryAdd')));
    await tester.pumpAndSettle();
    expect(find.text('Thêm bản điện'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('messageEditorName')),
      'Ca sáng',
    );
    await tester.enterText(
      find.byKey(const Key('messageEditorText')),
      '= PARIS PARIS +',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('messageEditorSave')));
    await tester.pumpAndSettle();

    expect(controller.data.messages, hasLength(1));
    final added = controller.data.messages.single;
    expect(added.name, 'Ca sáng');
    expect(added.text, '= PARIS PARIS +');

    await tester.tap(find.byTooltip('Tùy chọn'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('messageEdit-${added.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Sửa bản điện'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('messageEditorName')),
      'Ca chiều',
    );
    await tester.enterText(
      find.byKey(const Key('messageEditorText')),
      '= LIMA LIMA +',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('messageEditorSave')));
    await tester.pumpAndSettle();

    final edited = controller.data.messages.single;
    expect(edited.id, added.id);
    expect(edited.name, 'Ca chiều');
    expect(edited.text, '= LIMA LIMA +');
    expect(edited.createdAt, added.createdAt);
    expect(find.text('Ca chiều'), findsOneWidget);
  });

  testWidgets('Morse table plays a raw pattern for the tapped character', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.text('Bảng mã'));
    await tester.pumpAndSettle();

    expect(find.text('ITU-R M.1677'), findsOneWidget);

    await tester.tap(find.byKey(const Key('morseKey_A')));
    await tester.pump();

    expect(player.patterns, [(label: 'A', pattern: '.-')]);
  });

  testWidgets('calibration lives in settings and plays a quiet test tone', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('testToneButton')));
    await tester.pumpAndSettle();

    expect(find.text('Hiệu chỉnh âm thanh'), findsOneWidget);
    expect(find.text('An toàn tai nghe'), findsOneWidget);

    await tester.tap(find.byKey(const Key('testToneButton')));
    await tester.pump();

    expect(player.tones, hasLength(1));
    expect(player.tones.single.duration, const Duration(seconds: 6));
    expect(player.tones.single.amplitude, 0.3);
    expect(find.text('Dừng âm thử'), findsOneWidget);

    // The tone stops itself so it can never play indefinitely.
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Phát âm thử'), findsOneWidget);
  });

  testWidgets('latency probe plays one beep per trial', (tester) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('latencyButton')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('latencyButton')));
    await tester.pump();

    expect(player.tones, hasLength(1));
    expect(player.tones.single.duration, const Duration(milliseconds: 80));
    expect(find.text('Bấm ngay khi nghe thấy'), findsOneWidget);
  });

  testWidgets('combined exam and progress tab opens exam and switches', (
    tester,
  ) async {
    await _pumpApp(tester, FakeMorsePlayer());

    await tester.tap(find.text('Thi & Tiến độ'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('examProgressSwitch')), findsOneWidget);
    expect(find.text('Vào ca thi do giáo viên mở.'), findsOneWidget);
    expect(find.byKey(const Key('examJoinButton')), findsOneWidget);

    await tester.tap(find.text('Tiến độ'));
    await tester.pumpAndSettle();
    expect(find.text('Bản đồ ký tự'), findsOneWidget);
  });

  testWidgets('shortwave receiver settings reach the player', (tester) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byTooltip('Máy thu sóng ngắn').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('radioEnabledSwitch')), findsOneWidget);
    expect(player.radio.enabled, isFalse);

    await tester.tap(find.byKey(const Key('radioEnabledSwitch')));
    await tester.pump();

    expect(player.radio.enabled, isTrue);

    await tester.tap(find.byKey(const Key('radioPresetNoisy')));
    await tester.pump();

    expect(player.radio.noise, greaterThan(0.5));
    expect(player.radio.bandwidthHz, lessThan(2600));
  });

  testWidgets('phone layout shows five groups per row without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SangmorseApp(player: FakeMorsePlayer()));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('groupRibbon')), findsOneWidget);
    expect(find.byKey(const Key('morsePreview')), findsNothing);
    expect(find.byKey(const Key('practiceMetrics')), findsNothing);
    expect(find.text('Soạn điện'), findsOneWidget);
    expect(find.text('Tự kiểm tra'), findsOneWidget);
    // Phones default to the compact card: only the timed test is shown there.
    expect(find.byKey(const Key('practiceButton')), findsNothing);
    expect(find.byKey(const Key('answerField')), findsNothing);
    expect(find.byKey(const Key('openSelfTest')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('messageField')),
      '= AAAAA BBBBB CCCCC DDDDD EEEEE FFFFF +',
    );
    await tester.pump();

    final firstRow = [
      'AAAAA',
      'BBBBB',
      'CCCCC',
      'DDDDD',
      'EEEEE',
    ].map((group) => tester.getTopLeft(find.text(group)).dy).toList();
    final nextRow = tester.getTopLeft(find.text('FFFFF')).dy;
    expect(firstRow.toSet(), hasLength(1));
    expect(nextRow, greaterThan(firstRow.first));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a slider value opens a numeric input field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SangmorseApp(player: FakeMorsePlayer()));
    await tester.pump();

    await tester.tap(find.byTooltip('Cài đặt nhanh'));
    await tester.pumpAndSettle();

    expect(find.text('78 chữ/phút'), findsWidgets);
    await tester.tap(find.byKey(const Key('wpmValueButton')));
    await tester.pumpAndSettle();

    final dialogField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(dialogField, findsOneWidget);
    await tester.enterText(dialogField, '125');
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();

    expect(find.text('125 chữ/phút'), findsWidgets);
  });

  testWidgets('typing abbreviated digits after setting 125 CPM plays 125 CPM', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.enterText(find.byKey(const Key('messageField')), '');
    await tester.pump();

    await tester.tap(find.byTooltip('Cài đặt nhanh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Số tắt'));
    await tester.pumpAndSettle();
    await _enterQuickSpeed(tester, '125');
    await _closeSheet(tester);

    await tester.enterText(
      find.byKey(const Key('messageField')),
      '= 01234 56789 01234 56789 01234 +',
    );
    await tester.pump();
    expect(find.textContaining('125 chữ/phút'), findsWidgets);

    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();
    expect(_actualCpm(player), closeTo(125, 0.5));
    expect(find.textContaining('125 chữ/phút'), findsWidgets);
  });

  testWidgets('switching digit style preserves the chosen CPM', (tester) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.enterText(
      find.byKey(const Key('messageField')),
      '= 01234 56789 01234 56789 01234 +',
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Cài đặt nhanh'));
    await tester.pumpAndSettle();
    await _enterQuickSpeed(tester, '125');
    await tester.tap(find.text('Số tắt'));
    await tester.pumpAndSettle();
    await _closeSheet(tester);

    expect(find.textContaining('125 chữ/phút'), findsWidgets);
    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();
    expect(_actualCpm(player), closeTo(125, 0.5));
  });

  testWidgets('setting 125 CPM before quick practice keeps the real rate', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.enterText(find.byKey(const Key('messageField')), '');
    await tester.pump();
    await _setQuickSpeed(tester, '125');

    await tester.ensureVisible(find.byKey(const Key('practiceButton')));
    await tester.tap(find.byKey(const Key('practiceButton')));
    await tester.pump();

    expect(player.played, hasLength(1));
    expect(_actualCpm(player), closeTo(125, 0.5));
    expect(find.textContaining('125 chữ/phút'), findsWidgets);
  });

  testWidgets('live speed change keeps a generated practice target playing', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('practiceButton')));
    await tester.pump();
    final target = player.played.single;
    expect(target, isNot(contains('PARIS')));

    await tester.tap(find.byKey(const Key('liveWpmIncrease')));
    await tester.pump();

    expect(player.played, hasLength(2));
    expect(player.playedTransitions, [false, true]);
    expect(player.played.last, isNot(contains('PARIS')));
    expect(player.played.last, contains(target.split(' ').last));
  });
}
