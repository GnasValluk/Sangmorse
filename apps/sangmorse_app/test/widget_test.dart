import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/app.dart';
import 'package:sangmorse_app/audio/morse_player.dart';

final class FakeMorsePlayer implements MorsePlayer {
  final List<String> played = [];
  final List<({String label, String pattern})> patterns = [];
  final List<({double frequencyHz, double amplitude, Duration duration})>
  tones = [];
  bool stopped = false;
  bool disposed = false;

  @override
  Future<void> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
    double amplitude = 0.8,
  }) async {
    played.add(text);
  }

  @override
  Future<void> playPattern({
    required String pattern,
    required String label,
    required double wpm,
    required double frequencyHz,
    double amplitude = 0.8,
  }) async {
    patterns.add((label: label, pattern: pattern));
  }

  @override
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  }) async {
    tones.add((
      frequencyHz: frequencyHz,
      amplitude: amplitude,
      duration: duration,
    ));
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

Future<void> _pumpApp(WidgetTester tester, MorsePlayer player) async {
  // Use a laptop/tablet-sized surface so both cards are laid out side by side
  // and every control is on screen for tapping.
  tester.view.physicalSize = const Size(1280, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(SangmorseApp(player: player));
}

void main() {
  testWidgets('renders the main training sections', (tester) async {
    await _pumpApp(tester, FakeMorsePlayer());

    expect(find.text('Sangmorse'), findsOneWidget);
    expect(find.text('Nghe thử'), findsOneWidget);
    expect(find.text('Tự kiểm tra'), findsOneWidget);
    expect(find.text('Phát'), findsOneWidget);
    expect(find.text('PARIS PARIS'), findsOneWidget);
  });

  testWidgets('play button sends the current message to the player', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.byKey(const Key('playButton')));
    await tester.pump();

    expect(player.played, ['PARIS PARIS']);
    expect(find.text('Đang phát…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Phát'), findsOneWidget);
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

    expect(find.textContaining('hiệu dụng'), findsNothing);

    await tester.tap(find.byKey(const Key('farnsworthSwitch')));
    await tester.pump();

    expect(find.text('Hiệu dụng'), findsOneWidget);
    expect(find.textContaining('hiệu dụng'), findsOneWidget);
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

  testWidgets('calibration screen plays a short, quiet test tone', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    await _pumpApp(tester, player);

    await tester.tap(find.text('Hiệu chỉnh'));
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

    await tester.tap(find.text('Hiệu chỉnh'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('latencyButton')));
    await tester.pump();

    expect(player.tones, hasLength(1));
    expect(player.tones.single.duration, const Duration(milliseconds: 80));
    expect(find.text('Bấm ngay khi nghe thấy'), findsOneWidget);
  });
}
